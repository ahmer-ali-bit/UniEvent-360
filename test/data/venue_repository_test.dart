import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/features/venues/logic/venue_logic.dart';

import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');
  late FakeFirebaseFirestore db;
  late VenueRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = VenueRepository(firestore: db);
    await seedVenues(db, venueWorld);
  });

  Future<List<Map<String, dynamic>>> logs() async {
    final s = await db.collection(FirestorePaths.auditLogs).get();
    return [for (final d in s.docs) d.data()];
  }

  test('fetchAll A–Z; fetch by id; demo ids skip Firestore', () async {
    final all = await repo.fetchAll();
    expect(all.map((v) => v.id), ['v2', 'v1', 'v3']);
    expect((await repo.fetch('v1'))?.name, 'Main Auditorium');
    expect(await repo.fetch('missing'), isNull);
    expect(await repo.fetch(DemoVenues.auditoriumId), isNotNull);
  });

  test('nameTaken: case / spaces ignored, same campus only', () async {
    const campus = 'Baghdad-ul-Jadeed Campus';
    expect(
      await repo.nameTaken(name: ' main  AUDITORIUM ', campus: campus),
      isTrue,
    );
    expect(
      await repo.nameTaken(
        name: 'Main Auditorium',
        campus: campus,
        exceptId: 'v1',
      ),
      isFalse,
    );
    expect(
      await repo.nameTaken(name: 'Main Auditorium', campus: 'Abbasia Campus'),
      isFalse,
    );
  });

  test('create writes the venue + venueCreated audit', () async {
    final v = testVenue(repo.newId(), name: 'Green Lawn', type: 'Open Air');
    await repo.create(actor: admin, venue: v);
    final d = (await db.doc(FirestorePaths.venue(v.id)).get()).data()!;
    expect(d['searchName'], 'green lawn');
    expect(d['createdAt'], isNotNull);
    final l = await logs();
    expect(l.single['action'], AuditAction.venueCreated.value);
    expect(l.single['targetId'], v.id);
  });

  test('update writes only changed fields; deactivate is audited', () async {
    final hall = venueWorld.first;
    await repo.update(
      actor: admin,
      before: hall,
      after: hall.copyWith(capacity: 450),
    );
    var d = (await db.doc(FirestorePaths.venue('v1')).get()).data()!;
    expect(d['capacity'], 450);
    expect((await logs()).single['action'], AuditAction.venueUpdated.value);

    await repo.update(actor: admin, before: hall, after: hall);
    expect(await logs(), hasLength(1)); // no change → no write

    await repo.setActive(actor: admin, venue: hall, active: false);
    d = (await db.doc(FirestorePaths.venue('v1')).get()).data()!;
    expect(d['isActive'], isFalse);
    expect(
      (await logs()).map((l) => l['action']),
      contains(AuditAction.venueDeactivated.value),
    );
  });

  test('eventsFrom: this venue, from yesterday on', () async {
    final now = DateTime(2026, 10, 19, 12);
    Future<void> event(String id, String venue, DateTime start) => db
        .doc(FirestorePaths.event(id))
        .set(
          EventModel(
            id: id,
            title: id,
            venueId: venue,
            startAt: start,
            endAt: start.add(const Duration(hours: 2)),
            status: EventStatus.approved,
          ).toMap(),
        );
    await event('old', 'v1', DateTime(2026, 10, 1));
    await event('next', 'v1', DateTime(2026, 10, 22));
    await event('today', 'v1', DateTime(2026, 10, 19, 9));
    await event('other', 'v2', DateTime(2026, 10, 22));
    final list = await repo.eventsFrom('v1', now);
    expect(list.map((e) => e.id), ['today', 'next']);
  });

  test('createAll gives each venue a fresh id', () async {
    await repo.createAll(actor: admin, venues: VenueLogic.seed('ad'));
    final all = await repo.fetchAll();
    expect(all, hasLength(9));
    expect(all.map((v) => v.id).toSet(), hasLength(9));
    expect(await logs(), hasLength(6));
  });
}
