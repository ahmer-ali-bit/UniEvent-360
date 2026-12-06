import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/services/device_meta_service.dart';
import 'package:unievent_360/features/audit/logic/audit_logic.dart';

import '../helpers/audit_fakes.dart';
import '../helpers/test_clock.dart';

void main() {
  late FakeFirebaseFirestore db;
  late AuditRepository repo;

  setUp(() async {
    db = await seedAudit(now: auditNow);
    repo = AuditRepository(firestore: db);
  });

  tearDown(() => DeviceMeta.label = null);

  List<String> ids(List<AuditLogModel> logs) => [for (final l in logs) l.id];

  group('writes', () {
    test('every log gets targetNameLower and meta.device', () async {
      DeviceMeta.label = 'Pixel 8 · Android 15 · v1.0.0';
      await repo.log(
        actor: const AuditActor(
          uid: 'sa',
          name: 'Super Admin',
          role: UserRole.superAdmin,
        ),
        action: AuditAction.userReactivated,
        targetType: 'user',
        targetId: 'sj',
        targetName: 'Sara Javed',
        meta: {'email': 'sj@mail.com'},
      );
      final s = await db
          .collection(FirestorePaths.auditLogs)
          .where('action', isEqualTo: 'userReactivated')
          .get();
      final d = s.docs.single.data();
      expect(d['targetNameLower'], 'sara javed');
      expect(d['meta'], {
        'email': 'sj@mail.com',
        'device': 'Pixel 8 · Android 15 · v1.0.0',
      });
      expect(d['actorRole'], 'superAdmin');
    });

    test('no device yet → meta stays as given', () async {
      final batch = db.batch();
      repo.addToBatch(
        batch,
        actor: const AuditActor(uid: 'ad', name: 'A', role: UserRole.admin),
        action: AuditAction.venueCreated,
        targetType: 'venue',
        targetId: 'v9',
        targetName: 'Hall',
      );
      await batch.commit();
      final s = await db
          .collection(FirestorePaths.auditLogs)
          .where('targetId', isEqualTo: 'v9')
          .get();
      expect(s.docs.single.data()['meta'], isEmpty);
    });
  });

  group('reads', () {
    test('this month, newest first (old log excluded)', () async {
      final page = await repo.logs(const AuditFilter(), now: auditNow);
      expect(ids(page.items), [
        'log-promo',
        'log-approve',
        'log-refund',
        'log-cancel',
        'log-deactivate',
        'log-settings',
      ]);
      expect(page.hasMore, isFalse);
      expect(await repo.countLogs(const AuditFilter(), now: auditNow), 6);
      final all = const AuditFilter(span: AuditSpan.allTime);
      expect(await repo.countLogs(all, now: auditNow), 7);
    });

    test('action + actor + date combine', () async {
      final byOrg = const AuditFilter().withActor(
        const AuditActor(uid: 'or', name: 'B', role: UserRole.organizer),
      );
      expect(ids((await repo.logs(byOrg, now: auditNow)).items), [
        'log-refund',
        'log-cancel',
      ]);
      final refunds = byOrg.withAction(AuditAction.refundProcessed);
      expect(ids((await repo.logs(refunds, now: auditNow)).items), [
        'log-refund',
      ]);
      expect(await repo.countLogs(refunds, now: auditNow), 1);

      final venues = const AuditFilter().withAction(AuditAction.venueCreated);
      expect((await repo.logs(venues, now: auditNow)).items, isEmpty);
      expect(
        ids(
          (await repo.logs(
            venues.withSpan(AuditSpan.allTime),
            now: auditNow,
          )).items,
        ),
        ['log-old'],
      );
    });

    test('custom range is inclusive of both PKT days', () async {
      final f = const AuditFilter().withSpan(
        AuditSpan.custom,
        from: shiftDate(9, 1),
        to: shiftDate(9, 10),
      );
      expect(ids((await repo.logs(f, now: auditNow)).items), ['log-old']);
    });

    test('search: name prefix (all dates) and exact target id', () async {
      final tech = const AuditFilter().withSearch(AuditSearch.parse('Ibra'));
      expect(ids((await repo.logs(tech, now: auditNow)).items), ['log-refund']);
      final id = const AuditFilter().withSearch(
        AuditSearch.parse('ev1TechFestEvent00'),
      );
      expect(ids((await repo.logs(id, now: auditNow)).items), ['log-approve']);
      expect(await repo.countLogs(id, now: auditNow), 1);
      // Logs saved before M30 have no targetNameLower.
      final old = const AuditFilter().withSearch(AuditSearch.parse('main'));
      expect((await repo.logs(old, now: auditNow)).items, isEmpty);
    });

    test('pages of 20 with a cursor', () async {
      await seedMany(db, 25, now: auditNow);
      final first = await repo.logs(const AuditFilter(), now: auditNow);
      expect(first.items, hasLength(20));
      expect(first.hasMore, isTrue);
      final second = await repo.logs(
        const AuditFilter(),
        now: auditNow,
        startAfter: first.lastDoc,
      );
      expect(second.items, hasLength(11));
      expect(second.hasMore, isFalse);
      expect({...ids(first.items), ...ids(second.items)}, hasLength(31));
    });

    test('export returns every log of the filter', () async {
      final logs = await repo.exportLogs(
        const AuditFilter(span: AuditSpan.allTime),
        now: auditNow,
      );
      expect(logs, hasLength(7));
    });

    test('staff picker: organizers and above, sorted by rank', () async {
      final staff = await repo.staff('');
      expect([for (final u in staff) u.uid], ['sa', 'ad', 'or']);
      final sara = await repo.staff('Sara');
      expect([for (final u in sara) u.uid], ['ad']);
      expect(await repo.staff('ahmer'), isEmpty);
    });

    test('user look-up', () async {
      expect((await repo.user('st'))?.name, 'Ahmer Ali');
      expect(await repo.user('nobody'), isNull);
    });
  });
}
