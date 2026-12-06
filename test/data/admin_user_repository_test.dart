import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/features/users/logic/user_admin_logic.dart';

import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final month = DateTime.utc(2026, 9, 30, 19);
  final sa = testUser(
    'sa',
    UserRole.superAdmin,
    name: 'Boss',
    created: DateTime.utc(2026, 7, 1),
  );

  late FakeFirebaseFirestore db;
  late FakeStaffAccounts accounts;
  late DateTime now;
  late AdminUserRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    accounts = FakeStaffAccounts();
    now = DateTime.utc(2026, 10, 19, 8);
    repo = AdminUserRepository(
      firestore: db,
      accounts: accounts,
      clock: () => now,
    );
  });

  Future<List<Map<String, dynamic>>> docs(String path) async => [
    for (final d in (await db.collection(path).get()).docs) d.data(),
  ];

  group('reading', () {
    setUp(() async {
      await seedUsers(db, [
        sa,
        for (var i = 0; i < 25; i++)
          testUser(
            's$i',
            UserRole.student,
            name: i.isEven ? 'Ahmer $i' : 'Bilal $i',
            created: DateTime.utc(2026, 10, 1).add(Duration(hours: i)),
            roll: i == 3 ? 'S23BINFT1M01017' : null,
          ),
        testUser(
          'old',
          UserRole.organizer,
          active: false,
          created: DateTime.utc(2026, 8, 1),
        ),
      ]);
    });

    test('pages of 20, newest first, cursor continues', () async {
      final p1 = await repo.fetchUsers(const UserFilter(), monthStart: month);
      expect(p1.items.length, 20);
      expect(p1.items.first.uid, 's24');
      expect(p1.hasMore, isTrue);
      final p2 = await repo.fetchUsers(
        const UserFilter(),
        monthStart: month,
        startAfter: p1.lastDoc,
      );
      expect(p2.items.length, 7);
      expect(p2.hasMore, isFalse);
      expect(p2.items.last.uid, 'sa');
    });

    test('filters + counts', () async {
      expect(await repo.countUsers(const UserFilter(), monthStart: month), 27);
      const thisMonth = UserFilter(thisMonth: true);
      expect(await repo.countUsers(thisMonth, monthStart: month), 25);
      const off = UserFilter(status: UserStatusFilter.deactivated);
      final p = await repo.fetchUsers(off, monthStart: month);
      expect(p.items.single.uid, 'old');
      const orgs = UserFilter(role: UserRole.organizer);
      expect(await repo.countUsers(orgs, monthStart: month), 1);
    });

    test('search by name prefix, email and roll', () async {
      final byName = await repo.fetchUsers(
        UserFilter(search: UserSearch.parse('ahmer')),
        monthStart: month,
      );
      expect(byName.items.length, 13);
      final byEmail = await repo.fetchUsers(
        UserFilter(search: UserSearch.parse('S5@mail.com')),
        monthStart: month,
      );
      expect(byEmail.items.single.uid, 's5');
      final byRoll = await repo.fetchUsers(
        UserFilter(search: UserSearch.parse('s23binft1m01017')),
        monthStart: month,
      );
      expect(byRoll.items.single.uid, 's3');
    });

    test('export applies the client-side month filter', () async {
      final all = await repo.fetchForExport(
        UserFilter(search: UserSearch.parse('b'), thisMonth: true),
        monthStart: month,
      );
      expect(all.length, 12);
    });

    test('role counts are cached for 5 minutes', () async {
      final c1 = await repo.roleCounts();
      expect(c1[UserRole.student], 25);
      expect(c1[UserRole.superAdmin], 1);
      await seedUsers(db, [testUser('n1', UserRole.student)]);
      expect((await repo.roleCounts())[UserRole.student], 25);
      now = now.add(const Duration(minutes: 6));
      expect((await repo.roleCounts())[UserRole.student], 26);
      await seedUsers(db, [testUser('n2', UserRole.student)]);
      expect((await repo.roleCounts(force: true))[UserRole.student], 27);
    });

    test('joined since + fetchUser', () async {
      expect(await repo.countJoinedSince(month), 25);
      expect((await repo.fetchUser('s1'))?.name, 'Bilal 1');
      expect(await repo.fetchUser('nobody'), isNull);
    });
  });

  group('writing', () {
    final a = testUser('a', UserRole.student);
    final b = testUser('b', UserRole.volunteer);

    setUp(() => seedUsers(db, [sa, a, b]));

    test('changeRole: doc + audit + notification for each user', () async {
      await repo.changeRole(
        actor: sa,
        targets: [a, b],
        role: UserRole.organizer,
        reason: ' Runs the IT society ',
      );
      final users = {
        for (final d in (await db.collection(FirestorePaths.users).get()).docs)
          d.id: d.data(),
      };
      expect(users['a']!['role'], 'organizer');
      expect(users['b']!['role'], 'organizer');
      final logs = await docs(FirestorePaths.auditLogs);
      expect(logs.length, 2);
      expect(logs.first['action'], 'roleChanged');
      expect(logs.first['reason'], 'Runs the IT society');
      expect(logs.first['actorId'], 'sa');
      final notes = await docs(FirestorePaths.notifications);
      expect(notes.map((n) => n['type']).toSet(), {'roleChanged'});
      expect(notes.map((n) => n['userId']).toSet(), {'a', 'b'});
    });

    test('deactivate saves the reason; reactivate clears it', () async {
      await repo.setActive(
        actor: sa,
        targets: [a],
        active: false,
        reason: 'Fake bookings',
      );
      var d = (await db.doc(FirestorePaths.user('a')).get()).data()!;
      expect(d['isActive'], isFalse);
      expect(d['statusReason'], 'Fake bookings');
      expect(await docs(FirestorePaths.notifications), isEmpty);

      await repo.setActive(actor: sa, targets: [a], active: true);
      d = (await db.doc(FirestorePaths.user('a')).get()).data()!;
      expect(d['isActive'], isTrue);
      expect(d['statusReason'], isNull);
      final notes = await docs(FirestorePaths.notifications);
      expect(notes.single['type'], 'accountReactivated');
      final logs = await docs(FirestorePaths.auditLogs);
      expect(logs.map((l) => l['action']).toSet(), {
        'userDeactivated',
        'userReactivated',
      });
    });

    test('createAccount: login + staff profile + audit + welcome', () async {
      final u = await repo.createAccount(
        actor: sa,
        data: const NewStaffAccount(
          name: ' Sana Ahmed ',
          email: 'Sana@IUB.edu.pk',
          role: UserRole.admin,
          password: 'Temp#Pass123',
          phone: '+923001234567',
          department: 'information technology',
        ),
      );
      expect(u.uid, 'new-1');
      expect(accounts.created, ['sana@iub.edu.pk']);
      expect(accounts.finished, 1);
      final d = (await db.doc(FirestorePaths.user('new-1')).get()).data()!;
      expect(d['name'], 'Sana Ahmed');
      expect(d['email'], 'sana@iub.edu.pk');
      expect(d['role'], 'admin');
      expect(d['createdBy'], 'sa');
      expect(d['mustChangePassword'], isTrue);
      expect(d['departmentCode'], 'IT');
      expect(d['departmentName'], 'Department of Information Technology');
      expect(d['rollNumber'], isNull);
      expect(d['createdAt'], isA<Timestamp>());
      final log = (await docs(FirestorePaths.auditLogs)).single;
      expect(log['action'], 'accountCreated');
      expect(log['newValue'], 'admin');
      final note = (await docs(FirestorePaths.notifications)).single;
      expect(note['type'], 'welcomeStaff');
      expect(note['route'], '/a/dashboard');
    });

    test('createAccount: auth error becomes an AppException', () async {
      final r = AdminUserRepository(
        firestore: db,
        accounts: FakeStaffAccounts(failWith: 'email-already-in-use'),
      );
      await expectLater(
        r.createAccount(
          actor: sa,
          data: const NewStaffAccount(
            name: 'Sana Ahmed',
            email: 'sana@iub.edu.pk',
            role: UserRole.organizer,
            password: 'Temp#Pass123',
          ),
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'email-already-in-use',
          ),
        ),
      );
    });

    test('audit history: about the user + by them (staff)', () async {
      await repo.changeRole(actor: sa, targets: [a], role: UserRole.admin);
      final admin = testUser('a', UserRole.admin, name: a.name);
      await repo.setActive(
        actor: admin,
        targets: [b],
        active: false,
        reason: 'Left the team',
      );
      final logs = await repo.auditFor(admin);
      expect(logs.length, 2);
      expect(
        (await repo.auditFor(b)).single.action,
        AuditAction.userDeactivated,
      );
      expect((await repo.recentAudit(limit: 1)).length, 1);
    });
  });
}
