import 'package:intl/intl.dart';

import 'date_utils.dart';

/// Display formatters. All dates are shown in PKT.
abstract final class Formatters {
  static final NumberFormat _grouped = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _groupedDecimal = NumberFormat('#,##0.##', 'en_US');

  /// `Rs. 1,500` (decimals only when needed: `Rs. 99.5`). `0` → `Free` if [freeLabel].
  static String currency(num amount, {bool freeLabel = false}) {
    if (freeLabel && amount == 0) return 'Free';
    final isWhole = amount == amount.roundToDouble();
    final s = isWhole
        ? _grouped.format(amount)
        : _groupedDecimal.format(amount);
    return 'Rs. $s';
  }

  /// Compact currency for dashboards: `Rs. 850K`, `Rs. 1.2M`.
  static String currencyCompact(num amount) => 'Rs. ${compact(amount)}';

  /// 999 → `999`, 1200 → `1.2K`, 1500000 → `1.5M`, 2.3e9 → `2.3B`.
  static String compact(num n) {
    final neg = n < 0;
    final v = n.abs();
    String out;
    if (v < 1000) {
      out = v == v.roundToDouble()
          ? v.toInt().toString()
          : v.toStringAsFixed(1);
    } else if (v < 1000000) {
      out = '${_trim(v / 1000)}K';
    } else if (v < 1000000000) {
      out = '${_trim(v / 1000000)}M';
    } else {
      out = '${_trim(v / 1000000000)}B';
    }
    return neg ? '-$out' : out;
  }

  static String _trim(num v) {
    final s =
        (v * 10).floor() / 10; // floor so 1,999 → 1.9K (never over-reports)
    return s == s.roundToDouble() ? s.toInt().toString() : s.toStringAsFixed(1);
  }

  static String number(num n) => _grouped.format(n);

  // ---- Dates (PKT) ----
  /// `May 20, 2025`
  static String date(DateTime d) =>
      DateFormat('MMM d, y').format(DateUtilsX.toPkt(d));

  /// `May 20, 2025 (Tue)`
  static String dateWithDay(DateTime d) =>
      DateFormat('MMM d, y (EEE)').format(DateUtilsX.toPkt(d));

  /// `Tue, 20 May`
  static String shortDate(DateTime d) =>
      DateFormat('EEE, d MMM').format(DateUtilsX.toPkt(d));

  /// `10:00 AM`
  static String time(DateTime d) =>
      DateFormat('h:mm a').format(DateUtilsX.toPkt(d));

  /// `May 20, 2025 • 10:00 AM`
  static String dateTime(DateTime d) => '${date(d)} • ${time(d)}';

  /// `10:00 AM – 1:00 PM`
  static String timeRange(DateTime start, DateTime end) =>
      '${time(start)} – ${time(end)}';

  /// `20` and `MAY` for calendar-style date badges.
  static String dayNumber(DateTime d) =>
      DateFormat('d').format(DateUtilsX.toPkt(d));
  static String monthShort(DateTime d) =>
      DateFormat('MMM').format(DateUtilsX.toPkt(d)).toUpperCase();

  /// `Today, 3:00 PM` / `Tomorrow, 10:00 AM` / `May 20, 2025 • 10:00 AM`
  static String friendlyDateTime(DateTime d, {DateTime? now}) {
    if (DateUtilsX.isToday(d, now: now)) return 'Today, ${time(d)}';
    if (DateUtilsX.isTomorrow(d, now: now)) return 'Tomorrow, ${time(d)}';
    return dateTime(d);
  }

  /// `just now`, `2 min ago`, `3 hr ago`, `Yesterday`, `5 days ago`, else date.
  /// Future times: `in 5 min`, `in 2 hr`, `in 3 days`.
  static String relative(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final diff = n.difference(d);
    if (diff.isNegative) {
      final f = diff.abs();
      if (f.inMinutes < 1) return 'in a moment';
      if (f.inMinutes < 60) return 'in ${f.inMinutes} min';
      if (f.inHours < 24) return 'in ${f.inHours} hr';
      if (f.inDays < 7) return 'in ${f.inDays} day${f.inDays == 1 ? '' : 's'}';
      return date(d);
    }
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return date(d);
  }

  /// `02:15:09` / `3d 04:10:00` countdown text.
  static String countdown(Duration d) {
    if (d.isNegative) return '00:00:00';
    final days = d.inDays;
    final h = d.inHours.remainder(24).toString().padLeft(2, '0');
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return days > 0 ? '${days}d $h:$m:$s' : '$h:$m:$s';
  }

  /// `1.2 km` / `850 m`
  static String distance(double meters) => meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1)} km';

  /// `~15 min` / `~1 hr 20 min`
  /// `1 ticket`, `3 tickets` — proper singular/plural.
  static String tickets(int n) => n == 1 ? '1 ticket' : '$n tickets';

  /// `1 Ticket`, `3 Tickets` (row labels).
  static String ticketCount(int n) =>
      n == 1 ? '1 Ticket' : '$n Tickets';

  static String duration(Duration d) {
    if (d.inMinutes < 60) return '~${d.inMinutes.clamp(1, 59)} min';
    final m = d.inMinutes.remainder(60);
    return m == 0 ? '~${d.inHours} hr' : '~${d.inHours} hr $m min';
  }
}
