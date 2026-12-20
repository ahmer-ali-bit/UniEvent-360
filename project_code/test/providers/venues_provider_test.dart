import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/features/venues/logic/venue_logic.dart';
import 'package:unievent_360/providers/venues_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');
  final now = DateTime(2026, 10, 19, 12);
  late FakeFirebaseFirestore db;
  late VenuesProvider p;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await seedVenues(db, venueWorld);
    p = VenuesProvider(
      auth: FakeAuth()..signIn(admin),
      repository: VenueRepository(firestore: db),
      clock: () => now,
    );
    await p.load();
  });

  test('load → items A–Z + summary', () {
    expect(p.loaded, isTrue);
    expect(p.items.map((v) => v.id), ['v2', 'v1', 'v3']);
    expect(p.summary.total, 3);
  });

  test('search, campus and status filters; clear', () {
    p.setQuery('lab');
    expect(p.items.map((v) => v.id), ['v2']);
    p.setQuery('');
    p.setCampus('Abbasia Campus');
    expect(p.items.map((v) => v.id), ['v3']);
    expect(p.summary.total, 1);
    p.setCampus(null);
    p.toggleStatus(VenueStatus.active);
    expect(p.items.map((v) => v.id), ['v1']);
    p.toggleStatus(VenueStatus.active); // tap again = all
    expect(p.items, hasLength(3));
    p
      ..setQuery('zzz')
      ..clearFilters();
    expect(p.items, hasLength(3));
  });

  test('upsert replaces or adds', () {
    p.upsert(venueWorld.first.copyWith(capacity: 10));
    expect(p.items.firstWhere((v) => v.id == 'v1').capacity, 10);
    p.upsert(testVenue('v9', name: 'Amphitheatre'));
    expect(p.items.first.id, 'v9');
  });

  test('setActive writes + returns the toast', () async {
    final hall = p.items.firstWhere((v) => v.id == 'v1');
    expect(await p.setActive(hall, false), 'Main Auditorium deactivated');
    expect(p.items.firstWhere((v) => v.id == 'v1').isActive, isFalse);
    expect(p.isBusy('v1'), isFalse);
    final d = (await db.doc(FirestorePaths.venue('v1')).get()).data()!;
    expect(d['isActive'], isFalse);
  });

  test('holdingEvents keeps upcoming holding events only', () async {
    Future<void> event(String id, EventStatus s) => db
        .doc(FirestorePaths.event(id))
        .set(
          EventModel(
            id: id,
            title: id,
            venueId: 'v1',
            startAt: DateTime(2026, 10, 25, 10),
            endAt: DateTime(2026, 10, 25, 12),
            status: s,
          ).toMap(),
        );
    await event('ok', EventStatus.approved);
    await event('gone', EventStatus.cancelled);
    final list = await p.holdingEvents(venueWorld.first);
    expect(list.map((e) => e.id), ['ok']);
  });

  test('seed adds only the missing sample venues', () async {
    // "Main Auditorium" + "CS Lab 1" already exist.
    expect(await p.seed(), 4);
    expect(p.items, hasLength(7));
    expect(await p.seed(), 0);
  });

  test('demo uid → not available', () async {
    final demo = VenuesProvider(
      auth: FakeAuth()..signIn(testUser('demo-admin', UserRole.admin)),
      repository: VenueRepository(firestore: db),
    );
    await demo.load();
    expect(demo.isAvailable, isFalse);
    expect(demo.loaded, isFalse);
  });
}
