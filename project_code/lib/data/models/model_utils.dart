import 'package:cloud_firestore/cloud_firestore.dart';

/// Defensive readers for Firestore maps. A missing or wrong-typed field never
/// crashes the app — it falls back to a safe default instead.
abstract final class Fx {
  static String str(Object? v, [String fallback = '']) =>
      v is String ? v : (v == null ? fallback : v.toString());

  static String? strOrNull(Object? v) => v is String && v.isNotEmpty ? v : null;

  static int integer(Object? v, [int fallback = 0]) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static double dbl(Object? v, [double fallback = 0]) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  static double? dblOrNull(Object? v) => v is num ? v.toDouble() : null;

  static bool boolean(Object? v, [bool fallback = false]) =>
      v is bool ? v : fallback;

  static DateTime? dateOrNull(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    if (v is String) return DateTime.tryParse(v);
    return null;
  }

  /// Missing dates become "now" so the UI never shows 1970.
  static DateTime date(Object? v) => dateOrNull(v) ?? DateTime.now();

  static List<String> strList(Object? v) => v is List
      ? v.whereType<String>().toList(growable: false)
      : const <String>[];

  static Map<String, dynamic> map(Object? v) => v is Map
      ? v.map((key, value) => MapEntry(key.toString(), value))
      : <String, dynamic>{};

  static List<Map<String, dynamic>> mapList(Object? v) => v is List
      ? v.whereType<Map>().map(map).toList(growable: false)
      : const <Map<String, dynamic>>[];

  static Map<String, int> intMap(Object? v) =>
      map(v).map((key, value) => MapEntry(key, integer(value)));

  static Timestamp ts(DateTime d) => Timestamp.fromDate(d);

  static Timestamp? tsOrNull(DateTime? d) =>
      d == null ? null : Timestamp.fromDate(d);
}
