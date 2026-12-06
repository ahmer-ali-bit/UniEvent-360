import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/analytics_repository.dart';
import 'package:unievent_360/features/analytics/logic/analytics_logic.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';

import '../helpers/analytics_fakes.dart';
import '../helpers/test_clock.dart';

void main() {
  late FakeFirebaseFirestore db;
  late AnalyticsRepository repo;

  setUp(() async {
    db = await seedAnalytics();
    repo = analyticsRepo(db);
  });

  group('overview', () {
    test('KPIs, trends, growth and departments (this month)', () async {
      final d = await repo.overview(
        ReportPeriod.of(ReportRange.thisMonth, analyticsNow),
      );
      expect(d.users, 7);
      expect(d.usersPrev, 4);
      expect(d.usersTrend, 75);
      expect(
        d.growth.map((g) => g.$2).toList(),
        [0, 2, 2, 3, 4, 7],
        reason: 'six two-month buckets, oldest first',
      );
      expect(d.events.count, 4, reason: 'no future / draft / cancelled');
      expect(d.events.bookings, 20);
      expect(d.events.scanned, 12);
      expect(d.events.attendance, 0.6);
      expect(d.events.rating, closeTo(4.33, 0.01));
      expect(d.eventsPrev.count, 1);
      expect(d.eventsTrend, 300);
      expect(d.revenue.total, 3200, reason: 'sandbox not counted');
      expect(d.revenue.sandbox, 500);
      expect(d.revenue.refunds, 100);
      expect(d.revenuePrev.total, 600);
      expect(d.departments, [
        ('IT', 2),
        ('CS', 1),
        (AnalyticsLogic.facultyRow, 1),
      ]);
      expect(
        d.versus,
        'vs ${ReportLogic.day(shiftPkt(9, 1))} – '
        '${ReportLogic.day(shiftPkt(9, 25))}',
      );
      expect(d.reads, greaterThan(0));
    });

    test('is cached for 10 minutes unless forced', () async {
      var at = analyticsNow;
      repo = analyticsRepo(db, clock: () => at);
      final p = ReportPeriod.of(ReportRange.thisMonth, at);
      final first = await repo.overview(p);
      await db.doc('stats/daily_${shiftDayKey(10, 21)}').set({
        'date': shiftDayKey(10, 21),
        'revenueLive': 800,
      });
      expect(identical(await repo.overview(p), first), isTrue);
      expect((await repo.overview(p, force: true)).revenue.total, 4000);
      at = at.add(const Duration(minutes: 11));
      expect(identical(await repo.overview(p), first), isFalse);
    });
  });

  group('pending items', () {
    test(
      'refunds today (PKT): own organizers only, refunded + confirmed',
      () async {
        expect(await repo.refundsToday('ad'), 1);
        expect(await repo.refundsToday('other'), 1);
        expect(await repo.refundsToday('nobody'), 0);
      },
    );

    test('reported questions: 3+ reports, most first, with titles', () async {
      expect(await repo.reportedCount(), 2);
      final list = await repo.reportedQuestions();
      expect(list.map((q) => q.question.id), ['q3', 'q1']);
      expect(list.first.eventId, 'e2');
      expect(list.first.eventTitle, 'Event e2');
      expect(list.first.question.isHidden, isTrue);
      expect(list.last.question.reportCount, 4);
    });

    test('no reported questions → empty, no event read', () async {
      await db.doc(FirestorePaths.question('e1', 'q1')).delete();
      await db.doc(FirestorePaths.question('e2', 'q3')).delete();
      expect(await repo.reportedQuestions(), isEmpty);
    });
  });

  group('report', () {
    test('last 6 months by month: every metric per bucket', () async {
      final w = AnalyticsWindow.of(AnalyticsSpan.last6, analyticsNow);
      final r = await repo.report(w, Granularity.monthly);
      final b = DateTime.utc(2026, 5, 25).add(monthShift);
      expect(r.buckets.map((b) => b.label), [
        for (var k = 0; k < 6; k++)
          DateFormat('MMM').format(DateTime.utc(b.year, b.month + k)),
      ]);
      expect(r.events.map((e) => e.count), [0, 0, 0, 0, 1, 4]);
      expect(r.newUsers, [0, 2, 0, 1, 1, 3]);
      expect(r.usersBase, 0);
      expect(r.totalUsers, [0, 2, 2, 3, 4, 7]);
      expect(r.money.map((m) => m.total), [0, 0, 0, 0, 600, 3200]);
      expect(r.money.last.bookings, 5);
      expect(r.eventsTotal.count, 5);
      expect(r.moneyTotal.total, 3800);
      expect(r.newUsersTotal, 7);
      expect(r.isEmpty, isFalse);

      expect(r.values(ReportMetric.attendance), [0, 0, 0, 0, 100, 60]);
      expect(r.peak(ReportMetric.revenue), 5);
      expect(r.peak(ReportMetric.attendance), 4);
      expect(r.peak(ReportMetric.users), 5);

      final workshop = r.categories.firstWhere((c) => c.$1 == 'Workshop');
      expect(workshop, (
        'Workshop',
        3,
        1,
      ), reason: 'e8 is in the window before');

      final oct = r.buckets.last.label; // this month, shifted
      final sep = r.buckets[r.buckets.length - 2].label;
      expect(r.insights(ReportMetric.revenue).map((i) => '$i'), [
        'Peak month: $oct with Rs. 3.2K',
        'Workshop category grew by 200%',
      ]);
      expect(
        '${r.insights(ReportMetric.attendance).first}',
        'Best attendance: $sep at 100%',
      );
      expect(
        '${r.insights(ReportMetric.users).first}',
        'Most sign-ups: $oct with +3 users',
      );
      expect(
        '${r.insights(ReportMetric.events).first}',
        'Peak month: $oct with 4 events',
      );

      final csv = r.csv().split('\n');
      expect(csv.first, startsWith('Month,From,To,Events,Bookings'));
      final months = [
        for (var k = 0; k < 6; k++)
          DateFormat('MMM').format(DateTime.utc(b.year, b.month + k)),
      ];
      final last = months.last;
      expect(csv[6], startsWith('$last,'));
      expect(csv[6], contains('4,5,3200,500,-100,3,7,60.0,4.3'));
      expect(csv[1], startsWith('${months.first},'));
    });

    test('daily buckets of this month', () async {
      final w = AnalyticsWindow.of(AnalyticsSpan.thisMonth, analyticsNow);
      final r = await repo.report(w, Granularity.daily);
      expect(r.buckets, hasLength(25));
      expect(r.money[4].total, 1200);
      expect(r.money[4].sandbox, 500);
      expect(r.events[9].count, 1);
      expect(r.usersBase, 4);
    });

    test('an empty range', () async {
      final w = AnalyticsWindow.of(
        AnalyticsSpan.custom,
        analyticsNow,
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 1, 31),
      );
      final r = await repo.report(w, Granularity.weekly);
      expect(r.isEmpty, isTrue);
      expect(r.insights(ReportMetric.revenue), isEmpty);
    });
  });
}
