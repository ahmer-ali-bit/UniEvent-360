/// App-wide fixed numbers (business limits). Runtime-editable limits live in
/// `settings/app` (see `AppSettings`).
abstract final class AppConstants {
  /// Firestore page size for every paginated list.
  static const int pageSize = 20;

  /// Max writes we put in one Firestore batch (hard limit is 500).
  static const int batchLimit = 450;

  static const int maxGalleryImages = 6;
  static const int maxVenuePhotos = 5;
  static const int maxInterestTags = 5;
  static const int maxSpeakers = 10;
  static const int maxTiers = 6;

  /// Image compression before upload (Cloudinary free plan friendly).
  static const int imageMaxDimension = 1600;
  static const int imageQuality = 75;

  /// Cloudinary free plan rejects images bigger than 10 MB.
  static const int maxUploadBytes = 10 * 1024 * 1024;

  static const Duration networkTimeout = Duration(seconds: 20);
  static const Duration uploadTimeout = Duration(seconds: 60);

  /// Search keywords stored per event (array-contains search).
  static const int maxSearchKeywords = 80;

  static const String timeZone = 'Asia/Karachi';
  static const String campusName = 'IUB Baghdad-ul-Jadeed Campus';
  static const String city = 'Bahawalpur';
}
