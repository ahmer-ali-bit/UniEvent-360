import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

import '../../core/config/app_config.dart';

/// What a ticket QR carries (no personal data).
class QrPayload {
  const QrPayload({
    required this.ticketId,
    required this.eventId,
    required this.version,
  });

  final String ticketId;
  final String eventId;
  final int version;
}

enum QrStatus { ok, invalidFormat, badSignature }

class QrDecodeResult {
  const QrDecodeResult(this.status, [this.payload]);

  final QrStatus status;
  final QrPayload? payload;

  bool get isOk => status == QrStatus.ok;
}

/// Ticket QR = `UE360:` + base64url(12-byte IV + AES-256-GCM(JSON)) + `.` +
/// first 16 hex chars of HMAC-SHA256. Fake / edited QRs fail at the gate
/// before any read. The key ships inside the app, so it is NOT a real
/// secret: the gate (M15) always confirms the ticket in Firestore.
class QrCryptoService {
  QrCryptoService({required String aesKey, required String hmacKey})
    : assert(aesKey.length == 32, 'QR_AES_KEY must be 32 characters'),
      _aes = Encrypter(AES(Key.fromUtf8(aesKey), mode: AESMode.gcm)),
      _hmac = Hmac(sha256, utf8.encode(hmacKey));

  /// Null when the keys are missing from `env.json`.
  static QrCryptoService? fromConfig() => AppConfig.isQrConfigured
      ? QrCryptoService(
          aesKey: AppConfig.qrAesKey,
          hmacKey: AppConfig.qrHmacKey,
        )
      : null;

  static const String prefix = 'UE360:';
  static const int version = 1;

  final Encrypter _aes;
  final Hmac _hmac;

  String _sign(String body) =>
      _hmac.convert(utf8.encode(body)).toString().substring(0, 16);

  String encode(String ticketId, String eventId) {
    final iv = IV.fromSecureRandom(12);
    final sealed = _aes.encrypt(
      jsonEncode({'t': ticketId, 'e': eventId, 'v': version}),
      iv: iv,
    );
    final body = base64Url.encode([...iv.bytes, ...sealed.bytes]);
    return '$prefix$body.${_sign(body)}';
  }

  QrDecodeResult decode(String raw) {
    final text = raw.trim();
    if (!text.startsWith(prefix)) {
      return const QrDecodeResult(QrStatus.invalidFormat);
    }
    final rest = text.substring(prefix.length);
    final dot = rest.lastIndexOf('.');
    if (dot <= 0) return const QrDecodeResult(QrStatus.invalidFormat);
    final body = rest.substring(0, dot);
    if (!_sameText(_sign(body), rest.substring(dot + 1))) {
      return const QrDecodeResult(QrStatus.badSignature);
    }
    try {
      final bytes = base64Url.decode(body);
      if (bytes.length <= 12 + 16) {
        return const QrDecodeResult(QrStatus.invalidFormat);
      }
      final json = jsonDecode(
        _aes.decrypt(
          Encrypted(bytes.sublist(12)),
          iv: IV(bytes.sublist(0, 12)),
        ),
      );
      if (json is! Map ||
          json['t'] is! String ||
          json['e'] is! String ||
          json['v'] is! int) {
        return const QrDecodeResult(QrStatus.invalidFormat);
      }
      return QrDecodeResult(
        QrStatus.ok,
        QrPayload(
          ticketId: json['t'] as String,
          eventId: json['e'] as String,
          version: json['v'] as int,
        ),
      );
    } catch (_) {
      return const QrDecodeResult(QrStatus.badSignature);
    }
  }

  /// Constant-time compare (no timing hints).
  static bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
