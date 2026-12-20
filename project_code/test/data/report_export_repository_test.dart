import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/models/export_models.dart';
import 'package:unievent_360/features/reports/logic/export_logic.dart';

import '../helpers/export_fakes.dart';
import '../helpers/test_clock.dart';
import '../helpers/report_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async => db = await seedExport());

  test('estimate counts the main source of each type', () async {
    final repo = exportRepo(db);
    expect(await repo.estimate(exportQuery(ExportType.financial)), 5);
    expect(await repo.estimate(exportQuery(ExportType.departments)), 5);
    expect(await repo.estimate(exportQuery(ExportType.users)), 3);
    expect(await repo.estimate(exportQuery(ExportType.audit)), 2);
  });

  test('another admin gets none of these bookings (#11)', () async {
    final repo = exportRepo(db);
    final q = exportQuery(ExportType.financial, viewer: 'ad');
    expect(await repo.estimate(q), 0);
    expect((await repo.fetch(q)).bookings, isEmpty);
    final own = exportQuery(ExportType.financial, viewer: 'org2');
    expect([for (final b in (await repo.fetch(own)).bookings) b.id], ['b4']);
  });

  test('financial: held bookings of the window, daily stats and the '
      'events they reference', () async {
    final progress = <double>[];
    final d = await exportRepo(
      db,
    ).fetch(exportQuery(ExportType.financial), onProgress: progress.add);
    expect({for (final b in d.bookings) b.id}, {'b1', 'b2', 'b3', 'b4', 'b7'});
    expect(
      [for (final s in d.daily) s.date]..sort(),
      [shiftDayKey(10, 18), shiftDayKey(10, 20)]..sort(),
    );
    expect(d.inRange, isEmpty);
    expect(d.events.keys.toSet(), {'ai', 'art', 'sep'});
    expect(d.truncated, isEmpty);
    expect(progress.last, 1);
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
  });

  test(
    'organizer filter narrows bookings; no daily stats with filters',
    () async {
      final d = await exportRepo(db).fetch(
        exportQuery(
          ExportType.financial,
          filters: const ExportFilters(organizers: {'org2': 'Hina'}),
        ),
      );
      expect([for (final b in d.bookings) b.id], ['b4']);
      expect(d.daily, isEmpty);
    },
  );

  test('volunteers: duties only for in-range events that match', () async {
    final all = await exportRepo(db).fetch(exportQuery(ExportType.volunteers));
    expect({for (final a in all.assignments) a.eventId}, {'ai', 'art'});

    final cs = await exportRepo(db).fetch(
      exportQuery(
        ExportType.volunteers,
        filters: const ExportFilters(departments: {'CS'}),
      ),
    );
    expect([for (final a in cs.assignments) a.eventId], ['art']);
  });

  test('departments: all-time users per department', () async {
    final d = await exportRepo(db).fetch(
      exportQuery(
        ExportType.departments,
        filters: const ExportFilters(departments: {'IT', 'CS'}),
      ),
    );
    expect(d.departmentUsers, {'IT': 4, 'CS': 0});
    expect(d.users, hasLength(3));
  });

  test('events: in-range events without drafts', () async {
    final d = await exportRepo(db).fetch(exportQuery(ExportType.events));
    expect([for (final e in d.inRange) e.id], ['ai', 'art']);
    expect(d.bookings, isEmpty);
  });

  test('audit: logs of the window, newest first', () async {
    final d = await exportRepo(db).fetch(exportQuery(ExportType.audit));
    expect(
      [for (final l in d.logs) l.action],
      [AuditAction.eventApproved, AuditAction.roleChanged],
    );
  });

  test('more than 2,000 docs: first 2,000 used and marked truncated', () async {
    final fresh = FakeFirebaseFirestore();
    for (var start = 0; start <= ExportLogic.cap; start += 400) {
      final batch = fresh.batch();
      for (var i = start; i < start + 400 && i <= ExportLogic.cap; i++) {
        batch.set(
          fresh.collection(FirestorePaths.auditLogs).doc('l$i'),
          exportLogMap('sa', AuditAction.settingsChanged, pkt(10, 5)),
        );
      }
      await batch.commit();
    }
    final d = await exportRepo(fresh).fetch(exportQuery(ExportType.audit));
    expect(d.logs, hasLength(ExportLogic.cap));
    expect(d.truncated, {ExportSource.logs});
  });

  test('organizer picker: staff only, by name prefix', () async {
    for (final u in [
      testUser('o1', UserRole.organizer, name: 'Ali Organizer'),
      testUser('a1', UserRole.admin, name: 'Alina Admin'),
      testUser('st', UserRole.student, name: 'Ali Student'),
      testUser('o2', UserRole.organizer, name: 'Bilal Khan'),
    ]) {
      await db.doc(FirestorePaths.user(u.uid)).set(u.toMap());
    }
    final repo = exportRepo(db);
    expect(
      [for (final u in await repo.organizers('  ALI ')) u.uid],
      ['o1', 'a1'],
    );
    expect(await repo.organizers(''), hasLength(5));
  });

  test('logExport writes the audit entry', () async {
    final q = exportQuery(ExportType.events, format: ExportFormat.both);
    await exportRepo(db).logExport(
      actor: AuditActor(
        uid: exportSuper.uid,
        name: exportSuper.name,
        role: exportSuper.role,
      ),
      query: q,
      result: const ExportResult(
        files: [
          ExportFile(name: 'a.pdf', mime: 'application/pdf', bytes: [1]),
          ExportFile(name: 'a.csv', mime: 'text/csv', bytes: [2]),
        ],
        rows: 14,
      ),
    );
    final logs = await db
        .collection(FirestorePaths.auditLogs)
        .where('action', isEqualTo: AuditAction.reportExported.value)
        .get();
    final m = logs.docs.single.data();
    expect(m['targetType'], 'report');
    expect(m['targetId'], ExportType.events.slug);
    expect(
      m['targetName'],
      '${q.type.label} · ${ExportWindow(shiftPkt(10, 1), shiftPkt(10, 26)).label}',
    );
    expect(m['newValue'], {
      'format': 'PDF + CSV',
      'rows': 14,
      'files': ['a.pdf', 'a.csv'],
    });
    expect(m['meta'], {
      'scope': ExportLogic.scope(q.type, q.filters),
      'truncated': false,
    });
  });
}
