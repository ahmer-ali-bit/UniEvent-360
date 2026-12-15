import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/models/venue_slot.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/features/events/logic/event_form_logic.dart';

import '../helpers/event_fakes.dart';
import '../helpers/test_clock.dart';
import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final org = testUser('org', UserRole.organizer, name: 'Ali Organizer');
  late FakeFirebaseFirestore db;
  late EventRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = EventRepository(firestore: db);
    await seedVenues(db, venueWorld);
    await seedUsers(db, [
      org,
      testUser('ad', UserRole.admin),
      testUser('sa', UserRole.superAdmin),
      testUser('off', UserRole.admin, active: false),
    ]);
  });

  Future<Map<String, dynamic>?> doc(String path) async =>
      (await db.doc(path).get()).data();

  Future<List<VenueSlot>> slots([String venue = 'v1']) async => [
    for (final m
        in (await doc(
                  FirestorePaths.venueSchedule(venue, shiftDayKey(11, 5)),
                ))?['slots']
                as List? ??
            const [])
      VenueSlot.fromMap(Map<String, dynamic>.from(m as Map)),
  ];

  Future<EventModel> submit(EventModel e) =>
      repo.submit(actor: org, event: e, now: eventNow);

  group('drafts', () {
    test('new draft is created, update keeps createdAt + counters', () async {
      final e = testEvent('e1', draftStep: 1);
      await repo.saveDraft(e, isNew: true);
      expect(repo.revision.value, 1);
      final first = await doc(FirestorePaths.event('e1'));
      expect(first!['status'], 'draft');
      await db.doc(FirestorePaths.event('e1')).update({
        'counters.bookmarks': 3,
      });

      await repo.saveDraft(
        e.copyWith(title: 'AI Summit 2026', draftStep: 2),
        isNew: false,
      );
      final d = await doc(FirestorePaths.event('e1'));
      expect(d!['title'], 'AI Summit 2026');
      expect(d['draftStep'], 2);
      expect(d['createdAt'], first['createdAt']);
      expect((d['counters'] as Map)['bookmarks'], 3);
    });

    test('fetchDrafts: own drafts, newest first; delete', () async {
      await seedEvents(db, [
        testEvent('a', draftStep: 1),
        testEvent('b', draftStep: 2, updated: shiftPkt(10, 25)),
        testEvent('c', organizerId: 'other'),
        testEvent('p', status: EventStatus.pending),
      ]);
      final page = await repo.fetchDrafts('org');
      expect(page.items.map((e) => e.id), ['b', 'a']);

      await repo.deleteDraft(page.items.first);
      expect(await doc(FirestorePaths.event('b')), isNull);
      expect((await repo.fetchDrafts('org')).items.single.id, 'a');
    });
  });

  group('dashboard', () {
    setUp(
      () => seedEvents(db, [
        testEvent('live', status: EventStatus.approved),
        testEvent(
          'old',
          status: EventStatus.approved,
          start: shiftPkt(10, 1, 5),
          end: shiftPkt(10, 1, 8),
        ),
        testEvent('pen', status: EventStatus.pending),
        testEvent('rej', status: EventStatus.rejected),
        testEvent('dr', draftStep: 1),
        testEvent('x', organizerId: 'other', status: EventStatus.approved),
      ]),
    );

    test('tabs return the right events', () async {
      Future<List<String>> ids(OrganizerTab t) async => [
        for (final e in (await repo.fetchMine(
          uid: 'org',
          tab: t,
          now: eventNow,
        )).items)
          e.id,
      ];
      expect(await ids(OrganizerTab.active), ['live']);
      expect(await ids(OrganizerTab.pending), ['pen']);
      expect(await ids(OrganizerTab.rejected), ['rej']);
      expect(await ids(OrganizerTab.completed), ['old']);
      expect(await ids(OrganizerTab.postponed), isEmpty);
    });

    test('counts', () async {
      final c = await repo.counts('org', eventNow);
      expect(c.total, 4);
      expect(c.live, 1);
      expect(c.pending, 1);
      expect(c.completed, 1);
      expect(c.drafts, 1);
    });
  });

  group('anti-clash + submit', () {
    final other = VenueSlot(
      eventId: 'other',
      title: 'Tech Talk',
      startAt: nov5(14),
      endAt: nov5(17),
    );

    test('findClash reads the day docs, ignores own slot', () async {
      await seedSlot(db, other);
      expect(
        await repo.findClash(
          venueId: 'v1',
          start: nov5(15),
          end: nov5(18),
          eventId: 'e1',
        ),
        isA<VenueSlot>().having((s) => s.title, 'title', 'Tech Talk'),
      );
      expect(
        await repo.findClash(
          venueId: 'v1',
          start: nov5(15),
          end: nov5(18),
          eventId: 'other',
        ),
        isNull,
      );
    });

    test(
      'submit: pending + inventory + stats + approver alert; no slot reservation',
      () async {
        await seedSlot(db, other);
        final e = await submit(testEvent('e1'));
        expect(e.status, EventStatus.pending);
        expect(e.statusHistory.single.status, EventStatus.pending);
        expect(e.searchKeywords, isNotEmpty);

        final d = await doc(FirestorePaths.event('e1'));
        expect(d!['status'], 'pending');
        expect(d['venueAddress'], 'IUB, Bahawalpur');
        expect(d['createdAt'], isNotNull);
        expect((d['counters'] as Map)['bookings'], 0);

        expect((await slots()).map((s) => s.eventId), ['other']);
        final inv = await doc(FirestorePaths.inventoryTier('e1', 'general'));
        expect(inv!['capacity'], 200);
        expect(inv['sold'], 0);
        expect((await doc(FirestorePaths.eventLiveStats('e1')))!['scanned'], 0);

        // No manager → university event, only active Super Admins decide.
        expect(d['level'], 'university');
        expect(d['approverId'], '');
        final notes = await db.collection(FirestorePaths.notifications).get();
        expect([for (final n in notes.docs) n.data()['userId']], ['sa']);
        expect(notes.docs.first.data()['type'], 'eventSubmitted');
      },
    );

    test('managed organizer: scope forced + only its admin alerted', () async {
      final managed = UserModel.fromMap({
        ...org.toMap(),
        'scopeLevel': 'department',
        'scopeCode': 'IT',
        'managerId': 'ad',
        'managerName': 'Sara Admin',
      }, org.uid);
      final e = await repo.submit(
        actor: managed,
        event: testEvent('e1').copyWith(level: EventLevel.faculty),
        now: eventNow,
      );
      expect(e.level, EventLevel.department);
      expect(e.departmentCode, 'IT');
      expect(e.facultyCode, 'FOC');
      expect(e.approverId, 'ad');
      final d = await doc(FirestorePaths.event('e1'));
      expect(d!['approverId'], 'ad');
      final notes = await db.collection(FirestorePaths.notifications).get();
      expect([for (final n in notes.docs) n.data()['userId']], ['ad']);
    });

    test(
      'submit leaves slot decisions to review; venue checks still apply',
      () async {
        await seedSlot(db, other);
        final clash = testEvent('e1', start: nov5(16), end: nov5(18));
        final pending = await submit(clash);
        expect(pending.status, EventStatus.pending);
        expect(await doc(FirestorePaths.event('e1')), isNotNull);
        // Submission cannot steal the lock; the admin approval transaction
        // re-checks this conflict and will refuse to approve it.
        expect((await slots()).map((s) => s.eventId), ['other']);

        await expectLater(
          submit(testEvent('e2', venueId: 'v2')),
          throwsA(isA<AppException>()),
        );
        await expectLater(
          submit(testEvent('e3', capacity: 900)),
          throwsA(
            isA<AppException>().having(
              (x) => x.message,
              'message',
              contains('venue capacity'),
            ),
          ),
        );
        expect((await slots()).single.eventId, 'other');
      },
    );

    test('other place: no venue cap or schedule writes', () async {
      await seedSlot(db, other);
      final first = await submit(testEvent('e1'));
      expect((await slots()).map((s) => s.eventId), ['other']);
      await db.doc(FirestorePaths.event('e1')).update({'status': 'rejected'});

      final e = await submit(
        testEvent('e1', venueId: '', capacity: 900).copyWith(
          venueName: ' Hotel One ',
          venueAddress: 'Circular Road, Bahawalpur',
          venueLat: 29.3956,
          venueLng: 71.6836,
          statusHistory: first.statusHistory,
        ),
      );
      expect(e.venueName, 'Hotel One');
      final d = await doc(FirestorePaths.event('e1'));
      expect(d!['venueId'], '');
      expect(d['venueLat'], 29.3956);
      expect((await slots()).map((s) => s.eventId), ['other']);
      final inv = await doc(FirestorePaths.inventoryTier('e1', 'general'));
      expect(inv!['capacity'], 900);
    });

    test('other place needs a name and a map pin', () async {
      await expectLater(
        submit(testEvent('e1', venueId: '')),
        throwsA(
          isA<AppException>().having(
            (x) => x.message,
            'message',
            contains('pick its location'),
          ),
        ),
      );
      await expectLater(
        submit(
          testEvent(
            'e2',
            venueId: '',
          ).copyWith(venueName: ' ', venueLat: 29.39, venueLng: 71.68),
        ),
        throwsA(isA<AppException>()),
      );
      expect(await doc(FirestorePaths.event('e1')), isNull);
      expect(await doc(FirestorePaths.event('e2')), isNull);
    });

    test('resubmit updates event and inventory without writing slots', () async {
      final first = await submit(
        testEvent('e1').copyWith(
          ticketMode: TicketMode.tiers,
          tiers: {
            ...testEvent('e1').tiers,
            'vip': const TicketTier(id: 'vip', name: 'VIP', capacity: 20),
          },
        ),
      );
      await db.doc(FirestorePaths.event('e1')).update({'status': 'rejected'});

      final again = await submit(
        testEvent(
          'e1',
          start: nov5(15),
          end: nov5(17),
        ).copyWith(statusHistory: first.statusHistory),
      );
      expect(again.statusHistory.length, 2);
      expect(again.statusHistory.last.note, 'Resubmitted after changes');
      expect(await slots(), isEmpty);
      expect(await doc(FirestorePaths.inventoryTier('e1', 'vip')), isNull);
    });

    test(
      'approved event cannot be submitted again; minor save works',
      () async {
        await seedEvents(db, [testEvent('ok', status: EventStatus.approved)]);
        await expectLater(
          submit(testEvent('ok')),
          throwsA(isA<AppException>()),
        );
        await expectLater(
          repo.submit(
            actor: testUser('bad', UserRole.organizer),
            event: testEvent('ok'),
            now: eventNow,
          ),
          throwsA(isA<AppException>()),
        );

        final saved = await repo.saveMinor(
          testEvent(
            'ok',
            status: EventStatus.approved,
          ).copyWith(description: 'New agenda', interestTags: ['ai']),
        );
        expect(saved.searchKeywords, contains('ai'));
        final d = await doc(FirestorePaths.event('ok'));
        expect(d!['description'], 'New agenda');
        expect(d['status'], 'approved');
      },
    );
  });
}
