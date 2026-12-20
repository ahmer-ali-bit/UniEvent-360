import 'dart:math';

import 'package:uuid/uuid.dart';

import 'date_utils.dart';

/// Human-friendly ids. Uses a cryptographically secure random generator.
abstract final class IdGenerator {
  static final Random _secure = Random.secure();
  static const Uuid _uuid = Uuid();

  /// No 0/O/1/I to avoid confusion when read aloud or typed.
  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String _yyMMdd(DateTime now) {
    final p = DateUtilsX.toPkt(now);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(p.year % 100)}${two(p.month)}${two(p.day)}';
  }

  static String _digits(int n, Random rng) =>
      List.generate(n, (_) => rng.nextInt(10)).join();

  static String _chars(int n, Random rng) =>
      List.generate(n, (_) => _alphabet[rng.nextInt(_alphabet.length)]).join();

  /// `UE2505251234` → "UE" + yyMMdd (PKT) + 4 digits.
  static String bookingCode({DateTime? now, Random? random}) =>
      'UE${_yyMMdd(now ?? DateTime.now())}${_digits(4, random ?? _secure)}';

  /// `TXN_250525_K7Q2M` (sandbox payment transaction id).
  static String transactionId({DateTime? now, Random? random}) =>
      'TXN_${_yyMMdd(now ?? DateTime.now())}_${_chars(5, random ?? _secure)}';

  /// Random UUID v4 (ticket ids — impossible to guess).
  static String uuid() => _uuid.v4();
}
