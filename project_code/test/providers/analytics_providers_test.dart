import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/features/analytics/logic/analytics_logic.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';
import 'package:unievent_360/providers/admin_report_provider.dart';
import 'package:unievent_360/providers/analytics_provider.dart';

import '../helpers/analytics_fakes.dart';
import '../helpers/approval_fakes.dart';
import '../helpers/notification_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FakeAuth auth;

  setUp(() async {
    db = await seedAnalytics();
    auth = FakeAuth()..signIn(approvalAdmin);
  });

  group('AnalyticsProvider', () {
    AnalyticsProvider make({bool repo = true}) => AnalyticsProvider(
      auth: auth,
      repo: repo ? analyticsRepo(db) : null,
      approvals: ApprovalRepository(firestore: db),
    );

    test('loads KPIs, live events and pending items', () async {
      final a = make();
      expect(a.loading, isTrue);
      await a.load();
      expect(a.error, isNull);
      expect(a.loading, isFalse);
      expect(a.period.range, ReportRange.thisMonth);
      expect(a.data?.users, 7);
      expect(a.data?.events.count, 4);
      expect(a.live.single.event.id, 'live');
      expect(a.live.single.stats.valid, 30);
      expect(a.approvalsPending, 2, reason: '1 submission + 1 change');
      expect(a.refundsToday, 1);
      expect(a.reported, 2);
      expect((await a.reportedQuestions()).first.question.id, 'q3');
      a.dispose();
    });

    test('changing the range reloads; the same range does not', () async {
      final a = make();
      await a.load();
      var calls = 0;
      a.addListener(() => calls++);
      await a.setRange(ReportRange.thisMonth);
      expect(calls, 0);
      await a.setRange(ReportRange.last30);
      expect(a.period.range, ReportRange.last30);
      expect(a.data?.period.range, ReportRange.last30);
      expect(a.data?.events.count, 4);
      expect(calls, greaterThan(0));
      a.dispose();
    });

    test('no repository (preview) → permission error', () async {
      final a = make(repo: false);
      await a.load();
      expect(a.error?.code, 'permission-denied');
      expect(a.data, isNull);
      await expectLater(a.reportedQuestions(), throwsA(anything));
      a.dispose();
    });
  });

  group('AdminReportProvider', () {
    AdminReportProvider make({bool repo = true}) => AdminReportProvider(
      repo: repo ? analyticsRepo(db) : null,
      metric: ReportMetric.revenue,
    );

    test('last 6 months by month; tabs switch without loading', () async {
      final r = make();
      await r.load();
      expect(r.window.span, AnalyticsSpan.last6);
      expect(r.granularity, Granularity.monthly);
      expect(r.report?.moneyTotal.total, 3800);
      final before = r.report;
      r.setMetric(ReportMetric.users);
      expect(r.metric, ReportMetric.users);
      expect(identical(r.report, before), isTrue);
      r.dispose();
    });

    test('granularity: allowed ones reload, others are ignored', () async {
      final r = make();
      await r.load();
      await r.setGranularity(Granularity.daily);
      expect(r.granularity, Granularity.monthly);
      await r.setGranularity(Granularity.weekly);
      expect(r.granularity, Granularity.weekly);
      expect(r.report?.granularity, Granularity.weekly);
      final w = AnalyticsWindow.of(AnalyticsSpan.last6, r.now);
      expect(r.report?.buckets.length, w.buckets(Granularity.weekly).length);
      r.dispose();
    });

    test('a new range picks its preferred granularity', () async {
      final r = make();
      await r.load();
      await r.setSpan(AnalyticsSpan.thisMonth);
      expect(r.granularity, Granularity.daily);
      expect(r.report?.buckets.length, 25);
      await r.setSpan(
        AnalyticsSpan.custom,
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 6, 30),
      );
      expect(r.window.dates, '1 Jan – 30 Jun 2026');
      expect(r.granularity, Granularity.monthly);
      expect(r.report?.buckets.length, 6);
      r.dispose();
    });

    test('no repository → permission error', () async {
      final r = make(repo: false);
      await r.load();
      expect(r.error?.code, 'permission-denied');
      expect(r.report, isNull);
      r.dispose();
    });
  });
}
