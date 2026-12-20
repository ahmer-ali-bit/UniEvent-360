import '../../core/utils/formatters.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/reports/logic/report_logic.dart';
import 'event_sub_models.dart';
import 'stats_models.dart';

/// One `count()` + 4 `sum()` aggregate over held events.
class EventAgg {
  const EventAgg({
    this.count = 0,
    this.bookings = 0,
    this.scanned = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
  });

  static const zero = EventAgg();

  final int count;
  final int bookings;
  final int scanned;
  final int ratingSum;
  final int ratingCount;

  double? get attendance => ReportLogic.ratio(scanned, bookings);
  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;

  EventAgg operator +(EventAgg o) => EventAgg(
    count: count + o.count,
    bookings: bookings + o.bookings,
    scanned: scanned + o.scanned,
    ratingSum: ratingSum + o.ratingSum,
    ratingCount: ratingCount + o.ratingCount,
  );
}

/// Σ of `stats/daily_*` docs. Real revenue = live + cash (sandbox is test
/// money and shown apart).
class RevenueAgg {
  const RevenueAgg({
    this.live = 0,
    this.sandbox = 0,
    this.cash = 0,
    this.refunds = 0,
    this.bookings = 0,
  });

  factory RevenueAgg.of(Iterable<DailyStats> days) {
    var live = 0, sandbox = 0, cash = 0, refunds = 0, bookings = 0;
    for (final d in days) {
      live += d.revenueLive;
      sandbox += d.revenueSandbox;
      cash += d.revenueCash;
      refunds += d.refunds;
      bookings += d.bookings;
    }
    return RevenueAgg(
      live: live,
      sandbox: sandbox,
      cash: cash,
      refunds: refunds,
      bookings: bookings,
    );
  }

  static const zero = RevenueAgg();

  final int live;
  final int sandbox;
  final int cash;
  final int refunds;
  final int bookings;

  int get total => live + cash;
}

/// Analytics screen (`/a/analytics`) data for one [period].
class AnalyticsOverview {
  const AnalyticsOverview({
    required this.period,
    required this.growth,
    required this.usersPrev,
    required this.events,
    required this.eventsPrev,
    required this.revenue,
    required this.revenuePrev,
    required this.departments,
    required this.at,
    required this.reads,
  });

  final ReportPeriod period;

  /// Total users at the end of each of the last 6 months (label, count).
  final List<(String, int)> growth;
  final int usersPrev;
  final EventAgg events;
  final EventAgg eventsPrev;
  final RevenueAgg revenue;
  final RevenueAgg revenuePrev;

  /// (row code, events) busiest first, see [AnalyticsLogic.topRows].
  final List<(String, int)> departments;
  final DateTime at;
  final int reads;

  int get users => growth.isEmpty ? 0 : growth.last.$2;
  double? get usersTrend => ReportLogic.trend(users, usersPrev);
  double? get eventsTrend => ReportLogic.trend(events.count, eventsPrev.count);
  double? get revenueTrend =>
      ReportLogic.trend(revenue.total, revenuePrev.total);
  String get versus => AnalyticsLogic.versus(period.previous);
}

/// Report Detail (`/a/report/:metric`) data: every metric per bucket.
class AnalyticsReport {
  const AnalyticsReport({
    required this.window,
    required this.granularity,
    required this.buckets,
    required this.events,
    required this.money,
    required this.newUsers,
    required this.usersBase,
    required this.categories,
    required this.at,
    required this.reads,
  });

  final AnalyticsWindow window;
  final Granularity granularity;
  final List<ReportBucket> buckets;
  final List<EventAgg> events;
  final List<RevenueAgg> money;
  final List<int> newUsers;

  /// Users created before the window.
  final int usersBase;

  /// (category label, this window, previous window) event counts.
  final List<(String, int, int)> categories;
  final DateTime at;
  final int reads;

  EventAgg get eventsTotal => events.fold(EventAgg.zero, (a, b) => a + b);

