import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/report_models.dart';
import 'package:unievent_360/data/services/report_pdf_service.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';
import 'package:unievent_360/providers/event_report_provider.dart';
import 'package:unievent_360/providers/reports_provider.dart';

import '../helpers/inventory_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/report_fakes.dart';
import '../helpers/test_clock.dart';

class _Pdf extends ReportPdfService {
  final List<String> shared = [];
  bool fail = false;

  @override
  Future<Uint8List> overview(OverviewData d, {required String organizer}) =>
      Future.value(Uint8List.fromList([1]));

  @override
  Future<Uint8List> event(EventReport r) =>
      Future.value(Uint8List.fromList([2]));

  @override
  Future<void> share(Uint8List bytes, String fileName) async {
    if (fail) throw StateError('no share');
    shared.add(fileName);
  }
}

/// M24 — Reports tab + event report providers.
void main() {
  late FakeFirebaseFirestore db;
  late FakeAuth auth;
  late _Pdf pdf;

  setUp(() async {
    db = await seedReports();
    auth = FakeAuth()..signIn(staff);
    pdf = _Pdf();
  });

  ReportsProvider reports() =>
      ReportsProvider(auth: auth, repo: reportRepo(db), pdf: pdf);

  group('ReportsProvider', () {
    test('loads this month by default', () async {
      final p = reports();
      expect(p.loading, isTrue);
      await p.load();
      expect(p.loading, isFalse);
      expect(p.period.range, ReportRange.thisMonth);
      expect(p.data!.totalRevenue, 3800);
      expect(p.rows.map((e) => e.id), ['web', 'ai']);
      expect(p.canShowAll, isFalse);
    });

    test('range change reloads; same range keeps the data', () async {
      final p = reports();
      await p.load();
      final first = p.data;
      await p.setRange(ReportRange.thisMonth);
      expect(identical(p.data, first), isTrue);
      await p.setRange(ReportRange.last30);
      expect(p.data!.totalRevenue, 4300);
      await p.setRange(
        ReportRange.custom,
        from: shiftDate(10, 18),
        to: shiftDate(10, 19),
      );
      expect(
        p.period.label,
        '${ReportLogic.day(shiftDate(10, 18))} – '
        '${ReportLogic.day(shiftDate(10, 19))}',
      );
      expect(p.data!.totalRevenue, 2900);
    });

    test('View All loads revenue for the remaining rows', () async {
      for (var i = 1; i <= 5; i++) {
        final e = reportEvent('e$i', title: 'Extra $i', start: pkt(10, i));
        await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
        await db
            .doc(FirestorePaths.booking('x$i'))
            .set(reportBooking(eventId: e.id, created: pkt(10, i), total: 100));
      }
      final p = reports();
      await p.load();
      expect(p.rows, hasLength(5));
      expect(p.canShowAll, isTrue);
      expect(p.data!.revenue.containsKey('e1'), isFalse);
      await p.toggleAll();
      expect(p.rows, hasLength(7));
      expect(p.data!.revenue['e1'], 100);
      expect(p.data!.revenue['e2'], 100);
      await p.toggleAll();
      expect(p.rows, hasLength(5));
    });

    test('refresh bypasses the cache', () async {
      final p = reports();
      await p.load();
      await db
          .doc(FirestorePaths.booking('new'))
          .set(reportBooking(eventId: 'ai', created: pkt(10, 25, 9)));
      await p.load();
      expect(p.data!.totalRevenue, 3800);
      await p.refresh();
      expect(p.data!.totalRevenue, 4400);
    });

    test('signed out or no Firebase → permission error', () async {
      final p = ReportsProvider(auth: FakeAuth(), repo: reportRepo(db));
      await p.load();
      expect(p.error?.code, 'permission-denied');
      final q = ReportsProvider(auth: auth, repo: null);
      await q.load();
      expect(q.error, isNotNull);
      expect(q.data, isNull);
    });

    test('export shares the PDF; failures become AppException', () async {
      final p = reports();
      await p.load();
      await p.export();
      expect(pdf.shared.single, startsWith('reports-'));
      expect(p.exporting, isFalse);
      pdf.fail = true;
      await expectLater(p.export(), throwsA(isA<AppException>()));
      expect(p.exporting, isFalse);
    });
  });

  group('EventReportProvider', () {
    EventReportProvider report(String id) => EventReportProvider(
      auth: auth,
      repo: reportRepo(db),
      eventId: id,
      pdf: pdf,
    );

    test('loads my event', () async {
      final p = report('ai');
      await p.load();
      expect(p.report!.revenue, 3200);
      expect(p.blocked, isFalse);
    });

    test('another organizer\'s or a missing event is blocked', () async {
      final other = report('other');
      await other.load();
      expect(other.blocked, isTrue);
      expect(other.error?.code, 'permission-denied');
      final missing = report('nope');
      await missing.load();
      expect(missing.blocked, isTrue);
      expect(missing.report, isNull);
    });

    test('export uses the event file name', () async {
      final p = report('ai');
      await p.load();
      await p.export();
      expect(pdf.shared.single, 'report-ai-innovation-summit.pdf');
    });

    test('refresh reloads fresh numbers', () async {
      final p = report('ai');
      await p.load();
      await db.doc(FirestorePaths.waitlistEntry('ai', 'w9')).set({
        'status': 'converted',
      });
      await p.refresh();
      expect(p.report!.waitConverted, 2);
    });
  });
}
