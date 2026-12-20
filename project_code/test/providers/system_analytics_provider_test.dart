import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/analytics_models.dart';
import 'package:unievent_360/data/models/system_analytics_models.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/analytics_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';
import 'package:unievent_360/data/repositories/system_analytics_repository.dart';
import 'package:unievent_360/data/services/report_pdf_service.dart';
import 'package:unievent_360/data/services/system_analytics_pdf_service.dart';
import 'package:unievent_360/features/analytics/logic/system_analytics_logic.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';
import 'package:unievent_360/providers/system_analytics_provider.dart';

import '../helpers/system_analytics_fakes.dart';
import '../helpers/test_clock.dart';

class _Pdf extends SystemAnalyticsPdfService {
  String? period;

  @override
  Future<Uint8List> build({
    required String period,
    required AnalyticsOverview overview,
    required int activeUsers,
    required List<MonthStats> months,
    required List<(String, int)> departments,
    required List<(String, int)> categories,
    required TopPerformers top,
    required QuotaSnapshot quota,
    required DateTime at,
  }) async {
    this.period = period;
    return Uint8List.fromList([1]);
  }
}

class _Share extends ReportPdfService {
  final List<String> shared = [];
  String? csv;
  bool fail = false;

  @override
  Future<void> share(Uint8List bytes, String fileName) async {
    if (fail) throw StateError('no share');
    shared.add(fileName);
  }

  @override
  Future<void> shareCsv(String csv, String fileName, {Rect? origin}) async {
    this.csv = csv;
    shared.add(fileName);
  }
}


/// A repository whose quota block throws (a denied read in production).
class _BrokenQuota extends SystemAnalyticsRepository {
  _BrokenQuota({super.firestore, super.clock});
  bool broken = true;

  @override
  Future<QuotaSnapshot> quota({bool force = false}) async {
    if (broken) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    return super.quota(force: force);
  }
}

class _BrokenAll extends _BrokenQuota {
  _BrokenAll({super.firestore, super.clock});

  @override
  Future<List<MonthStats>> months({bool force = false}) => Future.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );

  @override
  Future<Map<String, int>> departments({bool force = false}) => Future.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );

  @override
  Future<TopPerformers> top({required String viewer, bool force = false}) =>
      Future.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
}

class _BrokenOverview extends AnalyticsRepository {
  _BrokenOverview({super.firestore, super.clock});

  @override
  Future<AnalyticsOverview> overview(ReportPeriod period, {
    bool force = false,
  }) => Future.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );
}

class _BrokenUsers extends AdminUserRepository {
  _BrokenUsers({super.firestore, super.clock});

  @override
  Future<int> countSignedInSince(DateTime since) => Future.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );
}