  RevenueAgg get moneyTotal => RevenueAgg(
    live: money.fold(0, (s, m) => s + m.live),
    sandbox: money.fold(0, (s, m) => s + m.sandbox),
    cash: money.fold(0, (s, m) => s + m.cash),
    refunds: money.fold(0, (s, m) => s + m.refunds),
    bookings: money.fold(0, (s, m) => s + m.bookings),
  );

  int get newUsersTotal => newUsers.fold(0, (s, n) => s + n);

  /// Total users at the end of each bucket.
  List<int> get totalUsers {
    var running = usersBase;
    return [for (final n in newUsers) running += n];
  }

  bool get isEmpty =>
      eventsTotal.count == 0 &&
      newUsersTotal == 0 &&
      moneyTotal.bookings == 0 &&
      moneyTotal.total == 0 &&
      moneyTotal.sandbox == 0;

  /// Chart values of [m] (attendance in %).
  List<double> values(ReportMetric m) => switch (m) {
    ReportMetric.events => [for (final e in events) e.count.toDouble()],
    ReportMetric.users => [for (final n in totalUsers) n.toDouble()],
    ReportMetric.revenue => [for (final r in money) r.total.toDouble()],
    ReportMetric.attendance => [
      for (final e in events) (e.attendance ?? 0) * 100,
    ],
  };

  /// Row highlighted in the table (users → most sign-ups).
  int? peak(ReportMetric m) => AnalyticsLogic.peak(
    m == ReportMetric.users
        ? [for (final n in newUsers) n.toDouble()]
        : values(m),
  );

  List<Insight> insights(ReportMetric m) {
    final out = <Insight>[];
    final unit = granularity.unit.toLowerCase();
    if (peak(m) case final i?) {
      final label = buckets[i].label;
      out.add(switch (m) {
        ReportMetric.events => Insight(
          InsightKind.peak,
          'Peak $unit: $label with ',
          '${events[i].count} events',
        ),
        ReportMetric.users => Insight(
          InsightKind.peak,
          'Most sign-ups: $label with ',
          '+${newUsers[i]} users',
        ),
        ReportMetric.revenue => Insight(
          InsightKind.peak,
          'Peak $unit: $label with ',
          Formatters.currencyCompact(money[i].total),
        ),
        ReportMetric.attendance => Insight(
          InsightKind.peak,
          'Best attendance: $label at ',
          ReportLogic.percent(events[i].attendance),
        ),
      });
    }
    if (AnalyticsLogic.categoryInsight(categories) case final c?) out.add(c);
    return out;
  }

  /// Every bucket with every column (opens in Excel / Sheets).
  String csv() {
    final users = totalUsers;
    return AnalyticsLogic.csv([
      [
        granularity.unit,
        'From',
        'To',
        'Events',
        'Bookings',
        'Revenue (Rs.)',
        'Sandbox (Rs.)',
        'Refunds (Rs.)',
        'New users',
        'Total users',
        'Attendance %',
        'Avg rating',
      ],
      for (final (i, b) in buckets.indexed)
        [
          b.label,
          ReportLogic.day(b.start),
          ReportLogic.day(b.end.subtract(const Duration(days: 1))),
          events[i].count,
          money[i].bookings,
          money[i].total,
          money[i].sandbox,
          -money[i].refunds,
          newUsers[i],
          users[i],
          switch (events[i].attendance) {
            final a? => (a * 100).toStringAsFixed(1),
            null => '',
          },
          switch (events[i].rating) {
            final r? => r.toStringAsFixed(1),
            null => '',
          },
        ],
    ]);
  }
}

/// A Q&A question with 3+ reports (from the `questions` collection group).
class ReportedQuestion {
  const ReportedQuestion({
    required this.eventId,
    required this.eventTitle,
    required this.question,
  });

  final String eventId;
  final String eventTitle;
  final QuestionModel question;
}
