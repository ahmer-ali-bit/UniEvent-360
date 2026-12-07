import 'package:intl/intl.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/models/stats_models.dart';
import '../../../data/models/system_analytics_models.dart';
import '../../reports/logic/report_logic.dart';
import 'analytics_logic.dart';

/// Tabs of System Analytics (`/system/analytics`).
enum SystemTab {
  overview('Overview'),
  users('Users'),
  events('Events'),
  revenue('Revenue'),
  firebase('Firebase');

  const SystemTab(this.label);
  final String label;

  static SystemTab fromName(String? v) =>
      values.firstWhere((t) => t.name == v, orElse: () => overview);
}

/// Collections the Super Admin can count, with an average stored size
/// per document (KB). Users / events / bookings use the same averages as
/// the M29 Overview card (a booking's tickets are inside its 3 KB).
enum TrackedCollection {
  users('Users', FirestorePaths.users, 1.5),
  events('Events', FirestorePaths.events, 4),
  bookings('Bookings & tickets', FirestorePaths.bookings, 3),
  scans('Scan logs', FirestorePaths.scans, 0.5),
  auditLogs('Audit logs', FirestorePaths.auditLogs, 1),
  venues('Venues', FirestorePaths.venues, 2),
  supportChats('Support chats', FirestorePaths.supportChats, 1),
  duties('Volunteer duties', FirestorePaths.volunteerAssignments, 0.5),
  dutyLogs('Duty logs', FirestorePaths.dutyLogs, 0.5);

  const TrackedCollection(this.label, this.path, this.kb);
  final String label;
  final String path;
  final double kb;
}

/// Free-tier status from the highest usage ratio.
enum QuotaLevel {
  ok('Within free tier limits', 'Within limits'),
  warning('Approaching free tier limits', 'Near limit'),
  over('Over a free tier limit', 'Over limit');

  const QuotaLevel(this.label, this.short);
  final String label;

  /// Chip text on small cards.
  final String short;
}

/// Spark plan limits + app-side estimates. The app cannot read real
/// Firebase usage (that needs Cloud Monitoring), so these are estimates
/// from our own counters — the Console stays the source of truth.
abstract final class QuotaLogic {
  static const readsPerDay = 50000;
  static const writesPerDay = 20000;
  static const deletesPerDay = 20000;
  static const storageMb = 1024.0;
  static const authMau = 50000;

  static const warnAt = 0.7;

  /// Average document writes per counted action (same batch/transaction):
  /// sign-up = user + roll lock + 2 stats docs;
  /// booking = booking + ticket(s) + inventory + event counters +
  ///   3 stats docs + notification;
  /// scan = ticket + scan log + event counters + event live stats + daily.
  static const writesPerSignUp = 4;
  static const writesPerBooking = 8;
  static const writesPerScan = 5;

  static int writes(DailyStats d) =>
      d.newUsers * writesPerSignUp +
      d.bookings * writesPerBooking +
      d.scans * writesPerScan;

  static double collectionMb(TrackedCollection c, int docs) =>
      docs * c.kb / 1024;

  static double totalMb(Map<TrackedCollection, int> counts) =>
      counts.entries.fold(0, (s, e) => s + collectionMb(e.key, e.value));

  static QuotaLevel level(double ratio) => ratio >= 1
      ? QuotaLevel.over
      : ratio >= warnAt
      ? QuotaLevel.warning
      : QuotaLevel.ok;

  static QuotaLevel overall(Iterable<double> ratios) =>
      level(ratios.fold(0, (m, r) => r > m ? r : m));

  /// "1.2 GB" / "150 MB" / "12.4 MB" / "256 KB".
  static String mb(double v) => v >= 1024
      ? '${(v / 1024).toStringAsFixed(1)} GB'
      : v >= 100
      ? '${v.round()} MB'
      : v >= 1
      ? '${v.toStringAsFixed(1)} MB'
      : '${(v * 1024).round()} KB';

  /// "46% used".
  static String used(double ratio) =>
      '${(ratio * 100).toStringAsFixed(ratio < 0.1 ? 1 : 0)}%';
}

/// Pure maths + labels of M31.
abstract final class SystemLogic {
  static const months = 12;
  static const sparkPoints = 6;
  static const departmentSlices = 5;
  static const trendDays = 14;
  static const topCount = 3;

  /// Keys `yyyyMM` of the last [n] PKT months, oldest first (this month
  /// last).
  static List<String> lastMonths(DateTime now, {int n = months}) {
    final p = DateUtilsX.nowPkt(now);
    return [
      for (var k = n - 1; k >= 0; k--)
        DateUtilsX.monthKey(DateUtilsX.fromPkt(p.year, p.month - k, 1)),
    ];
  }

  static (int, int) _ym(String key) =>
      (int.parse(key.substring(0, 4)), int.parse(key.substring(4, 6)));

  /// `Jun '26`.
  static String monthLabel(String key) {
    final (y, m) = _ym(key);
    return DateFormat("MMM ''yy").format(DateTime(y, m));
  }

  /// `yyyyMMdd` keys of the last [n] PKT days, oldest first.
  static List<String> lastDays(DateTime now, {int n = trendDays}) {
    final p = DateUtilsX.nowPkt(now);
    return [
      for (var k = n - 1; k >= 0; k--)
        DateUtilsX.dayKey(DateUtilsX.fromPkt(p.year, p.month, p.day - k)),
    ];
  }

