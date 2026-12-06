import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;

import '../core/errors/app_exception.dart';
import '../data/models/user_model.dart';
import '../data/repositories/profile_repository.dart';
import '../features/profile/logic/profile_logic.dart';
import 'auth_provider.dart';

/// What the Edit Profile save is doing right now (shown on the button).
enum ProfileSaveStep { idle, uploadingPhoto, saving }

/// Module M02 — actions on the signed-in user's own profile.
///
/// The profile itself is read from [AuthProvider.user] (live Firestore
/// stream), so this class only WRITES and tracks the busy state. After a
/// save the new values appear everywhere automatically.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider({required this._auth, ProfileRepository? repository})
    : _repo = repository;

  final AuthProvider _auth;
  final ProfileRepository? _repo;

  ProfileSaveStep _step = ProfileSaveStep.idle;
  ProfileSaveStep get step => _step;
  bool get busy => _step != ProfileSaveStep.idle;

  UserModel? get user => _auth.user;

  /// Booked events still to come. The ticket wallet (M08) fills this;
  /// until then there are no tickets, so it is honestly 0.
  int get upcomingEvents => 0;

  void _set(ProfileSaveStep s) {
    _step = s;
    notifyListeners();
  }

  /// Repository + uid, or a friendly error (debug preview has no account).
  (ProfileRepository, String) _ready() {
    final repo = _repo;
    final uid = _auth.user?.uid;
    if (repo == null || uid == null || uid.startsWith('demo-')) {
      throw const AppException(
        'not-signed-in',
        'Sign in with a real account to save changes.',
      );
    }
    return (repo, uid);
  }

  /// Edit Profile → Save. Uploads the new photo first (if any), then saves
  /// all changed fields in ONE Firestore write.
  Future<void> saveProfile(ProfileUpdate update, {XFile? newPhoto}) async {
    if (busy) return;
    final (repo, uid) = _ready();
    try {
      var u = update;
      if (newPhoto != null) {
        _set(ProfileSaveStep.uploadingPhoto);
        u = u.withPhoto(await repo.uploadAvatar(newPhoto));
      }
      if (u.isEmpty) return;
      _set(ProfileSaveStep.saving);
      await repo.updateProfile(uid, u);
    } finally {
      _set(ProfileSaveStep.idle);
    }
  }

  Future<void> saveInterests(List<String> tagIds) async {
    if (busy) return;
    final (repo, uid) = _ready();
    _set(ProfileSaveStep.saving);
    try {
      await repo.updateInterests(uid, tagIds);
    } finally {
      _set(ProfileSaveStep.idle);
    }
  }

  Future<void> saveNotificationPrefs(NotificationPrefs prefs) {
    final (repo, uid) = _ready();
    return repo.updateNotificationPrefs(uid, prefs);
  }

  Future<void> setShowProfile(bool value) {
    final (repo, uid) = _ready();
    return repo.setShowProfile(uid, value);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final (repo, _) = _ready();
    _set(ProfileSaveStep.saving);
    try {
      await repo.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    } finally {
      _set(ProfileSaveStep.idle);
    }
  }

  /// Delete Account step 1 — checks the password (no data is touched).
  Future<void> verifyPassword(String password) async {
    final (repo, _) = _ready();
    _set(ProfileSaveStep.saving);
    try {
      await repo.verifyPassword(password);
    } finally {
      _set(ProfileSaveStep.idle);
    }
  }

  /// Deletes the account for good.
  ///
  /// The auth status is FROZEN during the work ([AuthProvider.freezeWhile]),
  /// so the router doesn't flash "Complete profile" when the profile doc
  /// disappears. [onDeleted] runs after the deletion but before the unfreeze
  /// — the screen uses it to play its success animation; then the router
  /// moves to Login.
  Future<void> deleteAccount(
    String password, {
    Future<void> Function()? onDeleted,
  }) async {
    final (repo, _) = _ready();
    _set(ProfileSaveStep.saving);
    try {
      await _auth.freezeWhile(() async {
        await repo.deleteAccount(password);
        if (onDeleted != null) await onDeleted();
      });
    } finally {
      _set(ProfileSaveStep.idle);
    }
  }
}
