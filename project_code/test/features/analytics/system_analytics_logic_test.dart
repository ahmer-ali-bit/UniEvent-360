import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/stats_models.dart';
import 'package:unievent_360/data/models/system_analytics_models.dart';
import 'package:unievent_360/features/analytics/logic/system_analytics_logic.dart';

import '../../helpers/event_fakes.dart';
import '../../helpers/report_fakes.dart';
import '../../helpers/test_clock.dart';

/// M31 — pure maths of System Analytics.
void main() {
  // 25 Oct 2026, 12:00 PM PKT.
  final now = reportNow;

  group('SystemTab', () {
    test('fromName falls back to Overview', () {
      expect(SystemTab.fromName('firebase'), SystemTab.firebase);
      expect(SystemTab.fromName('users'), SystemTab.users);
      expect(SystemTab.fromName('nope'), SystemTab.overview);
      expect(SystemTab.fromName(null), SystemTab.overview);
    });
  });

  group('dates', () {
    test('last 12 months, oldest first, this month last', () {
      final keys = SystemLogic.lastMonths(now);
      expect(keys, hasLength(12));
      expect(keys.first, shiftedMonthAgo(11));
      expect(keys.last, shiftedMonthAgo(0));
      // 20:00 UTC on 31 Jan is 1 AM PKT on 1 Feb → the month is February.
      final feb = DateUtilsX.toPkt(shiftPkt(1, 31, 20));
      final key = '${feb.year}${feb.month.toString().padLeft(2, '0')}';
      expect(SystemLogic.lastMonths(shiftPkt(1, 31, 20)).last, key);
    });

    test('month + day labels', () {
      expect(SystemLogic.monthLabel('202610'), "Oct '26");
      expect(SystemLogic.monthLabel('202512'), "Dec '25");
      expect(SystemLogic.dayLabel('20261005'), '5 Oct');
    });

    test('last 14 days, today last', () {
      final days = SystemLogic.lastDays(now);
      expect(days, hasLength(14));
      expect(days.first, shiftDayKey(10, 12), reason: '13 days before 25th');
      expect(days.last, shiftDayKey(10, 25));
    });
  });

  group('series', () {
    const m = [
      MonthStats(key: '202608', live: 100),
      MonthStats(key: '202609', live: 100, cash: 100),
      MonthStats(key: '202610', sandbox: 900),
      MonthStats(key: '202611', live: 300),
    ];

    test('growth of real money (0 when unknown) or any picker', () {
      expect(SystemLogic.growth(m), [100, -100, 0]);
      expect(SystemLogic.growth(m, (x) => x.sandbox), [0, 0, -100]);
    });

    test('tail keeps the last points', () {
      expect(SystemLogic.tail([1, 2, 3, 4, 5, 6, 7, 8]), [3, 4, 5, 6, 7, 8]);
      expect(SystemLogic.tail([1, 2], 6), [1, 2]);
    });
  });

  group('departments', () {
    final counts = {
      'IT': 40,
      'CS': 30,
      'SE': 20,
      'MATH': 10,
      'AI': 10,
      'EE': 5,
      'PHY': 0,
    };

    test('top 5 by count (name breaks ties) + Others', () {
      final rows = SystemLogic.departments(counts, 130);
      expect(rows, hasLength(6));
      expect(rows.first, ('Information Technology', 40));
      expect(rows[1], ('Computer Science', 30));
      expect(rows[3], ('Artificial Intelligence', 10));
      expect(rows[4], ('Mathematics', 10));
      expect(rows.last, ('Others', 20), reason: 'EE + staff without one');
      expect(rows.map((r) => r.$2).fold(0, (a, b) => a + b), 130);
    });

    test('no Others row when everyone is shown', () {
      expect(SystemLogic.departments({'IT': 2}, 2), [
        ('Information Technology', 2),
      ]);
      expect(SystemLogic.departments({}, 0), isEmpty);
    });

    test('full list drops empty departments', () {
      final all = SystemLogic.allDepartments(counts);
      expect(all, hasLength(6));
      expect(all.last, ('Electrical Engineering', 5));
      expect(all.any((r) => r.$2 == 0), isFalse);
    });

    test('unknown code keeps the code', () {
      expect(SystemLogic.departmentName('XYZ'), 'XYZ');
    });
  });

  group('rows', () {
    test('nonZero sorts busiest first', () {
      expect(SystemLogic.nonZero([('A', 1), ('B', 0), ('C', 5), ('D', 1)]), [
        ('C', 5),
        ('A', 1),
        ('D', 1),
      ]);
    });

    test('share', () {
      expect(SystemLogic.share(1, 4), '25%');
      expect(SystemLogic.share(0, 0), '—');
    });
  });

  group('ranking', () {
    final a = testEvent('a', title: 'Alpha');
    final b = testEvent('b', title: 'Beta');
    final c = testEvent('c', title: 'Gamma');
    final d = testEvent('d', title: 'Delta');

    test('events: real money, then sandbox, then title (top 3)', () {
      final list = SystemLogic.rankEvents([
        TopEvent(event: a, revenue: 0, sandbox: 500),
        TopEvent(event: b, revenue: 900, sandbox: 0),
        TopEvent(event: c, revenue: 0, sandbox: 0),
        TopEvent(event: d, revenue: 0, sandbox: 500),
      ]);
      expect(list.map((e) => e.event.id), ['b', 'a', 'd']);
    });

    test('organizers without money are dropped', () {
      final list = SystemLogic.rankOrganizers(const [
        TopOrganizer(uid: '1', name: 'Zara', revenue: 0, sandbox: 300),
        TopOrganizer(uid: '2', name: 'Ali', revenue: 0, sandbox: 0),
        TopOrganizer(uid: '3', name: 'Bilal', revenue: 100, sandbox: 0),
        TopOrganizer(uid: '4', name: 'Adeel', revenue: 0, sandbox: 300),
      ]);
      expect(list.map((o) => o.uid), ['3', '4', '1']);
    });
  });

  group('export', () {
    test('csv: header + one row per month, refunds negative', () {
      final csv = SystemLogic.csv(const [
        MonthStats(
          key: '202610',
          live: 1000,
          cash: 200,
          sandbox: 500,
          refunds: 100,
          bookings: 3,
          newUsers: 2,
          scans: 4,
        ),
      ]);
      final lines = csv.trim().split('\n');
      expect(lines.first, startsWith('Month,Revenue (Rs.),Live (Rs.)'));
      expect(lines[1], "Oct '26,1200,1000,200,500,-100,3,2,4");
    });

    test('file name', () {
      expect(
        SystemLogic.fileName(now, 'pdf'),
        'unievent-system-analytics-${shiftDayKey(10, 25)}.pdf',
      );
    });
  });

  group('QuotaLogic', () {
    test('writes per counted action', () {
      expect(
        QuotaLogic.writes(
          const DailyStats(
            date: '20261025',
            newUsers: 1,
            bookings: 2,
            scans: 3,
          ),
        ),
        4 + 16 + 15,
      );
    });

    test('levels: ok < 70% ≤ warning < 100% ≤ over', () {
      expect(QuotaLogic.level(0.69), QuotaLevel.ok);
      expect(QuotaLogic.level(0.7), QuotaLevel.warning);
      expect(QuotaLogic.level(1), QuotaLevel.over);
      expect(QuotaLogic.overall([0.1, 0.8, 0.2]), QuotaLevel.warning);
      expect(QuotaLogic.overall([]), QuotaLevel.ok);
    });

    test('sizes + labels', () {
      expect(QuotaLogic.collectionMb(TrackedCollection.events, 256), 1);
      expect(QuotaLogic.mb(0.25), '256 KB');
      expect(QuotaLogic.mb(12.44), '12.4 MB');
      expect(QuotaLogic.mb(150.4), '150 MB');
      expect(QuotaLogic.mb(2048), '2.0 GB');
      expect(QuotaLogic.used(0.46), '46%');
      expect(QuotaLogic.used(0.012), '1.2%');
    });
  });

  group('QuotaSnapshot', () {
    final q = QuotaSnapshot(
      counts: const {
        TrackedCollection.users: 1024,
        TrackedCollection.events: 256,
      },
      days: const [
        DailyStats(date: '20261024', bookings: 1),
        DailyStats(date: '20261025', newUsers: 2500, bookings: 500),
      ],
      at: now,
    );

    test('today, ratios and level', () {
      expect(q.users, 1024);
      expect(q.documents, 1280);
      expect(q.storageMb, 2.5);
      expect(q.writesToday, 14000);
      expect(q.writesRatio, 0.7);
      expect(q.writesTrend, [8, 14000]);
      expect(q.level, QuotaLevel.warning);
    });
  });

  group('MonthStats', () {
    test('sums days and round-trips the saved map', () {
      final m = MonthStats.of('202610', const [
        DailyStats(date: '20261001', revenueLive: 100, scans: 2),
        DailyStats(date: '20261002', revenueCash: 50, refunds: 10),
      ]);
      expect(m.total, 150);
      expect(m.scans, 2);
      expect(m.label, "Oct '26");
      expect(MonthStats.fromMap(m.toMap()), m);
    });
  });

  group('failureHint', () {
    test('names the real cause for the codes we actually hit', () {
      expect(SystemLogic.failureHint('permission-denied'), contains('RULE'));
      expect(
        SystemLogic.failureHint('failed-precondition'),
        contains('INDEX'),
      );
      expect(SystemLogic.failureHint('unavailable'), contains('internet'));
      expect(SystemLogic.failureHint('network'), contains('internet'));
      expect(
        SystemLogic.failureHint('resource-exhausted'),
        contains('quota'),
      );
    });

    test('anything else still points at the console', () {
      for (final code in ['internal', 'unknown', 'deadline-exceeded']) {
        expect(SystemLogic.failureHint(code), contains('console'));
      }
    });
  });
}
