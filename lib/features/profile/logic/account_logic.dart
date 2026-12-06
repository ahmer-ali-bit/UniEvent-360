import 'dart:convert';

import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/constants/enums.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/user_model.dart';

/// M02 Part 2 — pure helpers for Settings, Change Password and Delete
/// Account. No Firebase here → every rule is unit tested.
abstract final class AccountLogic {
  /// The exact word the user must type on the Delete Account screen.
  static const deleteWord = 'DELETE';

  /// "delete " / "Delete" do NOT count — it must be typed exactly, so the
  /// user really means it (spaces around it are forgiven).
  static bool isDeleteConfirmed(String typed) => typed.trim() == deleteWord;

  /// The Super Admin account is protected (rules + repository block it too).
  static bool canDeleteAccount(UserRole role) => role != UserRole.superAdmin;

  /// Validator for the NEW password: strong rules + must differ from the
  /// current one.
  static String? Function(String?) newPasswordValidator(
    String Function() current,
  ) {
    return (value) {
      final base = Validators.password(value);
      if (base != null) return base;
      if (value == current()) {
        return 'New password must be different from the current one';
      }
      return null;
    };
  }

  /// Firebase codes that mean "the password you typed is wrong".
  static bool isWrongPassword(String code) => const {
    'wrong-password',
    'invalid-credential',
    'INVALID_LOGIN_CREDENTIALS',
    'user-mismatch',
  }.contains(code);

  /// What we keep about the user — shown on the "Data & Privacy" sheet and
  /// copied as JSON by "Copy my data".
  static Map<String, Object?> exportData(UserModel u) => {
    'name': u.name,
    'email': u.email,
    'phone': u.phone,
    'role': u.role.value,
    if (u.rollNumber != null) 'rollNumber': u.rollNumber,
    if (u.departmentName != null) 'department': u.departmentName,
    if (u.facultyName != null) 'faculty': u.facultyName,
    'photo': u.photoUrl,
    'interestTags': u.interestTags,
    'notificationPrefs': u.notificationPrefs.toMap(),
    'showProfile': u.showProfile,
    'eventsAttended': u.eventsAttended,
    'certificatesCount': u.certificatesCount,
    'memberSince': u.createdAt?.toIso8601String(),
  };

  static String exportJson(UserModel u) =>
      const JsonEncoder.withIndent('  ').convert(exportData(u));

  /// "Version 1.0.0 (Build 1)".
  static String versionLabel(String version, String build) {
    if (version.isEmpty) return 'Version —';
    return build.isEmpty || build == version
        ? 'Version $version'
        : 'Version $version (Build $build)';
  }

  /// Reads the version from the installed app (pubspec `version:`).
  /// Never throws — tests / unknown platforms simply show "Version —".
  static Future<String> loadVersionLabel() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return versionLabel(info.version, info.buildNumber);
    } catch (_) {
      return versionLabel('', '');
    }
  }
}
