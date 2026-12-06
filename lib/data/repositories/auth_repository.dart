import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';
import '../../features/auth/logic/auth_status_resolver.dart';
import '../../features/auth/logic/register_data.dart';
import '../models/app_settings.dart';
import '../models/user_model.dart';
import 'base_repository.dart';

/// Everything about signing in / out and the user's own profile document.
///
/// Sign-up is ONLY with a university email (`<rollnumber>@iub.edu.pk`) +
/// password — no Google sign-in.
///
/// Free Spark plan: no Cloud Functions, so the profile is created by the
/// app inside ONE Firestore transaction, and `firestore.rules` checks every
/// field (role must be `student`, roll number lock must match, …).
class AuthRepository extends BaseRepository {
  AuthRepository({super.firestore, FirebaseAuth? auth}) : _authOverride = auth;

  final FirebaseAuth? _authOverride;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  // ───────────────────────── Auth state ─────────────────────────

  /// Emits on sign-in, sign-out and profile/token changes.
  Stream<AuthUserInfo?> userChanges() => _auth.userChanges().map(_toInfo);

  AuthUserInfo? get currentUser => _toInfo(_auth.currentUser);

  static AuthUserInfo? _toInfo(User? u) {
    if (u == null) return null;
    final isPassword = u.providerData.any(
      (p) => p.providerId == EmailAuthProvider.PROVIDER_ID,
    );
    return AuthUserInfo(
      uid: u.uid,
      email: u.email ?? '',
      emailVerified: u.emailVerified,
      isPasswordAccount: isPassword,
      displayName: u.displayName,
      photoUrl: u.photoURL,
    );
  }

  // ───────────────────────── Profile document ─────────────────────────

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      db.doc(FirestorePaths.user(uid));

  /// Live profile (null when the document doesn't exist yet).
  Stream<UserModel?> watchUserDoc(String uid) => safeStream(
    _userDoc(uid).snapshots().map(
      (s) => s.exists ? UserModel.fromMap(s.data() ?? const {}, s.id) : null,
    ),
  );

  /// Saves the last sign-in time (once per session). Never throws.
  Future<void> touchLastLogin(String uid) async {
    try {
      await _userDoc(uid).update({'lastLoginAt': FieldValue.serverTimestamp()});
    } catch (e) {
      AppLogger.w('lastLoginAt not saved: $e', tag: 'Auth');
    }
  }

  /// `settings/public` is readable without login.
  Future<PublicSettings> _publicSettings() async {
    final s = await db.doc(FirestorePaths.settingsPublic).get();
    return s.exists
        ? PublicSettings.fromMap(s.data() ?? const {})
        : PublicSettings.defaults;
  }

  Future<void> _ensureRegistrationOpen() async {
    final settings = await _publicSettings();
    if (!settings.registrationOpen) {
      throw const AppException(
        'registration-closed',
        'Registrations are currently closed. Please try again later.',
      );
    }
  }

