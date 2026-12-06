import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/venue_slot.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/test_clock.dart';
import '../helpers/event_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final admin = approvalAdmin;
  late FakeFirebaseFirestore db;
  late ApprovalRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = ApprovalRepository(firestore: db);
    await seedApprovalWorld(db);
  });

  Future<Map<String, dynamic>?> doc(String path) async =>
      (await db.doc(path).get()).data();

  Future<List<VenueSlot>> slots(String venue, String day) async => [
    for (final m
        in (await doc(FirestorePaths.venueSchedule(venue, day)))?['slots']
                as List? ??
            const [])
      VenueSlot.fromMap(Map<String, dynamic>.from(m as Map)),
  ];

  VenueSlot slotOf(EventModel e) => VenueSlot(
    eventId: e.id,
    title: e.title,
    startAt: e.startAt,
    endAt: e.endAt,
  );

  Future<List<Map<String, dynamic>>> all(String col) async => [
    for (final d in (await db.collection(col).get()).docs) d.data(),
  ];

  group('lists', () {
    test('queue is oldest first, counts match', () async {
      await seedEvents(db, [
        pendingEvent('new', submitted: shiftPkt(10, 22)),
        pendingEvent('old', submitted: shiftPkt(10, 18)),
        testEvent('d1'),
        changeEvent('c1', PendingChangeType.cancel),
      ]);
      final q = await repo.fetchQueue();
      expect(q.items.map((e) => e.id), ['old', 'new']);
      expect(await repo.pendingCount(), 2);
      final r = await repo.fetchReapprovals();
      expect(r.items.single.id, 'c1');
      expect(await repo.reapprovalCount(), 1);
    });

    test('active count + live events with gate numbers', () async {
      final now = nov5(11);
      await seedEvents(db, [
        testEvent('live', status: EventStatus.approved),
        testEvent(
          'later',
          status: EventStatus.approved,
          start: nov5(18),
          end: nov5(20),
        ),
        testEvent(
          'ended',
          status: EventStatus.approved,
          start: nov5(6),
          end: nov5(8),
        ),
        pendingEvent('p'),
      ]);
      await db.doc(FirestorePaths.eventLiveStats('live')).set({'valid': 120});
      expect(await repo.activeCount(now), 2);
      final live = await repo.liveEvents(now);
      expect(live.single.event.id, 'live');
      expect(live.single.stats.valid, 120);
    });
  });

  group('approve', () {
    test('publishes, writes the slot, counts, audits and notifies', () async {
      final e = pendingEvent('e1');
      await seedEvents(db, [e]);
      final saved = await repo.approve(actor: admin, event: e, now: eventNow);

      expect(saved.status, EventStatus.approved);
      expect(repo.revision.value, 1);
      final stored = EventModel.fromMap(
        (await doc(FirestorePaths.event('e1')))!,
        'e1',
      );
      expect(stored.status, EventStatus.approved);
      expect(stored.publishedAt, isNotNull);
      expect(stored.statusHistory.last.byUid, 'ad');
      expect((await slots('v1', shiftDayKey(11, 5))).single.eventId, 'e1');
      expect((await doc(FirestorePaths.user('org')))!['eventsOrganized'], 1);
      expect((await doc(FirestorePaths.statsGlobal))!['totalEvents'], 1);

      final audit = (await all(FirestorePaths.auditLogs)).single;
      expect(audit['action'], 'eventApproved');
      expect(audit['targetId'], 'e1');
      final n = (await all(FirestorePaths.notifications)).single;
      expect(n['userId'], 'org');
      expect(n['type'], 'eventApproved');
    });

    test('blocked by a clash, a passed start or another admin', () async {
      final e = pendingEvent('e1');
      await seedEvents(db, [e]);
      await seedSlot(
        db,
        VenueSlot(
          eventId: 'x',
          title: 'Robotics Expo',
          startAt: nov5(12),
          endAt: nov5(15),
        ),
      );
      await expectLater(
        repo.approve(actor: admin, event: e, now: eventNow),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        repo.approve(actor: admin, event: e, now: nov5(11)),
        throwsA(
          isA<AppException>().having(
            (x) => x.message,
            'message',
            contains('already started'),
          ),
        ),
      );
      await db.doc(FirestorePaths.event('e1')).update({'status': 'rejected'});
      await expectLater(
        repo.approve(actor: admin, event: e, now: eventNow),
        throwsA(
          isA<AppException>().having(
            (x) => x.message,
            'message',
            contains('Already reviewed'),
          ),
        ),
      );
      expect(repo.revision.value, 0);
    });
  });

  group('reject', () {
    test('needs a real reason, frees the slot, saves feedback', () async {
      final e = pendingEvent('e1');
      await seedEvents(db, [e]);
      await seedSlot(db, slotOf(e));
      await expectLater(
        repo.reject(actor: admin, event: e, now: eventNow, reason: 'no'),
        throwsA(isA<AppException>()),
      );
      final saved = await repo.reject(
        actor: admin,
        event: e,
        now: eventNow,
        reason: 'Venue conflict with exams',
        feedback: '  Try the Sports Complex  ',
      );
      expect(saved.status, EventStatus.rejected);
      expect(saved.adminFeedback, 'Try the Sports Complex');
      expect(await slots('v1', shiftDayKey(11, 5)), isEmpty);
      final stored = (await doc(FirestorePaths.event('e1')))!;
      expect(stored['rejectionReason'], 'Venue conflict with exams');
      final n = (await all(FirestorePaths.notifications)).single;
      expect(n['type'], 'eventRejected');
      expect(n['body'], contains('Venue conflict'));
    });

    test('history lists decisions from the audit trail', () async {
      await seedEvents(db, [pendingEvent('a'), pendingEvent('b')]);
      await repo.approve(actor: admin, event: pendingEvent('a'), now: eventNow);
      await repo.reject(
        actor: admin,
        event: pendingEvent('b'),
        now: eventNow,
        reason: 'Insufficient information given',
      );
      final h = await repo.fetchHistory();
      expect(h.items.map((l) => l.action).toSet(), {
        AuditAction.eventApproved,
        AuditAction.eventRejected,
      });
    });
  });

  group('change requests', () {
    test('postpone moves the date and the slot', () async {
      final e = changeEvent(
        'c1',
        PendingChangeType.postpone,
        newStart: shiftPkt(11, 7, 5),
        newEnd: shiftPkt(11, 7, 8),
      );
      await seedEvents(db, [e]);
      await seedSlot(db, slotOf(e));
      final saved = await repo.approvePostpone(
        actor: admin,
        event: e,
        now: eventNow,
      );
      expect(saved.status, EventStatus.postponed);
      expect(saved.pendingChange, isNull);
      expect(
        saved.startAt.isAtSameMomentAs(shiftPkt(11, 7, 5)),
        isTrue,
      );
      expect(await slots('v1', shiftDayKey(11, 5)), isEmpty);
      expect((await slots('v1', shiftDayKey(11, 7))).single.eventId, 'c1');
      expect(
        (await all(FirestorePaths.auditLogs)).single['action'],
        'postponeApproved',
      );
    });

    test('postpone to a venue under maintenance is refused', () async {
      final e = changeEvent(
        'c1',
        PendingChangeType.postpone,
        newStart: shiftPkt(11, 7, 5),
        newVenueId: 'v2',
      );
      await seedEvents(db, [e]);
      await expectLater(
        repo.approvePostpone(actor: admin, event: e, now: eventNow),
        throwsA(
          isA<AppException>().having(
            (x) => x.message,
            'message',
            contains('not available'),
          ),
        ),
      );
    });

    test('cancel frees the venue', () async {
      final e = changeEvent('c1', PendingChangeType.cancel);
      await seedEvents(db, [e]);
      await seedSlot(db, slotOf(e));
      final saved = await repo.approveCancel(
        actor: admin,
        event: e,
        now: eventNow,
      );
      expect(saved.status, EventStatus.cancelled);
      expect(await slots('v1', shiftDayKey(11, 5)), isEmpty);
    });

    test('decline keeps the event, clears the request', () async {
      final e = changeEvent('c1', PendingChangeType.cancel);
      await seedEvents(db, [e]);
      final saved = await repo.declineChange(
        actor: admin,
        event: e,
        reason: 'Tickets are already sold out',
      );
      expect(saved.status, EventStatus.approved);
      expect(saved.pendingChange, isNull);
      final stored = (await doc(FirestorePaths.event('c1')))!;
      expect(stored['pendingChange'], isNull);
      expect(stored['adminFeedback'], 'Tickets are already sold out');
      await expectLater(
        repo.declineChange(
          actor: admin,
          event: e,
          reason: 'Tickets are already sold out',
        ),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('review context', () {
    test('venue, organizer, live clash and category average', () async {
      final e = pendingEvent('e1');
      await seedEvents(db, [
        e,
        testEvent('a', status: EventStatus.approved),
        testEvent('b', status: EventStatus.completed),
      ]);
      await seedSlot(
        db,
        VenueSlot(
          eventId: 'x',
          title: 'Robotics Expo',
          startAt: nov5(12),
          endAt: nov5(15),
        ),
      );
      final c = await repo.loadContext(e);
      expect(c.venue?.id, 'v1');
      expect(c.organizer?.uid, 'org');
      expect(c.clash?.eventId, 'x');
      expect(c.categoryAverage, 300);
      expect(c.categorySamples, 2);
    });
  });

  test('month revenue sums live + cash of this month only', () async {
    final stats = StatsRepository(firestore: db);
    await db.doc('stats/daily_${shiftDayKey(11, 3)}').set({
      'date': shiftDayKey(11, 3),
      'revenueLive': 1000,
      'revenueCash': 500,
      'revenueSandbox': 9999,
    });
    await db.doc('stats/daily_${shiftDayKey(10, 20)}').set({
      'date': shiftDayKey(10, 20),
      'revenueLive': 700,
    });
    expect(await stats.monthRevenue(eventNow), 1500);
  });
}
