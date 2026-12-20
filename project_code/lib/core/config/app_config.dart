/// Compile-time configuration read from `--dart-define-from-file=env.json`.
///
/// Run the app with:
///   flutter run --dart-define-from-file=env.json
///
/// `env.json` is git-ignored. Copy `env.example.json` → `env.json` and fill it.
abstract final class AppConfig {
  static const String appName = 'UniEvent 360';

  static const String cloudinaryCloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
  );
  static const String cloudinaryUploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
  );

  /// 32 characters (AES-256 key) used to encrypt QR ticket payloads.
  static const String qrAesKey = String.fromEnvironment('QR_AES_KEY');

  /// Secret used to sign QR ticket payloads (HMAC-SHA256).
  static const String qrHmacKey = String.fromEnvironment('QR_HMAC_KEY');

  static const String supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'support@iub.edu.pk',
  );
  static const String supportPhone = String.fromEnvironment(
    'SUPPORT_PHONE',
    defaultValue: '+92620000000',
  );

  static bool get isCloudinaryConfigured =>
      cloudinaryCloudName.isNotEmpty && cloudinaryUploadPreset.isNotEmpty;

  static bool get isQrConfigured =>
      qrAesKey.length == 32 && qrHmacKey.isNotEmpty;

  /// Human readable list of missing keys (shown in the debug gallery).
  static List<String> get missingKeys => [
    if (cloudinaryCloudName.isEmpty) 'CLOUDINARY_CLOUD_NAME',
    if (cloudinaryUploadPreset.isEmpty) 'CLOUDINARY_UPLOAD_PRESET',
    if (qrAesKey.length != 32) 'QR_AES_KEY (must be exactly 32 chars)',
    if (qrHmacKey.isEmpty) 'QR_HMAC_KEY',
  ];
}
