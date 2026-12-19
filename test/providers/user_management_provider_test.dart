import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';
import 'package:unievent_360/features/users/logic/user_admin_logic.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/super_overview_provider.dart';
import 'package:unievent_360/providers/user_management_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final now = DateTime.utc(2026, 10, 19, 8);
  final sa = testUser(
    'sa',
    UserRole.superAdmin,
    name: 'Boss',
    created: DateTime.utc(2026, 10, 5),
  );
  final admin = testUser(
    'ad',
    UserRole.admin,
    name: 'Admin One',
    created: DateTime.utc(2026, 10, 5),
  );

  late FakeFirebaseFirestore db;
  late FakeAuth auth;
  late AdminUserRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    auth = FakeAuth()..signIn(sa);
    repo = AdminUserRepository(firestore: db, accounts: FakeStaffAccounts());
    await seedUsers(db, [
      sa,
      admin,
      for (var i = 0; i < 22; i++)
        testUser(
          's$i',
          UserRole.student,
          created: DateTime.utc(2026, 10, 2).add(Duration(hours: i)),
        ),
    ]);
  });

  UserManagementProvider make() =>
      UserManagementProvider(auth: auth, repository: repo, clock: () => now);

  test('not available without a repository or in the demo preview', () {
    final p = UserManagementProvider(
      auth: AuthProvider(minSplash: Duration.zero),
      repository: repo,
    );
    expect(p.isAvailable, isFalse);
    expect(
      UserManagementProvider(auth: auth, repository: null).isAvailable,
      isFalse,
    );
  });

  test('load + loadMore + filter', () async {
    final p = make();
    await p.load();
    expect(p.items.length, 20);
    expect(p.total, 24);
    expect(p.newThisMonth, 24);
    expect(p.hasMore, isTrue);
    await p.loadMore();
    expect(p.items.length, 24);
    expect(p.hasMore, isFalse);

    p.setRole(UserRole.admin);
    await Future<void>.delayed(Duration.zero);
    await p.load();
    expect(p.items.single.uid, 'ad');
    expect(p.total, 1);
    expect(p.filter.isDefault, isFalse);

    p.clearFilters();
    await p.load();
    expect(p.filter.isDefault, isTrue);
  });

  test('selection only takes users the actor may manage', () async {
    auth.signIn(admin);
    final p = make();
    await p.load();
    final other = p.items.firstWhere((u) => u.uid == 'sa');
    expect(p.canSelect(other), isFalse);
    p.toggle(other);
    expect(p.selected, isEmpty);
    p.toggleAllVisible();
    expect(p.selected.length, 18); // 20 visible − Super Admin − self
    expect(p.allVisibleSelected, isTrue);
    p.toggleAllVisible();
    expect(p.selected, isEmpty);
  });

  test('bulk promote updates rows and reports skipped users', () async {
    final p = make();
    await p.load();
    final targets = [
      p.items.firstWhere((u) => u.uid == 's21'),
      p.items.firstWhere((u) => u.uid == 's20'),
      p.items.firstWhere((u) => u.uid == 'ad'),
    ];
    for (final t in targets) {
      p.toggle(t);
    }
    expect(p.selectedUsers.length, 3);
    final msg = await p.apply(p.selectedUsers, UserAction.promoteAdmin);
    expect(msg, '2 promoted, 1 skipped');
    expect(p.items.firstWhere((u) => u.uid == 's21').role, UserRole.admin);
    expect(p.selected, {'ad'});
    final d = (await db.doc(FirestorePaths.user('s20')).get()).data()!;
    expect(d['role'], 'admin');
  });

  test('role change removes a row that no longer matches the filter', () async {
    await seedUsers(db, [testUser('vol', UserRole.volunteer)]);
    final p = make();
    p.setRole(UserRole.volunteer);
    await p.load();
    expect(p.items.map((u) => u.uid), ['vol']);
    expect(p.total, 1);

    await p.apply(
      p.items,
      UserAction.changeRole,
      role: UserRole.student,
    );

    expect(p.items, isEmpty);
    expect(p.total, 0);
    p.dispose();
  });

  test('deactivate keeps the reason on the row', () async {
    final p = make();
    await p.load();
    final t = p.items.firstWhere((u) => u.uid == 's15');
    await p.apply([t], UserAction.deactivate, reason: 'Spam');
    final row = p.items.firstWhere((u) => u.uid == 's15');
    expect(row.isActive, isFalse);
    expect(row.statusReason, 'Spam');
  });

  test('createAccount puts the new staff member on top', () async {
    final p = make();
    await p.load();
    final u = await p.createAccount(
      const NewStaffAccount(
        name: 'Sana Ahmed',
        email: 'sana@iub.edu.pk',
        role: UserRole.organizer,
        password: 'Temp#Pass123',
      ),
    );
    expect(p.items.first.uid, u.uid);
    expect(p.total, 25);
    expect(p.busy, isFalse);
  });

  test('createAccount errors come back as AppException', () async {
    final p = UserManagementProvider(
      auth: auth,
      repository: AdminUserRepository(
        firestore: db,
        accounts: FakeStaffAccounts(failWith: 'email-already-in-use'),
      ),
      clock: () => now,
    );
    await expectLater(
      p.createAccount(
        const NewStaffAccount(
          name: 'Sana Ahmed',
          email: 'sana@iub.edu.pk',
          role: UserRole.organizer,
          password: 'Temp#Pass123',
        ),
      ),
      throwsA(isA<AppException>()),
    );
    expect(p.busy, isFalse);
  });

  test('SuperOverviewProvider loads counts, stats and audit', () async {
    await db.doc(FirestorePaths.statsGlobal).set({
      'totalEvents': 12,
      'revenueLive': 5000,
      'revenueCash': 1000,
      'revenueSandbox': 999,
    });
    await db.doc(FirestorePaths.user('s1')).update({
      'lastLoginAt': now.subtract(const Duration(hours: 1)),
    });
    final o = SuperOverviewProvider(
      users: repo,
      stats: StatsRepository(firestore: db),
      clock: () => now,
    );
    await o.load();
    expect(o.loaded, isTrue);
    expect(o.totalUsers, 24);
    expect(o.roleCounts[UserRole.student], 22);
    expect(o.activeToday, 1);
    expect(o.totalEvents, 12);
    expect(o.revenue, 6000);
    expect(o.storageMb, greaterThan(0));

    // Without an approvals repository the workflow strip is "not measured",
    // never a false zero.
    expect(o.hasWorkflow, isFalse);
    expect(o.pendingEvents, 0);
    expect(o.snapshotAt, now);
  });

  test('the workflow strip counts the real queues', () async {
    // Only the fields the counts read: `status` for the queue, `endAt` for
    // "live now". Keeping them minimal means the test fails if the provider
    // ever starts needing something else silently.
    Future<void> event(String id, EventStatus status) => db
        .doc(FirestorePaths.event(id))
        .set({
          'status': status.value,
          'organizerId': 'or',
          'endAt': now.add(const Duration(days: 5)),
        });
    await event('p1', EventStatus.pending);
    await event('p2', EventStatus.pending);
    await event('a1', EventStatus.approved);
    await event('d1', EventStatus.draft);

    final o = SuperOverviewProvider(
      users: repo,
      stats: StatsRepository(firestore: db),
      approvals: ApprovalRepository(
        firestore: db,
        stats: StatsRepository(firestore: db),
      ),
      clock: () => now,
    );
    await o.load();

    expect(o.hasWorkflow, isTrue);
    expect(o.pendingEvents, 2, reason: 'two events wait for a decision');
    expect(o.liveEvents, 1, reason: 'approved and not ended');
    expect(o.changeRequests, 0, reason: 'no postpone/cancel requested');
  });
}
