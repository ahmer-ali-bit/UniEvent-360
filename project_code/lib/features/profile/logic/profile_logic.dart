import '../../../core/constants/enums.dart';
import '../../../core/constants/interest_tags.dart';
import '../../../data/models/user_model.dart';
import '../../auth/logic/auth_validators.dart';

/// Only the fields that really changed on the Edit Profile form.
///
/// Pure Dart (no Firebase) → easy to unit test. The repository turns it
/// into a Firestore `update()` map. Untouched fields are never sent, so
/// one save = one small write.
class ProfileUpdate {
  const ProfileUpdate({
    this.name,
    this.phone,
    this.photoUrl,
    this.removePhoto = false,
  });

  final String? name;
  final String? phone;

  /// New Cloudinary URL (set after the upload finished).
  final String? photoUrl;

  /// User tapped "Remove photo" → `photoUrl` becomes null.
  final bool removePhoto;

  bool get isEmpty =>
      name == null && phone == null && photoUrl == null && !removePhoto;

  /// Firestore fields for `users/{uid}` (without `updatedAt`).
  Map<String, dynamic> toMap() => {
    if (name != null) 'name': name,
    if (name != null) 'searchName': name!.toLowerCase(),
    if (phone != null) 'phone': phone,
    if (photoUrl != null) 'photoUrl': photoUrl,
    if (photoUrl == null && removePhoto) 'photoUrl': null,
  };

  ProfileUpdate withPhoto(String url) =>
      ProfileUpdate(name: name, phone: phone, photoUrl: url);

  /// Compares the form with the saved profile.
  /// [phoneInput] is what the user typed after "+92" (e.g. `3001234567`).
  static ProfileUpdate diff(
    UserModel user, {
    required String nameInput,
    required String phoneInput,
    bool removePhoto = false,
  }) {
    final name = ProfileLogic.cleanName(nameInput);
    final digits = AuthValidators.mobileDigits(phoneInput);
    final phone = digits.isEmpty ? '' : AuthValidators.toE164(digits);
    return ProfileUpdate(
      name: name == user.name ? null : name,
      phone: phone == user.phone ? null : phone,
      removePhoto: removePhoto && (user.photoUrl?.isNotEmpty ?? false),
    );
  }
}

abstract final class ProfileLogic {
  /// "  Ahmer   Ali " → "Ahmer Ali".
  static String cleanName(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// `+923001234567` → `3001234567` (what the +92 field shows).
  static String phoneForField(String e164) =>
      e164.isEmpty ? '' : AuthValidators.mobileDigits(e164);

  /// Students/volunteers see event stats + interests; staff don't need them.
  static bool showsStudentStuff(UserRole role) =>
      role == UserRole.student || role == UserRole.volunteer;

  /// Keeps only known tag ids, without duplicates, in catalogue order
  /// (so "same selection, different tap order" is not a change).
  static List<String> normalizeTags(Iterable<String> ids) {
    final set = ids.toSet();
    return [
      for (final t in InterestTags.all)
        if (set.contains(t.id)) t.id,
    ];
  }

  static bool sameTags(Iterable<String> a, Iterable<String> b) {
    final x = normalizeTags(a);
    final y = normalizeTags(b);
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }

  /// Search box on the Interests screen (case-insensitive, by label).
  static List<InterestTag> filterTags(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return InterestTags.all;
    return [
      for (final t in InterestTags.all)
        if (t.label.toLowerCase().contains(q) || t.id.contains(q)) t,
    ];
  }

  /// "Member since Oct 2026".
  static String memberSince(DateTime? createdAt) {
    if (createdAt == null) return 'New member';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return 'Member since ${months[createdAt.month - 1]} ${createdAt.year}';
  }
}
