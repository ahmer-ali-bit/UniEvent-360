import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/analytics_models.dart';
import 'package:unievent_360/data/models/stats_models.dart';
import 'package:unievent_360/features/analytics/logic/analytics_logic.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';

import '../../helpers/report_fakes.dart';
import '../../helpers/test_clock.dart';

DateTime day(int y, int m, int d) => DateTime(y, m, d);

/// `Oct '26` of the shifted month that [instant] falls in.
String mth(DateTime instant) =>
    DateFormat("MMM ''yy").format(DateUtilsX.toPkt(instant));

void main() {
  final now = reportNow;

  group('AnalyticsWindow', () {
    test('presets end tomorrow (PKT) and start on a month boundary', () {
      final p = DateUtilsX.toPkt(now);
      DateTime monthStart(int back) =>
          DateUtilsX.fromPkt(p.year, p.month - back, 1);
      final tomorrow = DateUtilsX.fromPkt(p.year, p.month, p.day + 1);

      final m = AnalyticsWindow.of(AnalyticsSpan.thisMonth, now);
      expect(m.start, monthStart(0));
      expect(m.end, tomorrow);
      expect(m.days, 25);
      expect(m.label, 'This month');
      expect(
        m.dates,
        '${ReportLogic.day(m.start)} – ${ReportLogic.day(m.lastDay)} '
        '${DateUtilsX.toPkt(m.lastDay).year}',
      );

      expect(AnalyticsWindow.of(AnalyticsSpan.last3, now).start, monthStart(2));
      expect(AnalyticsWindow.of(AnalyticsSpan.last6, now).start, monthStart(5));
      final y = AnalyticsWindow.of(AnalyticsSpan.last12, now);
      expect(y.start, monthStart(11));
    });

    test('custom: both days included, capped at today and 366 days', () {
      final w = AnalyticsWindow.of(
        AnalyticsSpan.custom,
        now,
        from: shiftDate(9, 1),
        to: shiftDate(9, 30),
      );
      expect(w.start, shiftPkt(9, 1));
      expect(w.end, shiftPkt(10, 1));
      expect(w.label, '${ReportLogic.day(pkt(9, 1))} – ${ReportLogic.day(pkt(9, 30))} '
          '${DateUtilsX.toPkt(pkt(9, 30)).year}');

      final future = AnalyticsWindow.of(
        AnalyticsSpan.custom,
        now,
        from: shiftDate(10, 20),
        to: shiftDate(12, 31),
      );
      expect(future.end, shiftPkt(10, 26));

      final long = AnalyticsWindow.of(
        AnalyticsSpan.custom,
        now,
        from: shiftDate(10, 25).subtract(const Duration(days: 3000)),
        to: shiftDate(10, 25),
      );
      expect(long.days, AnalyticsLogic.maxDays);
    });

    test('previous window has the same length', () {
      final w = AnalyticsWindow.of(AnalyticsSpan.last3, now);
      expect(w.previous.end, w.start);
      expect(w.previous.days, w.days);
    });

    test('allowed + preferred granularity', () {
      final m = AnalyticsWindow.of(AnalyticsSpan.thisMonth, now);
      expect(m.allowed, Granularity.values);
      expect(m.preferred, Granularity.daily);
      final six = AnalyticsWindow.of(AnalyticsSpan.last6, now);
      expect(six.allowed, [Granularity.weekly, Granularity.monthly]);
      expect(six.preferred, Granularity.monthly);
      final year = AnalyticsWindow.of(AnalyticsSpan.last12, now);
      expect(year.allowed, [Granularity.monthly]);
    });

    test('monthly buckets: partial last month, year in labels when needed', () {
      final six = AnalyticsWindow.of(AnalyticsSpan.last6, now);
      final b = six.buckets(Granularity.monthly);
      expect(b, hasLength(6));
      // The label of each bucket is the short month of its own start day.
      for (final x in b) {
        expect(x.label, DateFormat('MMM').format(DateUtilsX.toPkt(x.start)));
      }
      expect(
        DateUtilsX.toPkt(b.last.start).month,
        DateUtilsX.toPkt(now).month,
        reason: 'this month is last',
      );
      expect(b.last.start, shiftPkt(10, 1));
      expect(b.last.end, six.end);

      final year = AnalyticsWindow.of(AnalyticsSpan.last12, now);
      final y = year.buckets(Granularity.monthly);
      expect(y, hasLength(12));
      for (final x in y) {
        expect(x.label, mth(x.start));
      }
      expect(y.last.label, mth(y.last.start));
    });

    test('daily + weekly buckets cover the window', () {
      final m = AnalyticsWindow.of(AnalyticsSpan.thisMonth, now);
      final d = m.buckets(Granularity.daily);
      expect(d, hasLength(25));
      expect(d.first.label, ReportLogic.day(shiftPkt(10, 1)));
      final w = m.buckets(Granularity.weekly);
      expect(w, hasLength(4));
      expect(w.last.start, shiftPkt(10, 22));
      expect(w.last.end, m.end);
    });
  });

  group('AnalyticsLogic', () {
    test('versus + growth ends', () {
      final p = ReportPeriod.of(ReportRange.thisMonth, now);
      expect(
        AnalyticsLogic.versus(p.previous),
        'vs ${ReportLogic.day(pkt(9, 1))} – ${ReportLogic.day(pkt(9, 25))}',
      );
      final ends = AnalyticsLogic.growthEnds(p);
      // Each growth point is labelled with the month it closes.
      for (final e in ends) {
        expect(
          e.$2,
          DateFormat('MMM').format(
            DateUtilsX.toPkt(e.$1).subtract(const Duration(days: 1)),
          ),
        );
      }
      expect(
        ends.first.$1,
        DateUtilsX.fromPkt(
          DateUtilsX.toPkt(now).year,
          DateUtilsX.toPkt(now).month - 4,
          1,
        ),
      );
      expect(ends.last.$1, p.end);
    });

    test('department rows: names, labels, top 6 non-zero', () {
      expect(AnalyticsLogic.departmentQueries(), hasLength(15));
      expect(AnalyticsLogic.rowName('IT'), contains('Information Technology'));
      expect(AnalyticsLogic.rowLabel(AnalyticsLogic.facultyRow), 'Faculty');
      expect(
        AnalyticsLogic.rowName(AnalyticsLogic.universityRow),
        'University-wide events',
      );
      final rows = AnalyticsLogic.topRows({
        'IT': 3,
        'CS': 5,
        'SE': 3,
        'AI': 0,
        'EE': 1,
        'MATH': 1,
        'PHY': 1,
        'CHEM': 2,
      });
      expect(rows.map((r) => r.$1), ['CS', 'IT', 'SE', 'CHEM', 'EE', 'MATH']);
    });

    test('peak ignores zeros, first wins', () {
      expect(AnalyticsLogic.peak([0, 0]), isNull);
      expect(AnalyticsLogic.peak([1, 4, 4, 2]), 1);
    });

    test('category insight: growth, drop, busiest, nothing', () {
      expect(
        '${AnalyticsLogic.categoryInsight([('Workshop', 4, 2), ('Talk', 1, 1)])}',
        'Workshop category grew by 100%',
      );
      final drop = AnalyticsLogic.categoryInsight([
        ('Workshop', 1, 2),
        ('Talk', 3, 4),
      ]);
      expect(drop?.kind, InsightKind.drop);
      expect('$drop', 'Workshop category fell by 50%');
      final top = AnalyticsLogic.categoryInsight([
        ('Workshop', 1, 0),
        ('Talk', 3, 0),
      ]);
      expect('$top', 'Most events: Talk with 3 events');
      expect(AnalyticsLogic.categoryInsight([('Talk', 0, 0)]), isNull);
    });

    test('csv quotes cells with commas / quotes', () {
      expect(
        AnalyticsLogic.csv([
          ['a', 'b,c'],
          ['say "hi"', 2],
        ]),
        'a,"b,c"\n"say ""hi""",2\n',
      );
    });

    test('file name + metric parsing', () {
      final w = AnalyticsWindow.of(AnalyticsSpan.thisMonth, now);
      expect(
        AnalyticsLogic.fileName(ReportMetric.revenue, w, 'csv'),
        'unievent-revenue-report-${shiftDayKey(10, 1)}-${shiftDayKey(10, 25)}.csv',
      );
      expect(ReportMetric.fromName('users'), ReportMetric.users);
      expect(ReportMetric.fromName('nope'), ReportMetric.events);
    });
  });

  group('aggregates', () {
    test('EventAgg maths', () {
      const a = EventAgg(
        count: 2,
        bookings: 10,
        scanned: 6,
        ratingSum: 9,
        ratingCount: 2,
      );
      final b = a + const EventAgg(count: 1, bookings: 10, scanned: 4);
      expect(b.count, 3);
      expect(b.attendance, 0.5);
      expect(b.rating, 4.5);
      expect(EventAgg.zero.attendance, isNull);
      expect(EventAgg.zero.rating, isNull);
    });

    test('RevenueAgg: total = live + cash (sandbox apart)', () {
      final r = RevenueAgg.of(const [
        DailyStats(
          date: '20261001',
          revenueLive: 100,
          revenueCash: 50,
          revenueSandbox: 999,
          refunds: 20,
          bookings: 2,
        ),
        DailyStats(date: '20261002', revenueLive: 10, bookings: 1),
      ]);
      expect(r.total, 160);
      expect(r.sandbox, 999);
      expect(r.refunds, 20);
      expect(r.bookings, 3);
    });
  });
}