/// M31 — System Analytics provider.
void main() {
  late FakeFirebaseFirestore db;
  late _Pdf pdf;
  late _Share share;

  setUp(() async {
    db = await seedSystem();
    pdf = _Pdf();
    share = _Share();
  });

  SystemAnalyticsProvider make({
    SystemTab tab = SystemTab.overview,
    bool firebase = true,
  }) => SystemAnalyticsProvider(
    repo: firebase ? systemRepo(db) : null,
    analytics: firebase
        ? AnalyticsRepository(firestore: db, clock: () => systemNow)
        : null,
    users: firebase
        ? AdminUserRepository(firestore: db, clock: () => systemNow)
        : null,
    stats: StatsRepository(firestore: db),
    viewer: 'sa',
    tab: tab,
    pdf: pdf,
    share: share,
  );

  test('loads the Overview for this month', () async {
    final p = make();
    expect(p.loading, isTrue);
    expect(p.period.range, ReportRange.thisMonth);
    await p.load();
    expect(p.loading, isFalse);
    expect(p.error, isNull);
    expect(p.ready, isTrue);
    expect(p.overview!.revenue.total, 3200);
    expect(p.months, hasLength(12));
    expect(p.activeDay, 2, reason: 'signed in within 24 h');
    expect(p.totalUsers, 6);
    expect(p.departments['IT'], 3);
    expect(p.departmentRows, [
      ('Information Technology', 3),
      ('Computer Science', 1),
      ('Others', 2),
    ]);
    expect(p.categories, [('Workshop', 2), ('Seminar', 1)]);
    expect(p.top.events.first.event.id, 'e1');
    expect(p.quota!.writesToday, 35);
    expect(p.roles, isNull, reason: 'Users tab not opened yet');
  });

  test('each tab loads its extras once', () async {
    final p = make();
    await p.load();

    await p.setTab(SystemTab.users);
    expect(p.tab, SystemTab.users);
    expect(p.roles![UserRole.student], 3);
    expect(p.activeWeek, 3);

    await p.setTab(SystemTab.events);
    expect(p.statuses![EventStatus.completed], 2);
    expect(p.levels![EventLevel.department], 2);
    expect(p.levels![EventLevel.university], 1);

    await p.setTab(SystemTab.revenue);
    expect(p.global!.revenueLive, 3000);

    await p.setTab(SystemTab.firebase);
    expect(p.extrasLoading, isFalse);
    expect(p.extrasError, isNull);
  });

  test('opens on the ?tab= tab and loads its extras', () async {
    final p = make(tab: SystemTab.users);
    await p.load();
    expect(p.tab, SystemTab.users);
    expect(p.roles, isNotNull);
  });

  test('a new range reloads and resets the level counts', () async {
    final p = make(tab: SystemTab.events);
    await p.load();
    expect(p.levels, isNotNull);
    await p.setRange(
      ReportRange.custom,
      from: shiftDate(9, 1),
      to: shiftDate(9, 30),
    );
    expect(p.period.range, ReportRange.custom);
    expect(p.overview!.revenue.total, 600);
    expect(p.categories, isEmpty, reason: 'nothing held in September');
    expect(p.levels!.values.every((n) => n == 0), isTrue);
  });

  test('without Firebase → permission error', () async {
    final p = make(firebase: false);
    await p.load();
    expect(p.ready, isFalse);
    expect(p.error, isA<AppException>());
  });

  test('PDF + CSV exports', () async {
    final p = make();
    await p.load();
    await p.exportPdf();
    expect(pdf.period, 'This Month');
    await p.exportCsv();
    expect(share.shared, [
      'unievent-system-analytics-${shiftDayKey(10, 25)}.pdf',
      'unievent-system-analytics-${shiftDayKey(10, 25)}.csv',
    ]);
    expect(share.csv!.trim().split('\n'), hasLength(13));
    expect(p.exporting, isFalse);
  });

  test('a failed share surfaces as AppException', () async {
    final p = make();
    await p.load();
    share.fail = true;
    await expectLater(p.exportPdf(), throwsA(isA<AppException>()));
    expect(p.exporting, isFalse);
  });

  test('no export before data', () async {
    final p = make();
    await p.exportPdf();
    expect(share.shared, isEmpty);
  });


  test('a failing block does not blank the page (QA-B1)', () async {
    // The quota block breaks (a denied read / missing index in production).
    final p = SystemAnalyticsProvider(
      repo: _BrokenQuota(firestore: db, clock: () => systemNow),
      analytics: AnalyticsRepository(firestore: db, clock: () => systemNow),
      users: AdminUserRepository(firestore: db, clock: () => systemNow),
      stats: StatsRepository(firestore: db),
      viewer: 'sa',
      pdf: pdf,
      share: share,
    );
    addTearDown(p.dispose);
    await p.load();
    expect(p.loading, isFalse);
    expect(p.error, isNull, reason: 'the page must still render');
    expect(p.ready, isTrue);
    expect(p.hasSectionErrors, isTrue);
    expect(p.sectionErrors.keys, ['Firebase usage']);
    expect(p.sectionErrors['Firebase usage']!.code, 'permission-denied');
    // Everything else still loaded.
    expect(p.overviewOrEmpty.revenue.total, 3200);
    expect(p.months, hasLength(12));
    expect(p.quotaOrEmpty.days, isNotEmpty);
  });

  test('a failing KPI block still renders the rest', () async {
    final p = SystemAnalyticsProvider(
      repo: systemRepo(db),
      analytics: _BrokenOverview(firestore: db, clock: () => systemNow),
      users: AdminUserRepository(firestore: db, clock: () => systemNow),
      stats: StatsRepository(firestore: db),
      viewer: 'sa',
      pdf: pdf,
      share: share,
    );
    addTearDown(p.dispose);
    await p.load();
    expect(p.error, isNull);
    expect(p.sectionErrors.keys, ['KPIs']);
    expect(p.months, hasLength(12), reason: 'other blocks still load');
    expect(p.quota!.writesToday, 35);
  });

  test('every block failing → one page-level error', () async {
    final p = SystemAnalyticsProvider(
      repo: _BrokenAll(firestore: db, clock: () => systemNow),
      analytics: _BrokenOverview(firestore: db, clock: () => systemNow),
      users: _BrokenUsers(firestore: db, clock: () => systemNow),
      stats: StatsRepository(firestore: db),
      viewer: 'sa',
      pdf: pdf,
      share: share,
    );
    addTearDown(p.dispose);
    await p.load();
    expect(p.ready, isFalse);
    expect(p.error, isNotNull);
    expect(p.sectionErrors, isNotEmpty);
  });

  test('a retry clears the section errors', () async {
    final repo = _BrokenQuota(firestore: db, clock: () => systemNow);
    final p = SystemAnalyticsProvider(
      repo: repo,
      analytics: AnalyticsRepository(firestore: db, clock: () => systemNow),
      users: AdminUserRepository(firestore: db, clock: () => systemNow),
      stats: StatsRepository(firestore: db),
      viewer: 'sa',
      pdf: pdf,
      share: share,
    );
    addTearDown(p.dispose);
    await p.load();
    expect(p.hasSectionErrors, isTrue);
    repo.broken = false;
    await p.refresh();
    expect(p.hasSectionErrors, isFalse);
    expect(p.quota!.writesToday, 35);
  });

  test('dispose during load is safe', () async {
    final p = make();
    final f = p.load();
    p.dispose();
    await f;
  });
}
