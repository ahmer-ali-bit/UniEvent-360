import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/organizer_repository.dart';
import 'package:unievent_360/features/users/logic/scope_logic.dart';
import 'package:unievent_360/providers/admin_scopes_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final noScope = withScope(testUser('ad3', UserRole.admin, name: 'Zara'));
  late FakeFirebaseFirestore db;
  late FakeAuth auth;

  setUp(() async {
    db = FakeFirebaseFirestore();
    auth = FakeAuth()..signIn(approvalSuper);
    await seedUsers(db, [
      approvalSuper,
      testUser('ad', UserRole.admin, name: 'Sara Admin'),
      noScope,
      approvalOrganizer,
    ]);
  });

  AdminScopesProvider make() => AdminScopesProvider(
    auth: auth,
    users: AdminUserRepository(firestore: db, accounts: FakeStaffAccounts()),
    organizers: OrganizerRepository(firestore: db),
  );

  test('loads admins, organizer counts, filters + search', () async {
    final s = make();
    await s.load();
    expect(s.admins, hasLength(2));
    expect(s.managedBy('ad'), 1);
    expect(s.visible.first.uid, 'ad3', reason: 'not set first');
    expect(s.countOf(ScopeFilter.notSet), 1);
    s.setFilter(ScopeFilter.department);
    expect(s.visible.single.uid, 'ad');
    s.setFilter(ScopeFilter.all);
    s.search('zara');
    expect(s.visible.single.uid, 'ad3');
    s.dispose();
  });

  test('setScope updates the list and Firestore', () async {
    final s = make();
    await s.load();
    await s.setScope(noScope, const StaffScope(EventLevel.faculty, 'FOS'));
    expect(s.countOf(ScopeFilter.faculty), 1);
    expect(s.busy, isFalse);
    final d = await db.doc(FirestorePaths.user('ad3')).get();
    expect(d.data()!['scopeCode'], 'FOS');
    s.dispose();
  });

  test('preview account reads nothing', () async {
    auth.signIn(testUser('demo-sa', UserRole.superAdmin));
    final s = make();
    await s.load();
    expect(s.isAvailable, isFalse);
    expect(s.loaded, isFalse);
    s.dispose();
  });
}
