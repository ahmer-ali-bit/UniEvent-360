import 'package:intl/intl.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../reports/logic/report_logic.dart';

/// Tabs of the Report Detail screen (`/a/report/:metric`).
enum ReportMetric {
  events('Events'),
  users('Users'),
  revenue('Revenue'),
  attendance('Attendance');

  const ReportMetric(this.label);
  final String label;

  static ReportMetric fromName(String? v) =>
      values.firstWhere((m) => m.name == v, orElse: () => events);
}

/// Date range presets of the Report Detail screen.
enum AnalyticsSpan {
  thisMonth('This month'),
  last3('Last 3 months'),
  last6('Last 6 months'),
  last12('Last 12 months'),
  custom('Custom range');

  const AnalyticsSpan(this.label);
  final String label;
}

/// Chart / table bucket size.
enum Granularity {
  daily('Daily', 'Day'),
  weekly('Weekly', 'Week'),
  monthly('Monthly', 'Month');

  const Granularity(this.label, this.unit);
  final String label;
  final String unit;
}

/// PKT whole days `[start, end)` of a Report Detail range.
class AnalyticsWindow {
  const AnalyticsWindow({
    required this.span,
    required this.start,
    required this.end,
  });

  /// [from]/[to] are calendar days (custom range, both included).
  factory AnalyticsWindow.of(
    AnalyticsSpan span,
    DateTime now, {
    DateTime? from,
    DateTime? to,
  }) {
    final p = DateUtilsX.nowPkt(now);
    final end = DateUtilsX.fromPkt(p.year, p.month, p.day + 1);
    DateTime months(int n) => DateUtilsX.fromPkt(p.year, p.month - n + 1, 1);
    switch (span) {
      case AnalyticsSpan.thisMonth:
        return AnalyticsWindow(span: span, start: months(1), end: end);
      case AnalyticsSpan.last3:
        return AnalyticsWindow(span: span, start: months(3), end: end);
      case AnalyticsSpan.last6:
        return AnalyticsWindow(span: span, start: months(6), end: end);
      case AnalyticsSpan.last12:
        return AnalyticsWindow(span: span, start: months(12), end: end);
      case AnalyticsSpan.custom:
        final a = from ?? p;
        final b = to ?? p;
        final last = DateUtilsX.fromPkt(b.year, b.month, b.day + 1);
        final stop = last.isAfter(end) ? end : last;
        var start = DateUtilsX.fromPkt(a.year, a.month, a.day);
        if (stop.difference(start).inDays > AnalyticsLogic.maxDays) {
          start = stop.subtract(const Duration(days: AnalyticsLogic.maxDays));
        }
        if (!start.isBefore(stop)) {
          start = stop.subtract(const Duration(days: 1));
        }
        return AnalyticsWindow(span: span, start: start, end: stop);
    }
  }

  final AnalyticsSpan span;
  final DateTime start;
  final DateTime end;

  int get days => end.difference(start).inDays;
  DateTime get lastDay => end.subtract(const Duration(days: 1));
  String get key =>
      '${start.millisecondsSinceEpoch}_${end.millisecondsSinceEpoch}';

  /// `1 May – 31 May 2026`.
  String get dates =>
      '${ReportLogic.day(start)} – ${ReportLogic.day(lastDay)} '
      '${DateUtilsX.toPkt(lastDay).year}';

  String get label => span == AnalyticsSpan.custom ? dates : span.label;

  /// The window of the same length right before this one.
  AnalyticsWindow get previous => AnalyticsWindow(
    span: span,
    start: start.subtract(end.difference(start)),
    end: start,
  );

  /// Day ≤ 31 days, week ≤ 31 weeks, month always.
  List<Granularity> get allowed => [
    if (days <= AnalyticsLogic.maxBuckets) Granularity.daily,
    if (days <= AnalyticsLogic.maxBuckets * 7) Granularity.weekly,
    Granularity.monthly,
  ];

  Granularity get preferred => days <= AnalyticsLogic.maxBuckets
      ? Granularity.daily
      : Granularity.monthly;

  List<ReportBucket> buckets(Granularity g) {
    final out = <ReportBucket>[];
    switch (g) {
      case Granularity.daily:
      case Granularity.weekly:
        final step = g == Granularity.daily ? 1 : 7;
        for (var i = 0; i < days; i += step) {
          final s = start.add(Duration(days: i));
          final e = start.add(
            Duration(days: i + step > days ? days : i + step),
          );
          out.add(ReportBucket(start: s, end: e, label: ReportLogic.day(s)));
        }
      case Granularity.monthly:
        final first = DateUtilsX.toPkt(start).year;
        final years = DateUtilsX.toPkt(lastDay).year != first;
        var s = start;
        while (s.isBefore(end)) {
          final p = DateUtilsX.toPkt(s);
          final next = DateUtilsX.fromPkt(p.year, p.month + 1, 1);
          final e = next.isAfter(end) ? end : next;
          out.add(
            ReportBucket(
              start: s,
              end: e,
              label: DateFormat(years ? "MMM ''yy" : 'MMM').format(p),
            ),
          );
          s = e;
        }
    }
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is AnalyticsWindow &&
      other.span == span &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(span, start, end);
}

/// One line of the Insights card: [text] then [strong] in colour.
class Insight {
  const Insight(this.kind, this.text, this.strong);

