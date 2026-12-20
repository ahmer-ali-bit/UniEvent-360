import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/organizer_repository.dart';

import '../helpers/organizer_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  late FakeFirebaseFirestore db;
  late OrganizerRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = OrganizerRepository(firestore: db);
    await seedOrganizerWorld(db);
  });

  test('fetchOrganizers returns every organizer (incl. deactivated)', () async {
    final list = await repo.fetchOrganizers();
    expect(list.map((u) => u.uid).toSet(), {'or1', 'or2', 'or3'});
    final riya = list.firstWhere((u) => u.uid == 'or1');
    expect(riya.eventsOrganized, 24);
    expect(riya.avgRating, closeTo(110 / 24, 1e-9));
    expect(riya.organizerSince?.toUtc(), DateTime.utc(2024, 10, 5));
  });

  test(
    'fetchSuggestions: active students / volunteers, most active first',
    () async {
      final list = await repo.fetchSuggestions();
      expect(list.map((u) => u.role).toSet(), {
        UserRole.student,
        UserRole.volunteer,
      });
      expect(list.first.eventsAttended, 6);
      expect(list.last.uid, 's0');
    },
  );

  test('fetchPromotions: only this admin\'s "made Organizer" logs', () async {
    await seedPromotion(
      db,
      actorId: 'someone-else',
      targetName: 'Other',
      email: 'x@iub.edu.pk',
      at: DateTime.now(),
    );
    final mine = await repo.fetchPromotions('ad');
    expect(mine.single.targetName, 'Riya Khan');
    expect(await repo.fetchPromotions('nobody'), isEmpty);
  });

  test('fetchEventsOf: newest first, only that organizer', () async {
    final events = await repo.fetchEventsOf('or1');
    expect(events.map((e) => e.id), ['e2', 'e1', 'e3']);
    expect(await repo.fetchEventsOf('or2'), isEmpty);
  });

  test('changeRole to Organizer stamps organizerSince', () async {
    final users = AdminUserRepository(
      firestore: db,
      accounts: FakeStaffAccounts(),
    );
    final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');
    final student = (await users.fetchUser('s1'))!;
    await users.changeRole(
      actor: admin,
      targets: [student],
      role: UserRole.organizer,
    );
    final d = (await db.doc(FirestorePaths.user('s1')).get()).data()!;
    expect(d['role'], 'organizer');
    expect(d['organizerSince'], isNotNull);
    expect((await repo.fetchPromotions('ad', limit: 5)).length, 2);
  });
}
