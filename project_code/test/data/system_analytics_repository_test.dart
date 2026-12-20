import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/analytics_models.dart';
import 'package:unievent_360/data/models/system_analytics_models.dart';
import 'package:unievent_360/data/repositories/system_analytics_repository.dart';
import 'package:unievent_360/data/services/system_analytics_pdf_service.dart';
import 'package:unievent_360/features/analytics/logic/system_analytics_logic.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';

import '../helpers/system_analytics_fakes.dart';
import '../helpers/test_clock.dart';

/// M31 — System Analytics repository (counts, rollups, leaders, quota).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFirebaseFirestore db;
  late SystemAnalyticsRepository repo;

  setUp(() async {
    db = await seedSystem();
    repo = systemRepo(db);
  });

  group('months', () {
    test('12 months: rollups, summed months and the running month', () async {
      final m = await repo.months();
      expect(m, hasLength(12));
      expect(m.first.key, shiftedMonthAgo(11));
      final oct = m.last;
      expect(oct.key, shiftedMonthAgo(0));
      expect(oct.total, 3200);
      expect(oct.sandbox, 500);
      expect(oct.refunds, 100);
      expect(oct.bookings, 7);
      expect(oct.newUsers, 4);
      expect(oct.scans, 7);
      expect(m[10].total, 600, reason: 'September summed from daily docs');
      expect(m[9].total, 400, reason: 'August from its saved rollup');
    });

    test('finished months are saved once, the running month never', () async {
      await repo.months();
      final sep = await db.doc('stats/monthly_${shiftMonthKey(9, 15)}').get();
      expect(sep.data()!['revenueLive'], 600);
      expect(sep.data()!['month'], shiftMonthKey(9, 15));
      expect((await db.doc('stats/monthly_${shiftMonthKey(10, 25)}').get()).exists, isFalse);
      final aug = await db.doc('stats/monthly_${shiftMonthKey(8, 15)}').get();
      expect(aug.data()!.containsKey('updatedAt'), isFalse, reason: 'kept');

      // A late daily write to a rolled-up month is not re-summed.
      await db.doc('stats/daily_${shiftDayKey(9, 11)}').set({
        'date': shiftDayKey(9, 11),
        'revenueLive': 50,
      });
      final again = await repo.months(force: true);
      expect(again[10].total, 600);
    });

    test('cached for 10 minutes unless forced', () async {
      var at = systemNow;
      repo = systemRepo(db, clock: () => at);
      final first = await repo.months();
      expect(identical(await repo.months(), first), isTrue);
      expect(identical(await repo.months(force: true), first), isFalse);
      at = at.add(const Duration(minutes: 11));
      final later = await repo.months();
      expect(identical(later, first), isFalse);
    });
  });

  group('counts', () {
    test('users per department', () async {
      final d = await repo.departments();
      expect(d['IT'], 3);
      expect(d['CS'], 1);
      expect(d['SE'], 0);
      expect(d, hasLength(13));
    });

    test('events per status without drafts', () async {
      final s = await repo.statuses();
      expect(s.containsKey(EventStatus.draft), isFalse);
      expect(s[EventStatus.completed], 2);
      expect(s[EventStatus.approved], 1);
      expect(s[EventStatus.pending], 1);
      expect(s[EventStatus.cancelled], 0);
    });
  });

  group('top performers', () {
    test('events by real money, then sandbox', () async {
      final t = await repo.top(viewer: 'sa');
      expect(t.events.map((e) => e.event.id), ['e1', 'e3']);
      expect(t.events.first.revenue, 3500);
      expect(t.events.last.revenue, 0);
    });

    test('organizers: confirmed live + cash, sandbox apart', () async {
      final t = await repo.top(viewer: 'sa');
      expect(t.organizers.map((o) => o.uid), ['org1']);
      expect(t.organizers.first.revenue, 2500, reason: 'refund excluded');
      expect(t.organizers.first.user?.name, 'Bilal Organizer');
    });

    test('money of other admins\' organizers stays private', () async {
      final t = await repo.top(viewer: 'org2');
      expect(t.events.map((e) => e.event.id), ['e2']);
      expect(t.events.single.sandbox, 800);
      expect(t.organizers.single.name, 'Hina Organizer', reason: 'no profile');
    });

    test('attendees: most attended students / volunteers', () async {
      final t = await repo.top(viewer: 'sa');
      expect(t.attendees.map((u) => u.uid), ['u1', 'u2']);
    });
  });

  group('quota', () {
    test('document counts + 14 days with today last', () async {
      final q = await repo.quota();
      expect(q.users, 6);
      expect(q.counts[TrackedCollection.events], 5);
      expect(q.counts[TrackedCollection.bookings], 4);
      expect(q.counts[TrackedCollection.scans], 2);
      expect(q.counts[TrackedCollection.auditLogs], 1);
      expect(q.counts[TrackedCollection.venues], 0);
      expect(q.days, hasLength(14));
      expect(q.today.date, shiftDayKey(10, 25));
      expect(q.writesToday, 4 + 16 + 15);
      expect(
        q.writesTrend[q.days.indexWhere((d) => d.date == shiftDayKey(10, 20))],
        4 + 16,
      );
      expect(q.level, QuotaLevel.ok);
      expect(q.at, systemNow);
    });
  });

  test('PDF summary builds', () async {
    final at = systemNow;
    final bytes = await const SystemAnalyticsPdfService().build(
      period: 'This month',
      overview: AnalyticsOverview(
        period: ReportPeriod.of(ReportRange.thisMonth, at),
        growth: const [('Oct', 6)],
        usersPrev: 4,
        events: EventAgg.zero,
        eventsPrev: EventAgg.zero,
        revenue: const RevenueAgg(live: 3000, cash: 200, sandbox: 500),
        revenuePrev: RevenueAgg.zero,
        departments: const [],
        at: at,
        reads: 10,
      ),
      activeUsers: 2,
      months: await repo.months(),
      departments: const [('Information Technology', 3), ('Others', 3)],
      categories: const [('Workshop', 2)],
      top: await repo.top(viewer: 'sa'),
      quota: await repo.quota(),
      at: at,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('without Firebase every call fails cleanly', () async {
    expect(SystemAnalyticsRepository().months(), throwsA(anything));
  });

  test('empty database', () async {
    repo = systemRepo(FakeFirebaseFirestore());
    final m = await repo.months();
    expect(m.every((x) => x.total == 0 && x.bookings == 0), isTrue);
    expect((await repo.top(viewer: 'sa')).events, isEmpty);
    expect((await repo.top(viewer: 'sa')).attendees, isEmpty);
    expect(TopPerformers.empty.organizers, isEmpty);
    final q = await repo.quota();
    expect(q.documents, 0);
    expect(q.writesToday, 0);
  });
}
