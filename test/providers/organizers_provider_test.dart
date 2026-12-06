import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/organizer_repository.dart';
import 'package:unievent_360/features/users/logic/organizer_logic.dart';
import 'package:unievent_360/features/users/logic/user_admin_logic.dart';
import 'package:unievent_360/providers/organizer_insights_provider.dart';
import 'package:unievent_360/providers/organizers_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/organizer_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');
  late FakeFirebaseFirestore db;
  late FakeAuth auth;
  late OrganizerRepository repo;
  late AdminUserRepository users;

  setUp(() async {
    db = FakeFirebaseFirestore();
    auth = FakeAuth()..signIn(admin);
    repo = OrganizerRepository(firestore: db);
    users = AdminUserRepository(firestore: db, accounts: FakeStaffAccounts());
    await seedOrganizerWorld(db);
  });

  group('OrganizersProvider', () {
    OrganizersProvider make() =>
        OrganizersProvider(auth: auth, organizers: repo, users: users);

    test('load → sorted items + summary; sort changes order', () async {
      final p = make();
      await p.load();
      expect(p.loaded, isTrue);
      expect(p.items.map((u) => u.uid), ['or1', 'or2', 'or3']);
      expect(p.summary.active, 2);
      expect(p.summary.events, 44);
      p.setSort(OrganizerSort.added);
      expect(p.items.first.uid, 'or2');
    });

    test('demo / no Firebase → not available, nothing loads', () async {
      final p = OrganizersProvider(auth: auth, organizers: null, users: users);
      await p.load();
      expect(p.isAvailable, isFalse);
      expect(p.loaded, isFalse);
    });

    test('activeUpcoming uses the cached events', () async {
      final p = make();
      await p.load();
      final riya = p.items.first;
      final list = await p.activeUpcoming(riya);
      expect(list.map((e) => e.id), ['e1', 'e2']);
      await db.collection(FirestorePaths.events).doc('e1').delete();
      expect((await p.eventsOf(riya)).length, 3);
    });

    test('demote removes the organizer and writes the role', () async {
      final p = make();
      await p.load();
      final ali = p.items[1];
      expect(p.can(ali, UserAction.demote), isTrue);
      expect(await p.apply(ali, UserAction.demote), 'Ali Raza demoted');
      expect(p.items.map((u) => u.uid), isNot(contains('or2')));
      final d = (await db.doc(FirestorePaths.user('or2')).get()).data()!;
      expect(d['role'], 'student');
    });

    test('deactivate / reactivate update the card', () async {
      final p = make();
      await p.load();
      final ali = p.items[1];
      await p.apply(ali, UserAction.deactivate, reason: 'Left the society');
      final off = p.items.firstWhere((u) => u.uid == 'or2');
      expect(off.isActive, isFalse);
      expect(off.statusReason, 'Left the society');
      expect(p.summary.active, 1);
      await p.apply(off, UserAction.reactivate);
      expect(p.items.firstWhere((u) => u.uid == 'or2').isActive, isTrue);
    });

    test('wrong action → permission error', () async {
      final p = make();
      await p.load();
      expect(
        () => p.apply(p.items.first, UserAction.makeOrganizer),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('OrganizerInsightsProvider', () {
    test('load → suggestions + latest promotion; allPromotions', () async {
      final p = OrganizerInsightsProvider(auth: auth, repository: repo);
      await p.load();
      expect(p.loaded, isTrue);
      expect(p.error, isNull);
      expect(p.suggestions, hasLength(4));
      expect(p.latestPromotion?.targetName, 'Riya Khan');
      expect(await p.allPromotions(), hasLength(1));
    });

    test('no Firebase → nothing loads', () async {
      final p = OrganizerInsightsProvider(auth: auth, repository: null);
      await p.load();
      expect(p.isAvailable, isFalse);
      expect(p.loaded, isFalse);
      expect(p.latestPromotion, isNull);
    });
  });
}
