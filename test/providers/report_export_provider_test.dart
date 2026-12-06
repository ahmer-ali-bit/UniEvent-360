import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/export_models.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/report_export_repository.dart';
import 'package:unievent_360/features/reports/logic/export_logic.dart';
import 'package:unievent_360/providers/report_export_provider.dart';

import '../helpers/export_fakes.dart';
import '../helpers/test_clock.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/report_fakes.dart';

class _FailingRepo extends ReportExportRepository {
  _FailingRepo(FakeFirebaseFirestore db)
    : super(
        firestore: db,
        audit: AuditRepository(firestore: db),
      );

  @override
  Future<ExportData> fetch(
    ExportQuery q, {
    void Function(double done)? onProgress,
  }) async => throw FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
  );
}

Future<void> _tick() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late FakeFirebaseFirestore db;
  late FakeAuth auth;
  late FakeExportService service;

  setUp(() async {
    db = await seedExport();
    auth = FakeAuth()..signIn(exportSuper);
    service = FakeExportService();
  });

  ReportExportProvider make({
    ReportExportRepository? repo,
    bool noRepo = false,
  }) => ReportExportProvider(
    auth: auth,
    repo: noRepo ? null : repo ?? exportRepo(db),
    service: service,
    clock: () => reportNow,
    debounce: Duration.zero,
  );

  test('defaults: financial, last month, PDF; load counts bookings', () async {
    final p = make()..load();
    expect(p.type, ExportType.financial);
    expect(p.window.start, DateUtilsX.fromPkt(2026, 9, 1));
    expect(p.counting, isTrue);
    await _tick();
    expect(p.counting, isFalse);
    expect(p.count, 1);
    expect(p.estimate.pages, greaterThan(0));
    expect(p.canGenerate, isTrue);
  });

  test('custom range is pre-filled, validated and recounted', () async {
    final p = make()..load();
    await _tick();
    p.setRange(ExportRange.custom);
    expect(p.from, DateUtilsX.fromPkt(2026, 9, 1));
    expect(DateUtilsX.dayKey(p.to!), '20260930');
    p.setCustom(from: pkt(10, 1), to: pkt(10, 25));
    await _tick();
    expect(p.count, 5);

    p.setCustom(from: pkt(10, 20), to: pkt(10, 2));
    expect(p.customError, isNotNull);
    expect(p.canGenerate, isFalse);
    await _tick();
    expect(p.count, isNull);
    await expectLater(p.generate(), throwsA(isA<AppException>()));
  });

  test('filters: kept per type, sent only when the type uses them', () async {
    final p = make();
    p.setDepartments({'IT', 'CS'});
    p.setOrganizers({for (var i = 0; i < 12; i++) 'o$i': 'Org $i'});
    expect(p.filters.organizers, hasLength(ExportLogic.maxOrganizers));
    p.removeDepartment('CS');
    expect(p.filters.departments, {'IT'});

    p.setType(ExportType.audit);
    expect(p.query.filters.departments, isEmpty);
    expect(p.query.filters.organizers, hasLength(10));
    p.setType(ExportType.users);
    expect(p.query.filters.departments, {'IT'});
    expect(p.query.filters.organizers, isEmpty);
    p.removeOrganizer('o0');
    expect(p.filters.organizers.containsKey('o0'), isFalse);
    await _tick();
  });

  test(
    'generate: stages in order, both files saved, audit entry, share',
    () async {
      final p = make()
        ..setType(ExportType.events)
        ..setCustom(from: pkt(10, 1), to: pkt(10, 25))
        ..setFormat(ExportFormat.both);
      final stages = <ExportStage>[];
      p.addListener(() {
        if (p.busy && (stages.isEmpty || stages.last != p.stage)) {
          stages.add(p.stage);
        }
      });
      final r = await p.generate();
      expect(stages, [
        ExportStage.fetching,
        ExportStage.building,
        ExportStage.pdf,
        ExportStage.csv,
        ExportStage.saving,
        ExportStage.done,
      ]);
      expect(p.busy, isFalse);
      expect(p.progress, 1);
      expect(p.last, same(r));
      expect(
        [for (final f in r.files) f.name],
        [
          'unievent-${ExportType.events.slug}-report-${shiftDayKey(10, 1)}-${shiftDayKey(10, 25)}.pdf',
          'unievent-${ExportType.events.slug}-report-${shiftDayKey(10, 1)}-${shiftDayKey(10, 25)}.csv',
        ],
      );
      expect(r.files.first.path, startsWith('/docs/reports/'));
      expect(r.rows, 2);
      expect(r.warning, isNull);

      final logs = await db
          .collection(FirestorePaths.auditLogs)
          .where('action', isEqualTo: AuditAction.reportExported.value)
          .get();
      expect(logs.docs.single.data()['actorId'], exportSuper.uid);

      await p.share(r);
      expect(service.shared.single, r.files);
      p.setType(ExportType.users);
      expect(p.last, isNull);
    },
  );

  test('errors: signed out, no Firebase, failed fetch', () async {
    auth.fakeSignOut();
    await expectLater(make().generate(), throwsA(isA<AppException>()));

    final none = make(noRepo: true)..load();
    expect(none.canGenerate, isFalse);
    expect(none.count, isNull);
    expect(await none.organizers('ali'), isEmpty);

    auth.signIn(exportSuper);
    final p = make(repo: _FailingRepo(db));
    await expectLater(p.generate(), throwsA(isA<AppException>()));
    expect(p.busy, isFalse);
    expect(p.last, isNull);
    await _tick();
  });
}