  final InsightKind kind;
  final String text;
  final String strong;

  @override
  String toString() => '$text$strong';
}

enum InsightKind { peak, growth, drop, top }

/// Pure maths + labels of M28.
abstract final class AnalyticsLogic {
  static const maxBuckets = 31;
  static const maxDays = 366;

  /// Documents per event query when counters are totalled in Dart.
  ///
  /// The KPI totals pick only `counters.*` and add them up client-side, so no
  /// `sum()` — and therefore no per-counter composite index — is needed. Held
  /// events in one period are a few dozen; the cap only stops a pathological
  /// project from streaming tens of thousands of docs.
  static const scanCap = 5000;
  static const growthPoints = 6;
  static const departmentRows = 6;

  /// Event statuses that count as "held" in admin analytics.
  static const held = ['approved', 'postponed', 'completed'];

  /// `vs 1 Sep – 25 Sep`.
  static String versus(ReportPeriod previous) =>
      'vs ${ReportLogic.day(previous.start)} – '
      '${ReportLogic.day(previous.lastDay)}';

  /// Ends of the User Growth points: 5 month boundaries + [period]'s end.
  static List<(DateTime, String)> growthEnds(ReportPeriod period) {
    final p = DateUtilsX.toPkt(period.lastDay);
    return [
      for (var k = growthPoints - 1; k >= 1; k--)
        (
          DateUtilsX.fromPkt(p.year, p.month - k + 1, 1),
          DateFormat('MMM').format(DateTime.utc(p.year, p.month - k)),
        ),
      (period.end, DateFormat('MMM').format(p)),
    ];
  }

  /// Short row label + full name per department code; plus the
  /// faculty-wide and university-wide rows.
  static const facultyRow = 'FACULTY';
  static const universityRow = 'UNIVERSITY';

  static String rowName(String code) => switch (code) {
    facultyRow => 'Faculty-wide events',
    universityRow => 'University-wide events',
    _ => IubDirectory.department(code)?.name ?? code,
  };

  static String rowLabel(String code) => switch (code) {
    facultyRow => 'Faculty',
    universityRow => 'University',
    _ => code,
  };

  /// Every row to count: department codes, then the two wide levels.
  static List<(String, EventLevel)> departmentQueries() => [
    for (final d in IubDirectory.departments) (d.code, EventLevel.department),
    (facultyRow, EventLevel.faculty),
    (universityRow, EventLevel.university),
  ];

  /// Busiest first (name breaks ties), zeros dropped, at most 6.
  static List<(String, int)> topRows(Map<String, int> counts) {
    final list = [
      for (final e in counts.entries)
        if (e.value > 0) (e.key, e.value),
    ];
    list.sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return list.take(departmentRows).toList();
  }

  /// Index of the highest value (first wins); null when all are ≤ 0.
  static int? peak(List<double> values) {
    var best = -1;
    for (var i = 0; i < values.length; i++) {
      if (values[i] > 0 && (best < 0 || values[i] > values[best])) best = i;
    }
    return best < 0 ? null : best;
  }

  /// Category growth line from (label, current, previous) counts.
  static Insight? categoryInsight(List<(String, int, int)> categories) {
    final compared = [
      for (final c in categories)
        if (c.$3 > 0) (c.$1, ReportLogic.trend(c.$2, c.$3)!),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (compared.isNotEmpty) {
      final (name, t) = compared.first;
      final pct = '${t.abs().toStringAsFixed(t.abs() < 10 ? 1 : 0)}%';
      if (t > 0) {
        return Insight(InsightKind.growth, '$name category grew by ', pct);
      }
      final (low, l) = compared.last;
      if (l < 0) {
        final lp = '${l.abs().toStringAsFixed(l.abs() < 10 ? 1 : 0)}%';
        return Insight(InsightKind.drop, '$low category fell by ', lp);
      }
    }
    final busy = [
      for (final c in categories)
        if (c.$2 > 0) c,
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (busy.isEmpty) return null;
    final (name, n, _) = busy.first;
    return Insight(
      InsightKind.top,
      'Most events: $name with ',
      '$n ${n == 1 ? 'event' : 'events'}',
    );
  }

  /// One CSV cell (quotes when needed).
  static String cell(Object v) {
    final s = '$v';
    return s.contains(RegExp('[",\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  static String csv(List<List<Object>> rows) =>
      '${rows.map((r) => r.map(cell).join(',')).join('\n')}\n';

  static String fileName(ReportMetric m, AnalyticsWindow w, String ext) =>
      'unievent-${m.name}-report-${DateUtilsX.dayKey(w.start)}-'
      '${DateUtilsX.dayKey(w.lastDay)}.$ext';
}
