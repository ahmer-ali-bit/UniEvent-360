import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/features/users/logic/scope_logic.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/event_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final sa = testUser('sa', UserRole.superAdmin, name: 'Boss');
  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');
  final noScope = withScope(testUser('ad3', UserRole.admin));
  final student = testUser('st', UserRole.student);

  late FakeFirebaseFirestore db;
  late FakeStaffAccounts accounts;
  late AdminUserRepository users;

  setUp(() async {
    db = FakeFirebaseFirestore();
    accounts = FakeStaffAccounts();
    users = AdminUserRepository(firestore: db, accounts: accounts);
    await seedUsers(db, [sa, admin, noScope, student]);
  });

  Future<Map<String, dynamic>> user(String uid) async =>
      (await db.doc(FirestorePaths.user(uid)).get()).data()!;

  group('AdminUserRepository', () {
    test('Make Organizer stamps manager + scope; demote clears', () async {
      await users.changeRole(
        actor: admin,
        targets: [student],
        role: UserRole.organizer,
      );
      final o = await user('st');
      expect(o['managerId'], 'ad');
      expect(o['managerName'], 'Sara Admin');
      expect(o['scopeLevel'], 'department');
      expect(o['scopeCode'], 'IT');

      await users.changeRole(
        actor: admin,
        targets: [student],
        role: UserRole.student,
      );
      final s = await user('st');
      expect(s['managerId'], isNull);
      expect(s['scopeLevel'], isNull);
    });

    test('setScope: scope + audit + notification', () async {
      await users.setScope(
        actor: sa,
        admin: noScope,
        scope: const StaffScope(EventLevel.faculty, 'FOC'),
      );
      final a = await user('ad3');
      expect(a['scopeLevel'], 'faculty');
      expect(a['scopeCode'], 'FOC');
      final log = (await db.collection(FirestorePaths.auditLogs).get()).docs;
      expect(log.single.data()['reason'], 'Scope: Faculty of Computing');
      final note = (await db.collection(FirestorePaths.notifications).get())
          .docs
          .single
          .data();
      expect(note['userId'], 'ad3');
      expect(note['body'], contains('Faculty of Computing'));
    });

    test('admin without scope cannot create organizers', () async {
      await expectLater(
        users.createAccount(
          actor: noScope,
          data: const NewStaffAccount(
            name: 'Ali Raza',
            email: 'ali@iub.edu.pk',
            role: UserRole.organizer,
            password: 'Temp#Pass123',
          ),
        ),
        throwsA(isA<AppException>()),
      );
      expect(accounts.created, isEmpty, reason: 'no login made');
    });

    test('created organizer is managed; Super Admin can create one', () async {
      final o = await users.createAccount(
        actor: admin,
        data: const NewStaffAccount(
          name: 'Ali Raza',
          email: 'S23BINFT1M01017@iub.edu.pk',
          role: UserRole.organizer,
          password: 'Temp#Pass123',
          department: 'Physics',
        ),
      );
      expect(o.managerId, 'ad');
      final stored = await user(o.uid);
      expect(stored['scopeCode'], 'IT');
      expect(stored['rollNumber'], 'S23BINFT1M01017');
      expect(stored['departmentCode'], 'IT', reason: 'roll wins over typed');
      final lock = await db
          .doc(FirestorePaths.rollNumber('S23BINFT1M01017'))
          .get();
      expect(lock.data()!['uid'], o.uid);

      final s = await users.createAccount(
        actor: sa,
        data: const NewStaffAccount(
          name: 'Second Boss',
          email: 'boss2@gmail.com',
          role: UserRole.superAdmin,
          password: 'Temp#Pass123',
        ),
      );
      expect(s.role, UserRole.superAdmin);
      expect(s.scopeLevel, isNull);

      final a = await users.createAccount(
        actor: sa,
        data: const NewStaffAccount(
          name: 'Faculty Admin',
          email: 'fa@iub.edu.pk',
          role: UserRole.admin,
          password: 'Temp#Pass123',
          scope: StaffScope(EventLevel.faculty, 'FOC'),
        ),
      );
      expect(a.scopeLevel, EventLevel.faculty);
      final fa = await user(a.uid);
      expect((fa['scopeCode'], fa['managerId']), ('FOC', null));
    });

    test('admin: Gmail or out-of-scope roll is refused before login', () async {
      for (final email in ['ali@gmail.com', 's23bcsf1m01001@iub.edu.pk']) {
        await expectLater(
          users.createAccount(
            actor: admin,
            data: NewStaffAccount(
              name: 'Ali Raza',
              email: email,
              role: UserRole.volunteer,
              password: 'Temp#Pass123',
            ),
          ),
          throwsA(isA<AppException>()),
        );
      }
      expect(accounts.created, isEmpty);
    });

    test('a roll that already has an account is refused', () async {
      await db.doc(FirestorePaths.rollNumber('S23BINFT1M01017')).set({
        'uid': 'st',
      });
      await expectLater(
        users.createAccount(
          actor: admin,
          data: const NewStaffAccount(
            name: 'Ali Raza',
            email: 's23binft1m01017@iub.edu.pk',
            role: UserRole.organizer,
            password: 'Temp#Pass123',
          ),
        ),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'roll-taken'),
        ),
      );
      expect(accounts.created, isEmpty);
    });

    test('admins list + own audit only', () async {
      await users.changeRole(
        actor: admin,
        targets: [student],
        role: UserRole.volunteer,
      );
      await users.setScope(
        actor: sa,
        admin: noScope,
        scope: const StaffScope(EventLevel.department, 'CS'),
      );
      expect((await users.fetchAdmins()).map((u) => u.uid).toSet(), {
        'ad',
        'ad3',
      });
      final mine = await users.recentAudit(actorId: 'ad');
      expect(mine.single.actorId, 'ad');
      expect(await users.recentAudit(), hasLength(2));
    });
  });

  group('ApprovalRepository scope', () {
    late ApprovalRepository repo;

    setUp(() async {
      repo = ApprovalRepository(firestore: db);
      await seedEvents(db, [
        pendingEvent('a1'),
        pendingEvent('b1').copyWith(approverId: 'ad2'),
        pendingEvent('u1', venueId: 'v2').copyWith(approverId: ''),
      ]);
    });

    test('queue + count per approver, all for null', () async {
      final mine = await repo.fetchQueue(approver: 'ad');
      expect(mine.items.map((e) => e.id), ['a1']);
      expect(await repo.pendingCount(approver: 'ad'), 1);
      expect(await repo.pendingCount(), 3);
      expect(await repo.activeCount(eventNow, approver: 'ad'), 0);
    });

    test('history per actor', () async {
      await seedUsers(db, [approvalOrganizer]);
      await repo.approve(
        actor: admin,
        event: pendingEvent('a1'),
        now: eventNow,
      );
      await repo.approve(
        actor: sa,
        event: pendingEvent('u1', venueId: 'v2').copyWith(approverId: ''),
        now: eventNow,
      );
      final mine = await repo.fetchHistory(actorId: 'ad');
      expect(mine.items.single.targetId, 'a1');
      expect((await repo.fetchHistory()).items, hasLength(2));
    });
  });
}
