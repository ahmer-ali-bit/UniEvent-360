import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/bookmarks/logic/saved_logic.dart';
import 'package:unievent_360/features/notifications/logic/notification_logic.dart';
import 'package:unievent_360/providers/bookmark_provider.dart';
import 'package:unievent_360/providers/discovery_provider.dart';
import 'package:unievent_360/providers/notification_provider.dart';
import 'package:unievent_360/providers/saved_events_provider.dart';

import '../helpers/bookmark_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late FakeLocalNotifications local;
  late DateTime now;
  late FakeAuth auth;
  late NotificationProvider notes;

  final e1 = disco('e1', title: 'AI Summit', start: nov(9, 14));
  final e2 = disco('e2', title: 'Code Fest', start: nov(3, 15));
  final savedId = NotificationLogic.stableId('e1|saved');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    local = FakeLocalNotifications();
    now = discoNow;
    auth = FakeAuth()..signIn(student());
    notes = NotificationProvider(
      auth: auth,
      prefs: prefs,
      local: local,
      clock: () => now,
    );
  });

  tearDown(() {
    notes.dispose();
    auth.dispose();
  });

  BookmarkProvider make(FakeBookmarkRepository repo) => BookmarkProvider(
    auth: auth,
    repository: repo,
    notifications: notes,
    clock: () => now,
  );

  group('BookmarkProvider', () {
    test('one listener → ids; first load brings reminders back', () async {
      final repo = FakeBookmarkRepository(initial: [bookmarkOf(e1)]);
      final b = make(repo);
      expect(b.loaded, isFalse);
      await pumpEventQueue();
      expect(b.loaded, isTrue);
      expect(b.isSaved('e1'), isTrue);
      expect(b.isSaved('e2'), isFalse);
      expect(b.bookmarkedIds, {'e1'});
      // 24 h before 9 Nov 14:00 PKT.
      expect(local.scheduled[savedId], nov(8, 14));
      b.dispose();
    });

    test('save is optimistic, then written with a reminder', () async {
      final repo = FakeBookmarkRepository()..gate = Completer();
      final b = make(repo);
      await pumpEventQueue();
      final f = b.toggle(e1);
      expect(b.isSaved('e1'), isTrue); // at once
      repo.gate!.complete();
      expect(await f, isTrue);
      await pumpEventQueue();
      expect(repo.adds, 1);
      expect(b.isSaved('e1'), isTrue);
      expect(local.scheduled[savedId], nov(8, 14));
      b.dispose();
    });

    test('failed write rolls back and throws', () async {
      final repo = FakeBookmarkRepository()
        ..failNext = const AppException('permission-denied', 'No access.');
      final b = make(repo);
      await pumpEventQueue();
      await expectLater(b.toggle(e1), throwsA(isA<AppException>()));
      expect(b.isSaved('e1'), isFalse);
      expect(local.scheduled, isEmpty);
      b.dispose();
    });

    test('double tap within 500 ms is ignored', () async {
      final repo = FakeBookmarkRepository();
      final b = make(repo);
      await pumpEventQueue();
      expect(await b.toggle(e1), isTrue);
      await pumpEventQueue();
      expect(await b.toggle(e1), isTrue); // ignored → still saved
      expect(repo.removes, 0);
      // The debounce measures REAL elapsed time (not the injected clock), so
      // the test waits it out instead of moving `now`.
      await Future<void>.delayed(const Duration(milliseconds: 550));
      expect(await b.toggle(e1), isFalse);
      await pumpEventQueue();
      expect(repo.removes, 1);
      expect(b.isSaved('e1'), isFalse);
      expect(local.cancelled, contains(savedId));
      b.dispose();
    });

    test('ended events and a full list cannot be saved', () async {
      final full = FakeBookmarkRepository(
        initial: [for (var i = 0; i < 100; i++) bookmarkOf(disco('x$i'))],
      );
      final b = make(full);
      await pumpEventQueue();
      await expectLater(
        b.toggle(e1),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('up to 100'),
          ),
        ),
      );
      await expectLater(
        b.toggle(disco('old', start: nov(1), end: nov(1, 12))),
        throwsA(isA<AppException>()),
      );
      b.dispose();
    });

    test('remove() for a gone event; sign-out clears', () async {
      final repo = FakeBookmarkRepository(initial: [bookmarkOf(e1)]);
      final b = make(repo);
      await pumpEventQueue();
      await b.remove('e1');
      await pumpEventQueue();
      expect(b.bookmarks, isEmpty);
      expect(repo.removes, 1);
      auth.fakeSignOut();
      expect(b.loaded, isTrue);
      expect(b.bookmarkedIds, isEmpty);
      await expectLater(b.toggle(e1), throwsA(isA<AppException>()));
      b.dispose();
    });

    test('cancelled saved event → its reminder goes', () async {
      final repo = FakeBookmarkRepository(initial: [bookmarkOf(e1)]);
      final b = make(repo);
      await pumpEventQueue();
      expect(local.scheduled, contains(savedId));
      await b.syncReminder(e1.copyWith(status: EventStatus.cancelled));
      expect(local.scheduled, isNot(contains(savedId)));
      b.dispose();
    });
  });

  group('NotificationProvider — saved reminders', () {
    test('switch off → nothing; a booking reminder is not doubled', () async {
      auth.signIn(
        student().copyWith(
          notificationPrefs: const NotificationPrefs(eventReminders: false),
        ),
      );
      expect(notes.canRemind, isFalse);
      expect(
        await notes.scheduleSavedReminder(
          eventId: 'e1',
          eventTitle: 'AI Summit',
          start: nov(9, 14),
        ),
        isNull,
      );
      auth.signIn(student());
      await notes.scheduleEventReminders(
        eventId: 'e1',
        eventTitle: 'AI Summit',
        start: nov(9, 14),
      );
      final before = local.scheduled.length;
      expect(
        await notes.scheduleSavedReminder(
          eventId: 'e1',
          eventTitle: 'AI Summit',
          start: nov(9, 14),
        ),
        nov(8, 14),
      );
      expect(local.scheduled.length, before);
      expect(local.scheduled, isNot(contains(savedId)));
    });

    test('booking replaces the saved reminder; < 24 h → none', () async {
      await notes.scheduleSavedReminder(
        eventId: 'e1',
        eventTitle: 'AI Summit',
        start: nov(9, 14),
      );
      expect(local.scheduled, contains(savedId));
      await notes.scheduleEventReminders(
        eventId: 'e1',
        eventTitle: 'AI Summit',
        start: nov(9, 14),
      );
      expect(local.scheduled, isNot(contains(savedId)));
      expect(
        await notes.scheduleSavedReminder(
          eventId: 'e2',
          eventTitle: 'Code Fest',
          start: nov(3, 15),
        ),
        isNull,
      );
    });
  });

  group('SavedEventsProvider', () {
    BookingModel confirmed(String eventId) => BookingModel(
      id: '${eventId}_stu',
      bookingCode: 'UE-1',
      holderName: 'Ahmer',
      eventId: eventId,
      eventTitle: 'X',
      eventStartAt: nov(9),
      tierId: 'general',
      tierName: 'General',
      createdAt: discoNow,
      status: BookingStatus.confirmed,
    );

    test('Home cache first, then reads only what is missing', () async {
      final old = disco(
        'old',
        title: 'Old Fest',
        start: nov(1),
        end: nov(1, 12),
      );
      final later = disco('e3', title: 'Hackathon', start: nov(20));
      final repo = FakeBookmarkRepository(
        initial: [
          bookmarkOf(e1, ago: const Duration(hours: 3)),
          bookmarkOf(e2, ago: const Duration(hours: 2)),
          bookmarkOf(old, ago: const Duration(hours: 1)),
          bookmarkOf(later),
          bookmarkOf(disco('gone')),
        ],
        events: {'old': old, 'e3': later},
        bookings: {'e2': confirmed('e2')},
      );
      final disc = FakeDiscoveryRepository()..emit([e1, e2]);
      final discovery = DiscoveryProvider(
        auth: auth,
        repository: disc,
        clock: () => now,
      );
      final b = make(repo);
      final s = SavedEventsProvider(
        auth: auth,
        bookmarks: b,
        discovery: discovery,
        repository: repo,
        clock: () => now,
      )..start();
      expect(s.loading, isTrue);
      await pumpEventQueue();
      expect(s.loading, isFalse);
      expect(repo.fetchedEvents, unorderedEquals(['old', 'e3', 'gone']));
      expect(repo.fetchedBookings, unorderedEquals(['e1', 'e2', 'e3']));

      // An ended event is un-saved on load; unavailable events remain in Past.
      expect(repo.removes, 1);
      expect(s.total, 4);
      expect(s.items.map((i) => i.id), ['e2', 'e1', 'e3']); // soonest
      expect(s.past.map((i) => i.id), ['gone']);
      expect(s.items.first.booking!.isConfirmed, isTrue);
      expect(s.countOf(SavedFilter.today), 1);
      expect(s.countOf(SavedFilter.week), 1);
      expect(s.countOf(SavedFilter.upcoming), 2);

      s.setFilter(SavedFilter.upcoming);
      expect(s.items.map((i) => i.id), ['e1', 'e3']);
      s.setFilter(SavedFilter.all);
      s.setSort(SavedSort.recent);
      expect(s.items.map((i) => i.id), ['e3', 'e2', 'e1']);
      expect(s.pastOpen, isFalse);
      s.togglePast();
      expect(s.pastOpen, isTrue);

      // Refresh reads again; un-saving hides the card at once.
      await s.refresh();
      expect(repo.fetchedEvents.length, 5);
      unawaited(b.toggle(e1));
      expect(s.items.map((i) => i.id), isNot(contains('e1')));
      await pumpEventQueue();
      expect(s.total, 3);

      s.dispose();
      b.dispose();
      discovery.dispose();
    });

    testWidgets('upcoming saved event is removed when it ends', (tester) async {
      final endAt = now.add(const Duration(seconds: 5));
      final expiring = disco(
        'expiring',
        start: now.add(const Duration(seconds: 1)),
        end: endAt,
      );
      final repo = FakeBookmarkRepository(
        initial: [bookmarkOf(expiring)],
        events: {'expiring': expiring},
      );
      final discovery = DiscoveryProvider(auth: auth, clock: () => now);
      final b = make(repo);
      final s = SavedEventsProvider(
        auth: auth,
        bookmarks: b,
        discovery: discovery,
        repository: repo,
        clock: () => now,
      )..start();

      // Widget tests run in FakeAsync; pump frames instead of awaiting real
      // timers through pumpEventQueue so the five-second expiry is deterministic.
      await tester.pump();
      await tester.pump();
      expect(s.items.map((i) => i.id), ['expiring']);
      expect(repo.removes, 0);

      now = endAt;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      await tester.pump();
      expect(repo.removes, 1);
      expect(s.total, 0);

      s.dispose();
      b.dispose();
      discovery.dispose();
    });

    test('postponed since saving → reminder moves to the new date', () async {
      final moved = e1.copyWith(startAt: nov(12, 14), endAt: nov(12, 16));
      final repo = FakeBookmarkRepository(
        initial: [bookmarkOf(e1)],
        events: {'e1': moved},
      );
      final discovery = DiscoveryProvider(auth: auth, clock: () => now);
      final b = make(repo);
      final s = SavedEventsProvider(
        auth: auth,
        bookmarks: b,
        discovery: discovery,
        repository: repo,
        clock: () => now,
      )..start();
      await pumpEventQueue();
      expect(local.scheduled[savedId], nov(11, 14));
      s.dispose();
      b.dispose();
      discovery.dispose();
    });
  });
}
