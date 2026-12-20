import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/venue_slot.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/lifecycle_repository.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/features/lifecycle/logic/lifecycle_logic.dart';
import 'package:unievent_360/providers/cancel_request_provider.dart';
import 'package:unievent_360/providers/event_form_provider.dart'
    show ClashStatus;
import 'package:unievent_360/providers/event_lifecycle_provider.dart';
import 'package:unievent_360/providers/postpone_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/test_clock.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/lifecycle_fakes.dart';
import '../helpers/notification_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late LifecycleRepository repo;

  Future<void> idle([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  FakeAuth signedIn() => FakeAuth()..signIn(approvalOrganizer);

  group('PostponeProvider', () {
    PostponeProvider make({LifecycleRepository? repository}) {
      final p = PostponeProvider(
        auth: signedIn(),
        events: EventRepository(firestore: db),
        venues: VenueRepository(firestore: db),
        repository: repository ?? repo,
        eventId: 'ai',
        clock: () => discoNow,
        clashDelay: Duration.zero,
      );
      addTearDown(p.dispose);
      return p;
    }

    setUp(() async {
      db = await seedLifecycle();
      repo = lifecycleRepo(db);
    });

    test('starts from the current schedule; bookable venues only', () async {
      final p = make();
      await p.load();
      expect(p.event?.id, 'ai');
      expect(p.start, nov(5, 15));
      expect(p.end, nov(5, 18));
      expect(p.venueId, 'v1');
      expect(p.venues.map((v) => v.id), unorderedEquals(['v1', 'v4', 'v5']));
      expect((p.touched, p.changed), (false, false));
      expect(p.scheduleError, 'Pick a new date, time or venue');
      expect(p.canSubmit, isFalse);
    });

    test('other organizers see nothing', () async {
      final p = PostponeProvider(
        auth: FakeAuth()..signIn(approvalAdmin),
        events: EventRepository(firestore: db),
        venues: VenueRepository(firestore: db),
        repository: repo,
        eventId: 'ai',
        clock: () => discoNow,
      );
      addTearDown(p.dispose);
      await p.load();
      expect(p.event, isNull);
      expect(p.loaded, isTrue);
    });

    test('new date + reason → free slot → request sent', () async {
      final p = make();
      await p.load();
      p.setDay(DateUtilsX.toPkt(nov(7)));
      expect((p.touched, p.changed), (true, true));
      expect(p.clash, ClashStatus.checking);
      await idle();
      expect(p.clash, ClashStatus.free);
      expect(p.start, nov(7, 15));
      expect(p.reasonError, isNotNull);
      p.setReason('Heavy rain is expected');
      expect(p.canSubmit, isTrue);
      expect(await p.submit(), isTrue);
      expect(p.event?.pendingChange?.type, PendingChangeType.postpone);
      expect(p.block, contains('already waiting'));
      expect(p.canSubmit, isFalse);
    });

    test('a booked venue slot blocks the submit', () async {
      await db.doc(FirestorePaths.venueSchedule('v1', shiftDayKey(11, 7))).set({
        'venueId': 'v1',
        'dayKey': shiftDayKey(11, 7),
        'slots': [
          VenueSlot(
            eventId: 'other',
            title: 'Robotics Expo',
            startAt: nov(7, 14),
            endAt: nov(7, 16),
          ).toMap(),
        ],
      });
      final p = make();
      await p.load();
      p
        ..setDay(DateUtilsX.toPkt(nov(7)))
        ..setReason('Heavy rain is expected');
      await idle();
      expect(p.clash, ClashStatus.clash);
      expect(p.clashSlot?.title, 'Robotics Expo');
      expect(p.canSubmit, isFalse);
      p.setTimes(17 * 60, 20 * 60);
      await idle();
      expect(p.clash, ClashStatus.free);
      expect(p.canSubmit, isTrue);
    });

    test('venue too small and bad times are errors', () async {
      final p = make();
      await p.load();
      p.setVenue('v4');
      expect(p.venueName, 'Seminar Hall');
      expect(p.capacityError, contains('holds 100'));
      p
        ..setVenue('v5')
        ..setDay(DateUtilsX.toPkt(nov(2)));
      expect(p.capacityError, isNull);
      expect(p.scheduleError, isNotNull);
      expect(p.clash, ClashStatus.idle);
    });

    test('without a repository nothing is sent', () async {
      final p = PostponeProvider(
        auth: signedIn(),
        events: EventRepository(firestore: db),
        venues: VenueRepository(firestore: db),
        repository: null,
        eventId: 'ai',
        clock: () => discoNow,
        clashDelay: Duration.zero,
      );
      addTearDown(p.dispose);
      await p.load();
      p
        ..setVenue('v5')
        ..setReason('Heavy rain is expected');
      await idle();
      expect(p.canSubmit, isFalse);
      expect(await p.submit(), isFalse);
    });
  });

  group('CancelRequestProvider', () {
    setUp(() async {
      db = await seedLifecycle(verifying: true);
      repo = lifecycleRepo(db);
    });

    CancelRequestProvider make() {
      final p = CancelRequestProvider(
        auth: signedIn(),
        events: EventRepository(firestore: db),
        repository: repo,
        eventId: 'ai',
        clock: () => discoNow,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('loads the event + impact; needs reason and CANCEL', () async {
      final p = make();
      await p.load();
      await idle();
      expect(p.event?.id, 'ai');
      expect((p.impact?.bookings, p.impact?.pending), (1, 1));
      expect(p.reasonError, 'Choose a reason');
      p.setReason('Venue Issue');
      expect(p.reasonError, isNull);
      expect(p.canSubmit, isFalse);
      p.setTyped('cancel');
      expect(p.confirmed, isFalse);
      p.setTyped('CANCEL');
      expect(p.canSubmit, isTrue);
      expect(await p.submit(), isTrue);
      expect(p.event?.pendingChange?.type, PendingChangeType.cancel);
      expect(p.block, isNotNull);
    });

    test('Other needs notes', () async {
      final p = make();
      await p.load();
      p
        ..setReason(LifecycleLogic.otherReason)
        ..setTyped('CANCEL');
      expect(p.canSubmit, isFalse);
      p.setNotes('The department changed the plan');
      expect(p.canSubmit, isTrue);
    });
  });

  group('EventLifecycleProvider', () {
    test('check counts open refunds; refundAll reports progress', () async {
      db = await seedLifecycle(
        event: lifeEvent(status: EventStatus.cancelled),
        verifying: true,
      );
      final p = EventLifecycleProvider(
        auth: FakeAuth()..signIn(approvalAdmin),
        repository: lifecycleRepo(db),
      );
      addTearDown(p.dispose);
      final e = lifeEvent(status: EventStatus.cancelled);
      await p.check(e);
      expect(p.remaining, 2);
      final seen = <int>[];
      p.addListener(() => seen.add(p.run?.handled ?? -1));
      final run = await p.refundAll(e);
      expect((run?.done, run?.failed), (2, 0));
      expect(p.remaining, 0);
      expect(p.running, isFalse);
      expect(seen, containsAllInOrder([0, 1, 2]));
    });

    test('check ignores live events; complete after the end', () async {
      db = await seedLifecycle();
      final p = EventLifecycleProvider(
        auth: signedIn(),
        repository: lifecycleRepo(db, now: nov(5, 19)),
      );
      addTearDown(p.dispose);
      await p.check(lifeEvent());
      expect(p.remaining, isNull);
      final saved = await p.complete(lifeEvent());
      expect(saved?.status, EventStatus.completed);
      expect(p.completing, isFalse);
    });

    test('unavailable without a repository', () async {
      final p = EventLifecycleProvider(auth: signedIn(), repository: null);
      addTearDown(p.dispose);
      expect(p.isAvailable, isFalse);
      expect(
        await p.refundAll(lifeEvent(status: EventStatus.cancelled)),
        isNull,
      );
      expect(await p.complete(lifeEvent()), isNull);
    });
  });
}
