import 'package:intl/intl.dart';

import '../../../core/utils/date_utils.dart';
import '../../../data/models/event_model.dart';

/// Date range of the Reports tab.
enum ReportRange {
  thisMonth('This Month'),
  last30('Last 30 days'),
  custom('Custom range');

  const ReportRange(this.label);
  final String label;
}

/// One point of the revenue chart (a day, or a few days on long ranges).
class ReportBucket {
  const ReportBucket({
    required this.start,
    required this.end,
    required this.label,
  });

  final DateTime start;
  final DateTime end;
  final String label;
}

/// PKT whole days `[start, end)` as real instants.
class ReportPeriod {
  const ReportPeriod({
    required this.range,
    required this.start,
    required this.end,
  });

  /// [from]/[to] are calendar days (custom range, both included).
  factory ReportPeriod.of(
    ReportRange range,
    DateTime now, {
    DateTime? from,
    DateTime? to,
  }) {
    final p = DateUtilsX.nowPkt(now);
    final end = DateUtilsX.fromPkt(p.year, p.month, p.day + 1);
    switch (range) {
      case ReportRange.thisMonth:
        return ReportPeriod(
          range: range,
          start: DateUtilsX.fromPkt(p.year, p.month, 1),
          end: end,
        );
      case ReportRange.last30:
        return ReportPeriod(
          range: range,
          start: end.subtract(const Duration(days: 30)),
          end: end,
        );
      case ReportRange.custom:
        final a = from ?? p;
        final b = to ?? p;
        final last = DateUtilsX.fromPkt(b.year, b.month, b.day + 1);
        final stop = last.isAfter(end) ? end : last;
        var start = DateUtilsX.fromPkt(a.year, a.month, a.day);
        if (stop.difference(start).inDays > ReportLogic.maxDays) {
          start = stop.subtract(const Duration(days: ReportLogic.maxDays));
        }
        if (!start.isBefore(stop)) {
          start = stop.subtract(const Duration(days: 1));
        }
        return ReportPeriod(range: range, start: start, end: stop);
    }
  }

  final ReportRange range;
  final DateTime start;
  final DateTime end;

  int get days => end.difference(start).inDays;
  DateTime get lastDay => end.subtract(const Duration(days: 1));
  String get key =>
      '${start.millisecondsSinceEpoch}_${end.millisecondsSinceEpoch}';

  String get label => range == ReportRange.custom
      ? '${ReportLogic.day(start)} – ${ReportLogic.day(lastDay)}'
      : range.label;

  String get compareLabel => switch (range) {
    ReportRange.thisMonth => 'vs last month',
    ReportRange.last30 => 'vs previous 30 days',
    ReportRange.custom => 'vs previous period',
  };

  /// This month → the same days of last month; else the window before.
  ReportPeriod get previous {
    if (range == ReportRange.thisMonth) {
      final s = DateUtilsX.toPkt(start);
      final from = DateUtilsX.fromPkt(s.year, s.month - 1, 1);
      final to = DateUtilsX.fromPkt(s.year, s.month - 1, 1 + days);
      return ReportPeriod(
        range: range,
        start: from,
        end: to.isAfter(start) ? start : to,
      );
    }
    return ReportPeriod(
      range: range,
      start: start.subtract(end.difference(start)),
      end: start,
    );
  }

  /// At most [ReportLogic.maxBuckets] points.
  List<ReportBucket> buckets() {
    final step = (days / ReportLogic.maxBuckets).ceil().clamp(1, days);
    return [
      for (var i = 0; i < days; i += step)
        ReportBucket(
          start: start.add(Duration(days: i)),
          end: start.add(Duration(days: i + step > days ? days : i + step)),
          label: ReportLogic.day(start.add(Duration(days: i))),
        ),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod &&
      other.range == range &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(range, start, end);
}

/// Pure maths + labels of M24.
abstract final class ReportLogic {
  static const maxBuckets = 31;
  static const maxDays = 92;

  static String day(DateTime d) =>
      DateFormat('d MMM').format(DateUtilsX.toPkt(d));

  /// Percent change; null when there is nothing to compare with.
  static double? trend(int current, int previous) =>
      previous <= 0 ? null : (current - previous) * 100 / previous;

  static String trendLabel(double t) =>
      '${t >= 0 ? '↑' : '↓'} ${t.abs().toStringAsFixed(t.abs() < 10 ? 1 : 0)}%';

  static double? ratio(int part, int whole) =>
      whole <= 0 ? null : (part / whole).clamp(0, 1).toDouble();

  static String percent(double? r) =>
      r == null ? '—' : '${(r * 100).toStringAsFixed(r < 0.1 ? 1 : 0)}%';

  static String rating(double? r) => r == null ? '—' : r.toStringAsFixed(1);

  /// Scanned ÷ booked seats over events that already ended.
  static double? attendance(Iterable<EventModel> events, DateTime now) {
    var scanned = 0, booked = 0;
    for (final e in events) {
      if (e.endAt.isAfter(now) || e.counters.bookings <= 0) continue;
      booked += e.counters.bookings;
      scanned += e.counters.scanned.clamp(0, e.counters.bookings);
    }
    return ratio(scanned, booked);
  }

  /// (average, count) over every rating of [events].
  static (double?, int) ratings(Iterable<EventModel> events) {
    var sum = 0, count = 0;
    for (final e in events) {
      sum += e.counters.ratingSum;
      count += e.counters.ratingCount;
    }
    return (count == 0 ? null : sum / count, count);
  }

  static double? eventRating(EventModel e) =>
      e.counters.ratingCount == 0 ? null : e.averageRating;

  /// `14` → `2 PM`.
  static String hour(int h) {
    final x = h % 24;
    final h12 = x % 12 == 0 ? 12 : x % 12;
    return '$h12 ${x < 12 ? 'AM' : 'PM'}';
  }

  /// 24 hourly scans from `stats/live.hourly` ("HH" in PKT).
  static List<int> hours(Map<String, int> hourly) => [
    for (var h = 0; h < 24; h++) hourly[h.toString().padLeft(2, '0')] ?? 0,
  ];

  /// The busy part of the day: first..last hour with scans, ±1 hour.
  static (int, int)? window(List<int> hours) {
    final first = hours.indexWhere((v) => v > 0);
    if (first < 0) return null;
    final last = hours.lastIndexWhere((v) => v > 0);
    return ((first - 1).clamp(0, 23), (last + 1).clamp(0, 23));
  }

  static int? peak(List<int> hours) {
    var best = -1;
    for (var h = 0; h < hours.length; h++) {
      if (hours[h] > 0 && (best < 0 || hours[h] > hours[best])) best = h;
    }
    return best < 0 ? null : best;
  }

  /// Gates by scans, busiest first (name breaks ties).
  static List<(String, int)> gates(Map<String, int> counts) {
    final list = [
      for (final e in counts.entries)
        if (e.value > 0) (e.key, e.value),
    ];
    list.sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return list;
  }

  static String fileName(String title) {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'report-${slug.isEmpty ? 'event' : slug}.pdf';
  }
}
