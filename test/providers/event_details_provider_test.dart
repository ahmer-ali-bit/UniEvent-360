import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/data/services/eta_service.dart';
import 'package:unievent_360/data/services/location_service.dart';
import 'package:unievent_360/features/event_details/logic/event_details_logic.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';
import 'package:unievent_360/providers/event_details_provider.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/event_details_fakes.dart';
import '../helpers/notification_fakes.dart';

class _Location extends LocationService {
  _Location();

  LocationAccess value = LocationAccess.granted;

  @override
  Future<LocationAccess> access({bool request = false}) async => value;

  @override
  Future<LatLng?> position() async => const LatLng(29.39, 71.68);
}

class _Eta extends EtaService {
  _Eta(this.minutes);

  final int minutes;
  int calls = 0;

  @override
  Future<TravelEstimate> estimate(LatLng from, LatLng to) async {
    calls++;
    return TravelEstimate(distanceKm: 9, duration: Duration(minutes: minutes));
  }
}

void main() {
  late FakeAuth auth;
  late FakeEventDetailsRepository repo;
  late DateTime now;

  setUp(() {
    auth = FakeAuth()..signIn(student());
    repo = FakeEventDetailsRepository();
    now = discoNow;
  });

  EventDetailsProvider make({
    bool extras = true,
    FakeEventDetailsRepository? r,
    EtaService? eta,
    LocationService? location,
  }) => EventDetailsProvider(
    eventId: 'ai',
    auth: auth,
    repository: r ?? repo,
    extras: extras,
    eta: eta,
    location: location ?? _Location(),
    clock: () => now,
  );

  test('Q&A card: count only when there may be more than 2', () async {
    final p = make()..start();
    QuestionModel q(String id) => QuestionModel(
      id: id,
      uid: 'u',
      name: 'U',
      text: 'Question $id?',
      createdAt: discoNow,
    );
    expect(p.qa, isNull);
    repo.questions([q('a')], total: 9);
    await pumpEventQueue();
    expect(p.qa?.count, 1);
    repo.questions([q('b'), q('a')], total: 9);
    await pumpEventQueue();
    expect(p.qa?.count, 9);
    expect(p.qa?.latest.map((e) => e.id), ['b', 'a']);
    p.dispose();
  });

  test('extras off → no Q&A listener', () async {
    final p = make(extras: false)..start();
    repo.questions([], total: 0);
    await pumpEventQueue();
    expect(p.qa, isNull);
    p.dispose();
  });

  test('loading → live event, seats and booking', () async {
    final p = make()..start();
    expect(p.loading, isTrue);
    expect(p.cta, isNull);
    repo.event(richEvent());
    await pumpEventQueue();
    expect(p.loading, isFalse);
    expect(p.event?.title, 'AI for Tomorrow');
    expect(p.price?.from, 500);
    // Seats unknown → never "sold out" yet.
    expect(p.cta?.kind, CtaKind.book);
    repo.inventory({
      'general': seats('general', sold: 100),
      'vip': seats('vip', capacity: 20, sold: 20),
    });
    await pumpEventQueue();
    expect(p.inventoryReady, isTrue);
    expect(p.cta?.kind, CtaKind.waitlist);
    repo.booking(booking('ai'));
    await pumpEventQueue();
    expect(p.cta?.kind, CtaKind.viewTicket);
    p.dispose();
  });

  test('initial event shows instantly', () {
    final p = EventDetailsProvider(
      eventId: 'ai',
      auth: auth,
      repository: repo,
      initial: richEvent(),
      clock: () => now,
    );
    expect(p.loading, isFalse);
    expect(p.event, isNotNull);
    p.dispose();
  });

  test('deleted or unpublished → unavailable', () async {
    final p = make()..start();
    repo.event(null);
    await pumpEventQueue();
    expect(p.unavailable, isTrue);
    repo.event(richEvent(status: EventStatus.pending));
    await pumpEventQueue();
    expect(p.unavailable, isTrue);
    expect(p.event, isNull);
    p.dispose();
  });

  test('stream error → error, retry re-listens', () async {
    final bad = FakeEventDetailsRepository(failEvent: true);
    final p = make(r: bad)..start();
    await pumpEventQueue();
    expect(p.error, isNotNull);
    expect(p.unavailable, isFalse);
    await p.retry();
    expect(bad.eventWatches, 2);
    p.dispose();
  });

  test('gallery / speaker mode listens to the event only', () async {
    final p = make(extras: false)..start();
    await pumpEventQueue();
    expect(repo.eventWatches, 1);
    expect(repo.inventoryWatches, 0);
    expect(repo.bookingWatches, 0);
    p.dispose();
  });

  test('signed-out user: no booking listener', () async {
    auth = FakeAuth();
    final p = make()..start();
    await pumpEventQueue();
    expect(repo.bookingWatches, 0);
    p.dispose();
  });

  test('no repository → stays idle', () {
    final p = EventDetailsProvider(eventId: 'ai', auth: auth, repository: null)
      ..start();
    expect(p.loading, isTrue);
    p.dispose();
  });

  test('button flips by itself at start and end', () {
    fakeAsync((async) {
      final e = richEvent(start: now.add(const Duration(minutes: 10)));
      repo.event(e);
      var ticks = 0;
      final p = make()
        ..addListener(() => ticks++)
        ..start();
      async.flushMicrotasks();
      expect(p.cta?.kind, CtaKind.book);
      final before = ticks;
      now = e.startAt.add(const Duration(seconds: 1));
      async.elapse(const Duration(minutes: 10, seconds: 2));
      expect(ticks, greaterThan(before));
      expect(p.cta?.kind, CtaKind.started);
      now = e.endAt.add(const Duration(seconds: 1));
      async.elapse(const Duration(hours: 3, seconds: 2));
      expect(p.cta?.kind, CtaKind.ended);
      p.dispose();
    });
  });

  test('ETA only for a confirmed ticket near the start', () async {
    final eta = _Eta(20);
    final p = make(eta: eta)..start();
    repo.event(richEvent(start: now.add(const Duration(minutes: 60))));
    await pumpEventQueue();
    expect(eta.calls, 0);
    repo.booking(booking('ai'));
    await pumpEventQueue();
    expect(eta.calls, 1);
    expect(p.travel, const Duration(minutes: 20));
    p.dispose();
  });

  test('ETA skipped: far start, no permission, out of town', () async {
    final far = _Eta(20);
    final a = make(eta: far)..start();
    repo
      ..event(richEvent(start: now.add(const Duration(days: 2))))
      ..booking(booking('ai'));
    await pumpEventQueue();
    expect(far.calls, 0);
    a.dispose();

    final denied = _Eta(20);
    final r2 = FakeEventDetailsRepository()
      ..event(richEvent(start: now.add(const Duration(minutes: 60))))
      ..booking(booking('ai'));
    final b = make(
      r: r2,
      eta: denied,
      location: _Location()..value = LocationAccess.denied,
    )..start();
    await pumpEventQueue();
    expect(denied.calls, 0);
    expect(b.travel, isNull);
    b.dispose();

    final r3 = FakeEventDetailsRepository()
      ..event(richEvent(start: now.add(const Duration(minutes: 60))))
      ..booking(booking('ai'));
    final c = make(r: r3, eta: _Eta(400))..start();
    await pumpEventQueue();
    expect(c.travel, isNull);
    c.dispose();
  });
}
