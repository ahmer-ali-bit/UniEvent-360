import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/features/audit/logic/audit_logic.dart';
import 'package:unievent_360/providers/audit_log_provider.dart';

import '../helpers/audit_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;

  AuditLogProvider make() => AuditLogProvider(
    repo: AuditRepository(firestore: db),
    clock: () => auditNow,
  );

  /// Lets the background count() finish.
  Future<void> idle() => Future<void>.delayed(Duration.zero);

  setUp(() async => db = await seedAudit(now: auditNow));

  test('load: first page + this month count', () async {
    final a = make();
    expect(a.loading, isTrue);
    await a.load();
    await idle();
    expect(a.loading, isFalse);
    expect(a.items, hasLength(6));
    expect(a.items.first.id, 'log-promo');
    expect(a.total, 6);
    expect(a.hasMore, isFalse);
    a.dispose();
  });

  test('filters reload and combine; clear resets', () async {
    final a = make();
    await a.load();
    await a.setActor(
      const AuditActor(uid: 'or', name: 'Bilal', role: UserRole.organizer),
    );
    await idle();
    expect(a.items.map((l) => l.id), ['log-refund', 'log-cancel']);
    expect(a.total, 2);
    await a.setAction(AuditAction.bookingCancelled);
    expect(a.items.map((l) => l.id), ['log-cancel']);
    expect(a.scopeLabel(), contains('Booking cancelled'));
    expect(a.scopeLabel(), contains('by Bilal'));

    await a.clear();
    expect(a.filter, const AuditFilter());
    expect(a.items, hasLength(6));

    await a.setSpan(AuditSpan.allTime);
    expect(a.items, hasLength(7));
    a.dispose();
  });

  test('search by name and by id', () async {
    final a = make();
    await a.load();
    await a.setSearch('sara');
    expect(a.items.map((l) => l.id), ['log-deactivate']);
    expect(a.scopeLabel(), startsWith('Target name starts with "sara"'));
    await a.setSearch('ev1TechFestEvent00');
    expect(a.items.map((l) => l.id), ['log-approve']);
    await a.setSearch('');
    expect(a.items, hasLength(6));
    a.dispose();
  });

  test('infinite scroll appends the next 20', () async {
    await seedMany(db, 30, now: auditNow);
    final a = make();
    await a.load();
    expect(a.items, hasLength(20));
    expect(a.hasMore, isTrue);
    await a.loadMore();
    expect(a.items, hasLength(36));
    expect(a.hasMore, isFalse);
    await a.loadMore();
    expect(a.items, hasLength(36));
    a.dispose();
  });

  test('users are read once and cached', () async {
    final a = make();
    expect(a.userOf('st'), isNull);
    await a.loadUser('st');
    expect(a.userOf('st')?.email, 'st@mail.com');
    await a.loadUser('nobody');
    expect(a.userOf('nobody'), isNull);
    final staff = await a.staff('');
    expect(staff.map((u) => u.uid), ['sa', 'ad', 'or']);
    a.dispose();
  });

  test('no repository → permission error', () async {
    final a = AuditLogProvider(repo: null);
    await a.load();
    expect(a.error?.code, 'permission-denied');
    expect(a.items, isEmpty);
    expect(await a.staff('x'), isEmpty);
    a.dispose();
  });
}
