import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/utils/logger.dart';
import '../data/models/user_model.dart';
import '../data/repositories/auth_repository.dart';
import '../features/auth/logic/auth_status_resolver.dart';
import '../features/auth/logic/email_action_link.dart';
import '../features/auth/logic/register_data.dart';

/// Where the signed-in person is in the auth flow. The router reads this.
enum AuthStatus {
  /// App just started; we don't know yet (show splash).
  unknown,

  /// Nobody is signed in.
  unauthenticated,

  /// Signed in with email but the email link isn't clicked yet.
  emailNotVerified,

  /// Signed in but the profile (roll no / department) isn't filled.
  profileIncomplete,

  /// Account disabled by an admin.
  blocked,

  /// Staff account (M29) still on its temporary password.
  passwordSetupRequired,

  /// Fully signed in → go to the role's home.
  authenticated,
}

/// The ONE source of truth for "who is signed in" (Module M01).
///
/// Listens to Firebase Auth + the user's own Firestore document and turns
/// them into an [AuthStatus] with the pure [resolveAuthStatus] function.
/// Because the profile document is watched live, a role change (promotion)
/// or a deactivation by an admin reaches the app instantly.
///
/// Without a repository (tests / Firebase not configured) it simply goes
/// to `unauthenticated` after the splash, so the UI can still be explored.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    AuthRepository? repository,
    Duration minSplash = const Duration(milliseconds: 1800),
    this.bootTimeout = const Duration(seconds: 8),
  }) : _repo = repository {
    _minSplashTimer = Timer(minSplash, () {
      _minSplashDone = true;
      _emit();
    });
    _start();
  }

  final AuthRepository? _repo;

  /// After this long on the splash, a "Retry" button is offered.
  final Duration bootTimeout;

  StreamSubscription<AuthUserInfo?>? _authSub;
  StreamSubscription<UserModel?>? _docSub;
  Timer? _minSplashTimer;
  Timer? _bootTimer;
  bool _disposed = false;

  // Raw inputs of the status machine.
  AuthUserInfo? _authUser;
  UserModel? _doc;
  bool _docLoaded = false;
  String? _docUid;
  bool _minSplashDone = false;

  /// While true (registration / account deletion) the public status is
  /// frozen, so the router doesn't jump away from the screen mid-way.
  bool _frozen = false;

  // Public state.
  AuthStatus _status = AuthStatus.unknown;
  UserModel? _user;
  bool _bootFailed = false;
  String? _lastLoginTouchedFor;
  UserModel? _debugUser;

  AuthStatus get status => _status;

  /// The Firestore profile (null until signed in and loaded).
  UserModel? get user => _user;
  UserRole? get role => _user?.role;
  bool get isAuthenticated => _status == AuthStatus.authenticated;

  /// Firebase Auth facts (email for the Verify screen, name for
  /// Complete-profile).
  AuthUserInfo? get authUser => _authUser;

  /// Splash waited too long (offline at first launch) → show Retry.
  bool get bootFailed => _bootFailed;

  /// False in widget tests / before `flutterfire configure`.
  bool get isFirebaseEnabled => _repo != null;

  // ───────────────────────── Wiring ─────────────────────────

  void _start() {
    final repo = _repo;
    if (repo == null) return; // offline/dev mode → unauthenticated after splash
    _bootTimer?.cancel();
    _bootTimer = Timer(bootTimeout, () {
      if (_status == AuthStatus.unknown && !_disposed) {
        _bootFailed = true;
        notifyListeners();
      }
    });
    _authSub?.cancel();
    _authSub = repo.userChanges().listen(
      _onAuthUser,
      onError: (Object e) {
        AppLogger.w('Auth stream error: $e', tag: 'Auth');
      },
    );
  }

  void _onAuthUser(AuthUserInfo? info) {
    _authUser = info;
    if (info == null) {
      _stopDoc();
    } else if (_docUid != info.uid) {
      _watchDoc(info.uid);
    }
    _emit();
  }

  void _watchDoc(String uid) {
    _stopDoc();
    _docUid = uid;
    _docSub = _repo?.watchUserDoc(uid).listen(
      (doc) {
        _doc = doc;
        _docLoaded = true;
        _emit();
      },
      onError: (Object e) =>
          AppLogger.w('Profile stream error: $e', tag: 'Auth'),
    );
  }

  void _stopDoc() {
    _docSub?.cancel();
    _docSub = null;
    _docUid = null;
    _doc = null;
    _docLoaded = false;
  }

  /// Recomputes the public status and notifies listeners if it changed.
  void _emit() {
    if (_disposed || _frozen) return;
    if (_debugUser != null) return;
    final next = _repo == null
        ? AuthStatus.unauthenticated
        : resolveAuthStatus(user: _authUser, docLoaded: _docLoaded, doc: _doc);
    final shown = _minSplashDone ? next : AuthStatus.unknown;
    final nextUser =
        shown == AuthStatus.authenticated || shown == AuthStatus.blocked
        ? _doc
        : null;

    if (shown != AuthStatus.unknown) {
      _bootTimer?.cancel();
      _bootFailed = false;
    }
    if (shown == AuthStatus.authenticated &&
        nextUser != null &&
        _lastLoginTouchedFor != nextUser.uid) {
      _lastLoginTouchedFor = nextUser.uid;
      unawaited(_repo?.touchLastLogin(nextUser.uid));
    }
    if (shown == _status && nextUser == _user) return;
    _status = shown;
    _user = nextUser;
    notifyListeners();
  }

  /// Splash "Retry" after a slow/failed start.
  void retryBoot() {
    _bootFailed = false;
    notifyListeners();
    final uid = _authUser?.uid;
    if (uid != null) _watchDoc(uid);
    _start();
  }

  // ───────────────────────── Actions (called by screens) ─────────────────────────
  // Every method throws an `AppException` with a friendly message on failure.

  AuthRepository get _r {
    final repo = _repo;
    if (repo == null) {
      throw StateError(
        'Firebase is not configured. Run `flutterfire configure`.',
      );
    }
    return repo;
  }

  Future<void> signInWithEmail(String email, String password) =>
      _r.signInWithEmail(email, password);

  /// Creates the account + profile. The status is frozen during the work so
  /// the Register screen stays visible (and can show errors) until the end.
  Future<void> register(RegisterData data) => freezeWhile(() async {
    await _r.registerWithEmail(data);
    _authUser = _r.currentUser;
  });

  /// Runs [action] with the public status FROZEN, then applies whatever
  /// changed in one go. Used by Register and by Delete Account (M02): while
  /// the profile doc is deleted and then the login removed, the router must
  /// not bounce through "Complete profile" — it should go straight to Login
  /// at the end.
  Future<T> freezeWhile<T>(Future<T> Function() action) async {
    _frozen = true;
    try {
      return await action();
    } finally {
      _frozen = false;
      _emit();
    }
  }

  /// Admin-made account still verifying its email (no "Change email").
  bool get staffVerifying =>
      _status == AuthStatus.emailNotVerified && (_doc?.isStaffCreated ?? false);

  /// Staff profile while it must set its own password (Set Password page).
  UserModel? get pendingUser =>
      _status == AuthStatus.passwordSetupRequired ? _doc : null;

  /// Staff account (M29): temporary password → own password. The live
  /// profile then flips the status to authenticated.
  Future<void> completePasswordSetup({
    required String tempPassword,
    required String newPassword,
  }) => _r.setInitialPassword(
    tempPassword: tempPassword,
    newPassword: newPassword,
  );

  /// Signed-in user without a profile document (rare: e.g. it was removed)
  /// fills name + phone again → profile is created. Roll number comes from
  /// the university email.
  Future<void> completeProfile(RegisterData data) async {
    final info = _authUser;
    if (info == null) return;
    await _r.createProfile(uid: info.uid, data: data);
  }

  Future<void> resendVerificationEmail() => _r.sendEmailVerification();

  /// Reloads the Firebase user; returns true once the email is verified.
  Future<bool> checkEmailVerified() async {
    final fresh = await _r.reloadUser();
    _authUser = fresh;
    final verified = fresh?.emailVerified ?? false;
    if (verified && fresh != null && _docUid != fresh.uid) _watchDoc(fresh.uid);
    _emit();
    return verified;
  }

  Future<void> sendPasswordReset(String email) => _r.sendPasswordReset(email);

  /// Verify screen → "Paste the link" (when the email's button fails).
  /// True once THIS account is verified (false: link of another account).
  Future<bool> verifyEmailWithLink(String link) async {
    await _r.applyVerificationCode(_code(link, EmailActionMode.verifyEmail));
    return checkEmailVerified();
  }

  /// Reset email → "Paste the link": sets the new password in the app.
  Future<void> resetPasswordWithLink(String link, String newPassword) async {
    final code = _code(link, EmailActionMode.resetPassword);
    await _r.resetPasswordWithCode(code, newPassword);
  }

  static String _code(String link, EmailActionMode want) {
    final error = EmailActionLink.validate(link, want);
    if (error != null) throw AppException.validation(error);
    return EmailActionLink.tryParse(link)!.code;
  }

  /// Verify screen → "Change email": removes the unverified account.
  Future<void> deleteUnverifiedAccount() => _r.deleteUnverifiedAccount();

  Future<void> signOut() async {
    if (_debugUser != null) {
      _debugUser = null;
      _status = AuthStatus.unauthenticated;
      _user = null;
      notifyListeners();
      if (_repo == null) return;
    }
    _lastLoginTouchedFor = null;
    await _repo?.signOut();
    if (_repo == null) _emit();
  }

  // ───────────────────────── Debug only ─────────────────────────

  /// DEBUG ONLY: preview a role's panel without an account (no Firebase
  /// call). Ignored in release builds.
  void debugSignInAs(UserRole role) {
    if (!kDebugMode) return;
    _debugUser = demoUser(role);
    _status = AuthStatus.authenticated;
    _user = _debugUser;
    notifyListeners();
  }

  /// Demo profile used by the debug switcher.
  static UserModel demoUser(UserRole role) => UserModel(
    uid: 'demo-${role.value}',
    name: 'Ahmer Ali',
    searchName: 'ahmer ali',
    email: 's23binft1m01017@iub.edu.pk',
    rollNumber: 'S23BINFT1M01017',
    departmentCode: 'IT',
    departmentName: 'Department of Information Technology',
    facultyCode: 'FOC',
    facultyName: 'Faculty of Computing',
    role: role,
  );

  @override
  void dispose() {
    _disposed = true;
    _minSplashTimer?.cancel();
    _bootTimer?.cancel();
    _authSub?.cancel();
    _docSub?.cancel();
    super.dispose();
  }
}
