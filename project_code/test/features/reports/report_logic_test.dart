import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';

import '../../helpers/report_fakes.dart';
import '../../helpers/test_clock.dart';

/// M24 — periods, buckets and report maths.
void main() {
  group('ReportPeriod', () {
    test('this month: 1st (PKT) → end of today, previous = same days', () {
      final p = ReportPeriod.of(ReportRange.thisMonth, reportNow);
      expect(p.start, pkt(10, 1, 0));
      expect(p.end, pkt(10, 26, 0));
      expect(p.days, 25);
      expect(p.label, 'This Month');
      expect(p.compareLabel, 'vs last month');
      expect(p.previous.start, pkt(9, 1, 0));
      expect(p.previous.end, pkt(9, 26, 0));
    });

    test('previous of a long month never passes this month', () {
      final p = ReportPeriod.of(
        ReportRange.thisMonth,
        DateTime.utc(2026, 3, 31, 7),
      );
      expect(p.days, 31);
      expect(p.previous.start, DateTime.utc(2026, 1, 31, 19));
      expect(p.previous.end, p.start);
    });

    test('last 30 days and the window before it', () {
      final p = ReportPeriod.of(ReportRange.last30, reportNow);
      expect(p.start, pkt(9, 26, 0));
      expect(p.days, 30);
      expect(p.previous.end, p.start);
      expect(p.previous.days, 30);
      expect(p.compareLabel, 'vs previous 30 days');
    });

    test('custom: max 92 days, never in the future, label', () {
      final p = ReportPeriod.of(
        ReportRange.custom,
        reportNow,
        from: shiftDate(1, 1),
        to: shiftDate(11, 20),
      );
      expect(p.end, pkt(10, 26, 0));
      expect(p.days, ReportLogic.maxDays);
      final q = ReportPeriod.of(
        ReportRange.custom,
        reportNow,
        from: shiftDate(10, 3),
        to: shiftDate(10, 9),
      );
      expect(q.days, 7);
      expect(
        q.label,
        '${ReportLogic.day(pkt(10, 3))} – ${ReportLogic.day(pkt(10, 9))}',
      );
      expect(q.compareLabel, 'vs previous period');
    });

    test('buckets: daily up to 31, then grouped and covering the range', () {
      final month = ReportPeriod.of(ReportRange.thisMonth, reportNow);
      final b = month.buckets();
      expect(b, hasLength(25));
      expect(b.first.label, ReportLogic.day(pkt(10, 1)));
      expect(b.last.end, month.end);
      final long = ReportPeriod.of(
        ReportRange.custom,
        reportNow,
        from: shiftDate(1, 1),
        to: shiftDate(10, 25),
      ).buckets();
      expect(long.length, lessThanOrEqualTo(ReportLogic.maxBuckets));
      expect(long.first.end.difference(long.first.start).inDays, 3);
      expect(long.last.end, pkt(10, 26, 0));
    });

    test('equality by range + dates', () {
      expect(
        ReportPeriod.of(ReportRange.last30, reportNow),
        ReportPeriod.of(ReportRange.last30, reportNow),
      );
      expect(
        ReportPeriod.of(ReportRange.last30, reportNow) ==
            ReportPeriod.of(ReportRange.thisMonth, reportNow),
        isFalse,
      );
    });
  });

  group('ReportLogic', () {
    test('trend, ratio, percent and rating labels', () {
      expect(ReportLogic.trend(1180, 1000), closeTo(18, 0.001));
      expect(ReportLogic.trend(500, 0), isNull);
      expect(ReportLogic.trendLabel(18), '↑ 18%');
      expect(ReportLogic.trendLabel(-4.5), '↓ 4.5%');
      expect(ReportLogic.ratio(3, 4), 0.75);
      expect(ReportLogic.ratio(5, 4), 1);
      expect(ReportLogic.ratio(1, 0), isNull);
      expect(ReportLogic.percent(0.875), '88%');
      expect(ReportLogic.percent(0.05), '5.0%');
      expect(ReportLogic.percent(null), '—');
      expect(ReportLogic.rating(4.56), '4.6');
      expect(ReportLogic.rating(null), '—');
    });

    test('attendance counts only ended events with bookings', () {
      final ended = reportEvent(
        'a',
        start: pkt(10, 20),
        bookings: 10,
        scanned: 8,
      );
      final upcoming = reportEvent(
        'b',
        start: pkt(10, 30),
        status: EventStatus.approved,
        bookings: 10,
      );
      final empty = reportEvent('c', start: pkt(10, 10));
      expect(ReportLogic.attendance([ended, upcoming, empty], reportNow), 0.8);
      expect(ReportLogic.attendance([upcoming], reportNow), isNull);
    });

    test('average rating over events', () {
      final a = reportEvent(
        'a',
        start: pkt(10, 1),
        ratingSum: 9,
        ratingCount: 2,
      );
      final b = reportEvent(
        'b',
        start: pkt(10, 2),
        ratingSum: 3,
        ratingCount: 1,
      );
      final (avg, count) = ReportLogic.ratings([a, b]);
      expect(avg, 4);
      expect(count, 3);
      expect(ReportLogic.ratings(<EventModel>[]).$1, isNull);
      expect(ReportLogic.eventRating(a), 4.5);
      expect(
        ReportLogic.eventRating(reportEvent('c', start: pkt(10, 3))),
        isNull,
      );
    });

    test('hours, busy window and peak', () {
      final h = ReportLogic.hours({'09': 2, '10': 7, '13': 1});
      expect(h, hasLength(24));
      expect(h[10], 7);
      expect(ReportLogic.window(h), (8, 14));
      expect(ReportLogic.peak(h), 10);
      expect(ReportLogic.window(List.filled(24, 0)), isNull);
      expect(ReportLogic.peak(List.filled(24, 0)), isNull);
      expect(ReportLogic.window(ReportLogic.hours({'00': 1, '23': 1})), (
        0,
        23,
      ));
    });

    test('hour labels', () {
      expect(ReportLogic.hour(0), '12 AM');
      expect(ReportLogic.hour(9), '9 AM');
      expect(ReportLogic.hour(12), '12 PM');
      expect(ReportLogic.hour(14), '2 PM');
      expect(ReportLogic.hour(24), '12 AM');
    });

    test('gates: busiest first, name breaks ties, zeros dropped', () {
      expect(
        ReportLogic.gates({'Gate 2': 4, 'Gate 1': 4, 'Gate 3': 9, 'VIP': 0}),
        [('Gate 3', 9), ('Gate 1', 4), ('Gate 2', 4)],
      );
    });

    test('pdf file name', () {
      expect(
        ReportLogic.fileName('AI Innovation Summit 2026!'),
        'report-ai-innovation-summit-2026.pdf',
      );
      expect(ReportLogic.fileName('***'), 'report-event.pdf');
    });
  });
}
