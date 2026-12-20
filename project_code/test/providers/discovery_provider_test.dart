import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/repositories/discovery_repository.dart';
import 'package:unievent_360/features/discovery/logic/search_filter_state.dart';
import 'package:unievent_360/providers/discovery_provider.dart';
import 'package:unievent_360/providers/search_provider.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  group('DiscoveryRepository (fake Firestore)', () {
    late FakeFirebaseFirestore db;
    late DiscoveryRepository repo;

    setUp(() async {
      db = FakeFirebaseFirestore();
      repo = DiscoveryRepository(firestore: db);
      await seedEvents(db, [
        disco('a', start: nov(5), keywords: ['ai', 'workshop']),
        disco('p', start: nov(6), status: EventStatus.postponed),
        disco('pend', status: EventStatus.pending, keywords: ['ai']),
        disco('old', start: nov(1), end: nov(2), keywords: ['ai']),
      ]);
    });

    test('stream = published and not ended', () async {
      final b = await repo.watchUpcoming(discoNow).first;
      expect(b.events.map((e) => e.id).toSet(), {'a', 'p'});
      expect(b.hasMore, isFalse);
    });

    test('server search by one token', () async {
      final r = await repo.search('ai', discoNow);
      expect(r.map((e) => e.id), ['a']);
    });
  });

  group('DiscoveryProvider', () {
    late FakeAuth auth;
    late FakeDiscoveryRepository repo;
    late DiscoveryProvider d;

    setUp(() {
      auth = FakeAuth()..signIn(student(tags: ['ai_ml']));
      repo = FakeDiscoveryRepository(
        server: [disco('srv', title: 'AI Robotics Talk', start: nov(9))],
      );
      d = DiscoveryProvider(
        auth: auth,
        repository: repo,
        clock: () => discoNow,
      );
    });

    tearDown(() => d.dispose());

    test('starts once, builds sections from one stream', () async {
      repo.emit([
        disco('ai', title: 'AI Workshop', tags: ['ai_ml'], start: nov(6)),
        disco('today', start: nov(3, 15)),
      ]);
      d.start();
      d.start();
      await pumpEventQueue();
      expect(repo.watches, 1);
      expect(d.loaded, isTrue);
      expect(d.events.map((e) => e.id), ['today', 'ai']);
      expect(d.sections.forYou.map((e) => e.id), ['ai']);
      expect(d.sections.today.map((e) => e.id), ['today']);
    });

    test('live updates recompute sections', () async {
      d.start();
      await pumpEventQueue();
      expect(d.events, isEmpty);
      repo.emit([disco('new', start: nov(4))]);
      await pumpEventQueue();
      expect(d.events.map((e) => e.id), ['new']);
    });

    test('refresh re-subscribes and completes', () async {
      d.start();
      await pumpEventQueue();
      await d.refresh();
      expect(repo.watches, 2);
    });

    test('sign-out clears and stops; next start() subscribes again', () async {
      repo.emit([disco('x')]);
      d.start();
      await pumpEventQueue();
      auth.fakeSignOut();
      expect(d.events, isEmpty);
      expect(d.loaded, isFalse);
      auth.signIn(student(uid: 'other'));
      await pumpEventQueue();
      expect(repo.watches, 1);
      d.start();
      await pumpEventQueue();
      expect(repo.watches, 2);
    });

    test('no repository → loaded and empty', () async {
      final none = DiscoveryProvider(auth: auth, clock: () => discoNow)
        ..start();
      await pumpEventQueue();
      expect(none.loaded, isTrue);
      expect(none.events, isEmpty);
      none.dispose();
    });

    test('server search is cached per token', () async {
      d.start();
      await pumpEventQueue();
      await d.searchServer('ai');
      await d.searchServer('ai');
      expect(repo.searched, ['ai']);
    });
  });

  group('SearchProvider', () {
    late FakeDiscoveryRepository repo;
    late DiscoveryProvider d;

    setUp(() async {
      final auth = FakeAuth()..signIn(student());
      repo = FakeDiscoveryRepository(
        server: [disco('srv', title: 'AI Robotics Talk', start: nov(9))],
      );
      repo.emit([
        disco('ai', title: 'AI Workshop', start: nov(5), free: true),
        disco('biz', title: 'AI in Business', start: nov(4)),
        disco('music', title: 'Cultural Night', start: nov(6)),
      ]);
      d = DiscoveryProvider(auth: auth, repository: repo, clock: () => discoNow)
        ..start();
      await pumpEventQueue();
    });

    tearDown(() => d.dispose());

    test('few local hits → one server query, merged', () async {
      final s = SearchProvider(discovery: d, query: 'ai');
      await pumpEventQueue();
      expect(repo.searched, ['ai']);
      expect(s.results.map((e) => e.id).toSet(), {'ai', 'biz', 'srv'});
      s.setQuery('ai busi');
      await pumpEventQueue();
      expect(repo.searched, ['ai']);
      expect(s.results.map((e) => e.id), ['biz']);
      s.dispose();
    });

    test('1-letter query never hits the server; dispose mid-search', () async {
      final one = SearchProvider(discovery: d, query: 'a');
      await pumpEventQueue();
      expect(repo.searched, isEmpty);
      one.dispose();
      SearchProvider(discovery: d, query: 'robo').dispose();
      await pumpEventQueue();
      expect(repo.searched, ['robo']);
    });

    test('filters, live count and clear', () async {
      final s = SearchProvider(discovery: d);
      expect(s.results, hasLength(3));
      const free = SearchFilterState(price: PriceFilter.free);
      expect(s.countFor(free), 1);
      s.setFilters(free);
      expect(s.results.map((e) => e.id), ['ai']);
      s.clearFilters();
      expect(s.results, hasLength(3));
      expect(repo.searched, isEmpty);
      s.dispose();
    });

    test('preset trending sorts by popularity', () {
      final s = SearchProvider(
        discovery: d,
        filters: SearchFilterState.forPreset(DiscoveryPreset.trending),
      );
      expect(s.sort, SortOption.popularity);
      expect(s.results, isEmpty);
      s.setSort(SortOption.date);
      expect(s.sort, SortOption.date);
      s.dispose();
    });
  });
}
