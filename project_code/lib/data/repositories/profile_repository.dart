import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;

import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';
import '../../features/profile/logic/profile_logic.dart';
import '../models/user_model.dart';
import '../services/cloudinary_service.dart';
import 'base_repository.dart';
import 'bookmark_repository.dart';

/// Module M02 — the signed-in user's OWN profile & account.
///
/// Reading the profile is NOT done here: [AuthProvider] already watches
/// `users/{uid}` live, so every save below shows up on all screens
/// instantly (Firestore applies local writes immediately).
///
/// Free Spark plan: photos go to Cloudinary (free), and `firestore.rules`
/// only allows the user to change safe fields (name, phone, photo,
/// interests, notification settings) — never role, roll number or counters.
class ProfileRepository extends BaseRepository {
  ProfileRepository({
    super.firestore,
    FirebaseAuth? auth,
    required this._cloudinary,
  }) : _authOverride = auth;

  final FirebaseAuth? _authOverride;
  final CloudinaryService _cloudinary;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      db.doc(FirestorePaths.user(uid));

  // ───────────────────────── Profile fields ─────────────────────────

  /// Saves only the changed fields (+ server `updatedAt`).
  Future<void> updateProfile(String uid, ProfileUpdate update) {
    if (update.isEmpty) return Future.value();
    return safeCall(() async {
      await _doc(
        uid,
      ).update({...update.toMap(), 'updatedAt': FieldValue.serverTimestamp()});
      // Keep Firebase Auth's display name in sync (used by emails).
      final name = update.name;
      final user = _auth.currentUser;
      if (name != null && user != null) {
        try {
          await user.updateDisplayName(name);
        } catch (e) {
          AppLogger.w('displayName not synced: $e', tag: 'Profile');
        }
      }
    });
  }

  /// Compressed upload to Cloudinary `unievent360/profiles` → https URL.
  Future<String> uploadAvatar(XFile file) =>
      _cloudinary.uploadImage(file, folder: 'profiles');

  Future<void> updateInterests(String uid, List<String> tagIds) =>
      safeCall(() async {
        await _doc(uid).update({
          'interestTags': ProfileLogic.normalizeTags(tagIds),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

  Future<void> updateNotificationPrefs(String uid, NotificationPrefs prefs) =>
      safeCall(() async {
        await _doc(uid).update({
          'notificationPrefs': prefs.toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

  Future<void> setShowProfile(String uid, bool value) => safeCall(() async {
    await _doc(
      uid,
    ).update({'showProfile': value, 'updatedAt': FieldValue.serverTimestamp()});
  });

  // ───────────────────────── Security ─────────────────────────

  User _requireUser() {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw const AppException('unauthenticated', 'Please sign in again.');
    }
    return user;
  }

  /// Firebase asks for a fresh login before sensitive changes. We re-check
  /// the CURRENT password, which also proves it's really the owner.
  Future<void> _reauthenticate(User user, String password) async {
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: password,
    );
    await user.reauthenticateWithCredential(cred);
  }

  /// Delete Account step 1: proves the password BEFORE the final
  /// "type DELETE" step, so a wrong password is caught early.
  Future<void> verifyPassword(String password) => safeCall(() async {
    await _reauthenticate(_requireUser(), password);
  });

  /// Current password → new password (used by Change Password).
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => safeCall(() async {
    final user = _requireUser();
    if (currentPassword == newPassword) {
      throw AppException.validation(
        'The new password must be different from the current one.',
      );
    }
    await _reauthenticate(user, currentPassword);
    await user.updatePassword(newPassword);
  });

  /// Deletes the account for good: saved events (M10), then profile +
  /// roll-number lock (one batch), then the Firebase Auth user.
  Future<void> deleteAccount(String password) => safeCall(() async {
    final user = _requireUser();
    await _reauthenticate(user, password);
    final ref = _doc(user.uid);
    final snap = await ref.get();
    if (snap.data()?['role'] == 'superAdmin') {
      throw const AppException(
        'not-allowed',
        'The Super Admin account cannot be deleted.',
      );
    }
    await BookmarkRepository(firestore: firestore).removeAll(user.uid);
    final batch = db.batch();
    final roll = snap.data()?['rollNumber'];
    if (roll is String && roll.isNotEmpty) {
      batch.delete(db.doc(FirestorePaths.rollNumber(roll)));
    }
    if (snap.exists) batch.delete(ref);
    await batch.commit();
    await user.delete();
  });
}