  /// Creates `users/{uid}` (+ the roll-number lock) in ONE transaction.
  ///
  /// The lock document `rollNumbers/{ROLL}` makes a roll number usable by
  /// only one account: if it already exists the transaction stops.
  Future<void> createProfile({
    required String uid,
    required RegisterData data,
  }) {
    return safeCall(() async {
      final problem = data.validate(requirePassword: false);
      if (problem != null) throw AppException.validation(problem);

      final info = data.rollInfo;
      final department = info?.program?.department;
      final profile = UserModel(
        uid: uid,
        name: data.name,
        searchName: data.name.toLowerCase(),
        email: data.email,
        phone: data.phone,
        photoUrl: data.photoUrl,
        rollNumber: data.isIubStudent ? data.rollNumber : null,
        isGuest: !data.isIubStudent,
        departmentCode: department?.code,
        departmentName: department?.name,
        facultyCode: department?.facultyCode,
        facultyName: department?.facultyName,
        role: UserRole.student,
      );

      await db.runTransaction((tx) async {
        final userRef = _userDoc(uid);
        final existing = await tx.get(userRef);
        if (existing.exists) {
          throw const AppException(
            'already-exists',
            'Your profile already exists. Please sign in.',
          );
        }
        final roll = profile.rollNumber;
        if (roll != null) {
          final lockRef = db.doc(FirestorePaths.rollNumber(roll));
          final lock = await tx.get(lockRef);
          if (lock.exists) {
            throw const AppException(
              'roll-taken',
              'This roll number is already registered. If it is yours, contact support.',
            );
          }
          tx.set(lockRef, {
            'uid': uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
        tx.set(userRef, profile.toCreateMap());
      });
    });
  }

  // ───────────────────────── Email + password ─────────────────────────

  Future<void> signInWithEmail(String email, String password) =>
      safeCall(() async {
        await _auth.signInWithEmailAndPassword(
          email: email.trim().toLowerCase(),
          password: password,
        );
      });

  /// Register = Auth account → profile transaction → verification email.
  /// If the profile can't be saved, the new Auth account is deleted again
  /// (rollback), so no half-created accounts are left behind.
  Future<void> registerWithEmail(RegisterData data) {
    return safeCall(() async {
      final problem = data.validate();
      if (problem != null) throw AppException.validation(problem);
      await _ensureRegistrationOpen();

      final cred = await _auth.createUserWithEmailAndPassword(
        email: data.email,
        password: data.password,
      );
      final user = cred.user;
      if (user == null) throw AppException.unknown('No user after sign-up');

      try {
        await user.updateDisplayName(data.name);
        await createProfile(uid: user.uid, data: data);
      } catch (e) {
        await _rollbackNewUser(user);
        rethrow;
      }

      try {
        await _sendLink(user.sendEmailVerification);
      } catch (e) {
        // The account is fine; the Verify screen has a "Resend" button.
        AppLogger.w('Verification email not sent: $e', tag: 'Auth');
      }
    });
  }

  Future<void> _rollbackNewUser(User user) async {
    try {
      await user.delete();
    } catch (e) {
      AppLogger.w('Rollback delete failed, signing out: $e', tag: 'Auth');
      await _auth.signOut();
    }
  }

  Future<void> sendEmailVerification() => safeCall(() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AppException('unauthenticated', 'Please sign in again.');
    }
    await _sendLink(user.sendEmailVerification);
  });

  /// Email links go through Firebase's page to OUR free Hosting page
  /// (`hosting/auth/action.html`), which works even when Firebase sends the
  /// link with an empty `apiKey`.
  ActionCodeSettings get _linkSettings => ActionCodeSettings(
    url: 'https://${_auth.app.options.projectId}.web.app/auth/action',
    handleCodeInApp: true,
  );

  /// Real problems — never retried without the settings.
  static const _sendErrors = {
    'too-many-requests',
    'network-request-failed',
    'user-disabled',
    'user-not-found',
    'invalid-email',
  };

  /// Sends with [_linkSettings]; if Firebase refuses them, sends the
  /// plain link (the app's "Paste the link" still finishes the step).
  Future<void> _sendLink(
    Future<void> Function(ActionCodeSettings?) send,
  ) async {
    try {
      await send(_linkSettings);
    } on FirebaseAuthException catch (e) {
      if (_sendErrors.contains(e.code)) rethrow;
      AppLogger.w('Link settings refused (${e.code}), plain link', tag: 'Auth');
      await send(null);
    }
  }

  /// "Paste the link" on the Verify screen: applies the code from the email.
  Future<void> applyVerificationCode(String code) =>
      safeCall(() => _auth.applyActionCode(code));

  /// Reloads the user from Firebase. Returns the fresh info (or null).
  /// After verification the ID token is refreshed so security rules see
  /// `email_verified == true` straight away.
  Future<AuthUserInfo?> reloadUser() => safeCall(() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    await user.reload();
    final fresh = _auth.currentUser;
    if (fresh != null && fresh.emailVerified) await fresh.getIdToken(true);
    return _toInfo(fresh);
  });

  /// Firebase sends the reset email; the new password is set on our free
  /// Hosting page, or in the app with the pasted link.
  Future<void> sendPasswordReset(String email) => safeCall(() async {
    final to = email.trim().toLowerCase();
    await _sendLink(
      (s) => _auth.sendPasswordResetEmail(email: to, actionCodeSettings: s),
    );
  });

  /// "Paste the link" after a reset email: sets the new password.
  Future<void> resetPasswordWithCode(String code, String newPassword) =>
      safeCall(
        () => _auth.confirmPasswordReset(code: code, newPassword: newPassword),
      );

  /// "Wrong email? Change it" on the Verify screen: removes the unverified
  /// account completely (profile, roll-number lock, Auth user) so the person
  /// can register again with the right email and the same roll number.
  Future<void> deleteUnverifiedAccount() {
    return safeCall(() async {
      final user = _auth.currentUser;
      if (user == null) return;
      if (user.emailVerified) {
        throw const AppException(
          'not-allowed',
          'This account is already verified.',
        );
      }
      final userRef = _userDoc(user.uid);
      final snap = await userRef.get();
      final batch = db.batch();
      final roll = snap.data()?['rollNumber'];
      if (roll is String && roll.isNotEmpty) {
        batch.delete(db.doc(FirestorePaths.rollNumber(roll)));
      }
      if (snap.exists) batch.delete(userRef);
      await batch.commit();
      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login') rethrow;
        await _auth.signOut();
      }
    });
  }

  // ───────────────────────── Staff first sign-in (M29) ─────────────────────────

  /// Re-checks the temporary password, sets the new one, then clears
  /// `mustChangePassword` (rules allow only true → false).
  Future<void> setInitialPassword({
    required String tempPassword,
    required String newPassword,
  }) => safeCall(() async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AppException('unauthenticated', 'Please sign in again.');
    }
    if (tempPassword == newPassword) {
      throw AppException.validation(
        'The new password must be different from the temporary one.',
      );
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: tempPassword),
    );
    await user.updatePassword(newPassword);
    await _userDoc(user.uid).update({
      'mustChangePassword': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });

  // ───────────────────────── Sign out ─────────────────────────

  Future<void> signOut() => safeCall(_auth.signOut);
}
