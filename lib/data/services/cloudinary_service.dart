import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';

/// Uploads images to Cloudinary's FREE plan with an UNSIGNED preset
/// (Firebase Storage needs the paid Blaze plan).
///
/// - Works on Android, iOS and Web (uses bytes, not `dart:io` files).
/// - Mobile: compresses to max 1600px / quality 75 JPEG before upload.
///   Web: pick with `imageQuality`/`maxWidth` in image_picker instead.
/// - Security lives in the preset: allowed formats, size limit, random ids,
///   no overwrite. The API secret is NEVER in the app.
/// - Unsigned uploads cannot delete files (needs the secret). Replaced images
///   simply stay in Cloudinary; that's fine within the free quota.
class CloudinaryService {
  CloudinaryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String _root = 'unievent360';

  Uri get _endpoint => Uri.parse(
    'https://api.cloudinary.com/v1_1/${AppConfig.cloudinaryCloudName}/image/upload',
  );

  /// Uploads one picked image and returns its `https://` URL.
  /// [folder] e.g. `events`, `profiles`, `venues`, `speakers`.
  Future<String> uploadImage(XFile file, {String folder = 'misc'}) async {
    if (!AppConfig.isCloudinaryConfigured) {
      throw const AppException(
        'config',
        'Image upload is not configured. Please contact support.',
      );
    }
    final raw = await file.readAsBytes();
    final bytes = await _compress(raw);
    if (bytes.lengthInBytes > AppConstants.maxUploadBytes) {
      throw AppException.validation(
        'This image is too large. Please choose an image under 10 MB.',
      );
    }
    try {
      return await _send(bytes, folder);
    } on AppException catch (e) {
      // Retry once for network hiccups only.
      if (e.code == 'network' || e.code == 'timeout') {
        return _send(bytes, folder);
      }
      rethrow;
    }
  }

  /// Uploads several images in order. [onProgress] gets (done, total).
  Future<List<String>> uploadMany(
    List<XFile> files, {
    String folder = 'misc',
    void Function(int done, int total)? onProgress,
  }) async {
    final urls = <String>[];
    for (var i = 0; i < files.length; i++) {
      urls.add(await uploadImage(files[i], folder: folder));
      onProgress?.call(i + 1, files.length);
    }
    return urls;
  }

  Future<Uint8List> _compress(Uint8List raw) async {
    if (kIsWeb) return raw;
    try {
      final out = await FlutterImageCompress.compressWithList(
        raw,
        minWidth: AppConstants.imageMaxDimension,
        minHeight: AppConstants.imageMaxDimension,
        quality: AppConstants.imageQuality,
        format: CompressFormat.jpeg,
      );
      // Keep the original if compression somehow made it bigger.
      return out.isNotEmpty && out.lengthInBytes < raw.lengthInBytes
          ? out
          : raw;
    } catch (e) {
      AppLogger.w(
        'Compression failed, uploading original: $e',
        tag: 'Cloudinary',
      );
      return raw;
    }
  }

  Future<String> _send(Uint8List bytes, String folder) async {
    final request = http.MultipartRequest('POST', _endpoint)
      ..fields['upload_preset'] = AppConfig.cloudinaryUploadPreset
      ..fields['folder'] = '$_root/$folder'
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: 'upload.jpg'),
      );
    try {
      final streamed = await _client
          .send(request)
          .timeout(AppConstants.uploadTimeout);
      final response = await http.Response.fromStream(streamed);
      final body = _decode(response.body);
      if (response.statusCode == 200) {
        final url = body['secure_url'];
        if (url is String && url.startsWith('https://')) return url;
        throw AppException.unknown('No secure_url in Cloudinary response');
      }
      final error = body['error'];
      final message = error is Map ? error['message']?.toString() : null;
      AppLogger.e(
        'Upload failed (${response.statusCode}): $message',
        tag: 'Cloudinary',
      );
      throw AppException('upload-failed', _friendly(message));
    } on TimeoutException {
      throw const AppException(
        'timeout',
        'Upload timed out. Please check your internet and try again.',
      );
    } on http.ClientException {
      throw AppException.network();
    }
  }

  static Map<String, dynamic> _decode(String body) {
    try {
      final v = jsonDecode(body);
      return v is Map<String, dynamic> ? v : const {};
    } catch (_) {
      return const {};
    }
  }

  static String _friendly(String? message) {
    final m = (message ?? '').toLowerCase();
    if (m.contains('format')) {
      return 'Only JPG, PNG or WEBP images are allowed.';
    }
    if (m.contains('size') || m.contains('too large')) {
      return 'This image is too large.';
    }
    if (m.contains('preset')) {
      return 'Image upload is not configured correctly. Please contact support.';
    }
    return 'Image upload failed. Please try again.';
  }

  void dispose() => _client.close();
}