  /// `20 Oct` from a day key.
  static String dayLabel(String key) => DateFormat('d MMM').format(
    DateTime(
      int.parse(key.substring(0, 4)),
      int.parse(key.substring(4, 6)),
      int.parse(key.substring(6, 8)),
    ),
  );

  /// Month-over-month change in % of [money] (default real revenue;
  /// 0 when unknown).
  static List<double> growth(
    List<MonthStats> m, [
    int Function(MonthStats) money = _real,
  ]) => [
    for (var i = 1; i < m.length; i++)
      ReportLogic.trend(money(m[i]), money(m[i - 1])) ?? 0,
  ];

  static int _real(MonthStats m) => m.total;

  static List<double> tail(List<double> v, [int n = sparkPoints]) =>
      v.length <= n ? v : v.sublist(v.length - n);

  /// `Information Technology` from `Department of Information Technology`.
  static String departmentName(String code) =>
      (IubDirectory.department(code)?.name ?? code).replaceFirst(
        'Department of ',
        '',
      );

  /// Top [departmentSlices] departments (count desc, code breaks ties)
  /// + "Others" = everyone else of [total] (staff without a department
  /// included). Zero rows are dropped.
  static List<(String, int)> departments(Map<String, int> counts, int total) {
    final rows = [
      for (final e in counts.entries)
        if (e.value > 0) (e.key, e.value),
    ]..sort(_byCount);
    final top = rows.take(departmentSlices).toList();
    final shown = top.fold(0, (s, r) => s + r.$2);
    final rest = total - shown;
    return [
      for (final (code, n) in top) (departmentName(code), n),
      if (rest > 0) ('Others', rest),
    ];
  }

  /// Every department with users, busiest first (full list sheet).
  static List<(String, int)> allDepartments(Map<String, int> counts) => [
    for (final e in counts.entries)
      if (e.value > 0) (departmentName(e.key), e.value),
  ]..sort(_byCount);

  static int _byCount((String, int) a, (String, int) b) {
    final c = b.$2.compareTo(a.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  }

  /// Rows with a value, busiest first.
  static List<(String, int)> nonZero(Iterable<(String, int)> rows) => [
    for (final r in rows)
      if (r.$2 > 0) r,
  ]..sort(_byCount);

  /// `28%` share of [part] in [whole].
  static String share(int part, int whole) =>
      ReportLogic.percent(ReportLogic.ratio(part, whole));

  /// Real money first, then test money, then seats sold.
  static List<TopEvent> rankEvents(List<TopEvent> events) {
    int order(TopEvent a, TopEvent b) {
      final money = b.revenue.compareTo(a.revenue);
      if (money != 0) return money;
      final test = b.sandbox.compareTo(a.sandbox);
      if (test != 0) return test;
      final seats = b.event.counters.bookings.compareTo(
        a.event.counters.bookings,
      );
      return seats != 0 ? seats : a.event.title.compareTo(b.event.title);
    }

    return ([...events]..sort(order)).take(topCount).toList();
  }

  /// Organizers with money, real money first, then test money.
  static List<TopOrganizer> rankOrganizers(List<TopOrganizer> organizers) {
    int order(TopOrganizer a, TopOrganizer b) {
      final money = b.revenue.compareTo(a.revenue);
      if (money != 0) return money;
      final test = b.sandbox.compareTo(a.sandbox);
      return test != 0 ? test : a.name.compareTo(b.name);
    }

    final list = [
      for (final o in organizers)
        if (o.revenue > 0 || o.sandbox > 0) o,
    ]..sort(order);
    return list.take(topCount).toList();
  }

  /// Every month with every money / activity column.
  static String csv(List<MonthStats> months) => AnalyticsLogic.csv([
    [
      'Month',
      'Revenue (Rs.)',
      'Live (Rs.)',
      'Cash (Rs.)',
      'Sandbox (Rs.)',
      'Refunds (Rs.)',
      'Bookings',
      'New users',
      'Scans',
    ],
    for (final m in months)
      [
        monthLabel(m.key),
        m.total,
        m.live,
        m.cash,
        m.sandbox,
        -m.refunds,
        m.bookings,
        m.newUsers,
        m.scans,
      ],
  ]);

  /// One sentence the Super Admin can act on, straight from the console
  /// log: a missing index, a rules rejection and a quota problem otherwise
  /// all look like "could not load".
  static String failureHint(String code) => switch (code) {
    'permission-denied' =>
      'a Firestore RULE rejected this read — redeploy firestore.rules, '
          'and check that this account is active and has the right role',
    'failed-precondition' =>
      'a COMPOSITE INDEX is missing — open the link in the browser console '
          'and create it',
    'unavailable' || 'network' =>
      'the device could not reach Firestore — check the internet, then Retry',
    'resource-exhausted' =>
      'the free daily read quota is used up — try again tomorrow',
    _ => 'see the browser console for the underlying Firestore error',
  };

  static String fileName(DateTime at, String ext) =>
      'unievent-system-analytics-${DateUtilsX.dayKey(at)}.$ext';
}
