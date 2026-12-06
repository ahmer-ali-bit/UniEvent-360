import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/features/events/logic/event_form_logic.dart';
import 'package:unievent_360/providers/drafts_provider.dart';
import 'package:unievent_360/providers/organizer_dashboard_provider.dart';

import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final org = testUser('org', UserRole.organizer);
  late FakeFirebaseFirestore db;
  late EventRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = EventRepository(firestore: db);
    await seedEvents(db, [
      testEvent('live', status: EventStatus.approved),
      testEvent('live2', status: EventStatus.approved, start: nov5(15)),
      testEvent('pen', status: EventStatus.pending),
      for (var i = 0; i < 22; i++)
        testEvent(
          'd$i',
          draftStep: 1,
          updated: DateTime.utc(2026, 10, 1).add(Duration(hours: i)),
        ),
    ]);
  });

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 20));

  group('OrganizerDashboardProvider', () {
    OrganizerDashboardProvider make([UserModel? u]) {
      final p = OrganizerDashboardProvider(
        auth: FakeAuth()..signIn(u ?? org),
        repository: repo,
        clock: () => eventNow,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('load: counters + active tab soonest first', () async {
      final p = make();
      await p.load();
      expect(p.loaded, isTrue);
      expect(p.counts!.live, 2);
      expect(p.counts!.drafts, 22);
      expect(p.items.map((e) => e.id), ['live', 'live2']);
      expect((await p.activeEvents()).length, 2);
    });

    test('tabs switch; a save elsewhere reloads the counters', () async {
      final p = make();
      await p.load();
      await p.setTab(OrganizerTab.pending);
      expect(p.items.single.id, 'pen');
      await p.setTab(OrganizerTab.rejected);
      expect(p.items, isEmpty);

      await repo.saveDraft(testEvent('new'), isNew: true);
      await idle();
      expect(p.counts!.drafts, 23);
    });

    test('demo accounts never query', () async {
      final p = make(testUser('demo-org', UserRole.organizer));
      expect(p.isAvailable, isFalse);
      await p.load();
      expect(p.loaded, isFalse);
    });
  });

  group('DraftsProvider', () {
    DraftsProvider make() {
      final p = DraftsProvider(auth: FakeAuth()..signIn(org), repository: repo);
      addTearDown(p.dispose);
      return p;
    }

    test('pages newest first', () async {
      final p = make();
      await p.load();
      expect(p.items.length, 20);
      expect(p.items.first.id, 'd21');
      expect(p.hasMore, isTrue);
      await p.loadMore();
      expect(p.items.length, 22);
      expect(p.items.last.id, 'd0');
    });

    test('delete removes the card and the doc', () async {
      final p = make();
      await p.load();
      final first = p.items.first;
      final f = p.delete(first);
      expect(p.items.first.id, isNot(first.id));
      expect(p.isDeleting(first.id), isTrue);
      await f;
      await idle();
      expect(await repo.fetch(first.id), isNull);
      expect(p.items.any((e) => e.id == first.id), isFalse);
    });
  });
}
