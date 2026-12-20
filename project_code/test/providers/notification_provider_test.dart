import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/notification_repository.dart';
import 'package:unievent_360/data/services/reminder_log.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/notification_provider.dart';

import '../helpers/notification_fakes.dart';

const me = UserModel(uid: 'u1', name: 'Ahmer', email: 'a@iub.edu.pk');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(FakeFirebaseFirestore.new);

  late SharedPreferences prefs;
  late FakeFirebaseFirestore db;
  late NotificationRepository repo;
  late FakeLocalNotifications local;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = FakeFirebaseFirestore();
    repo = NotificationRepository(firestore: db);
    local = FakeLocalNotifications();
    now = DateTime(2026, 10, 18, 10);
  });

  NotificationProvider make(AuthProvider auth, {bool firestore = true}) =>
      NotificationProvider(
        auth: auth,
        prefs: prefs,
        repository: firestore ? repo : null,
        local: local,
        clock: () => now,
      );

  Future<void> seed(int count, {String uid = 'u1'}) async {
    for (var i = 0; i < count; i++) {
      await db.collection(FirestorePaths.notifications).add({
        'userId': uid,
        'title': 'Old $i',
        'body': 'B',
        'type': 'general',
        'category': 'system',
        'route': null,
        'data': <String, dynamic>{},
        'isRead': false,
        'createdAt': Timestamp.fromDate(DateTime(2026, 10, 1, 0, i)),
        'createdBy': 'x',
      });
    }
  }

  /// Runs [body] in fake time with a signed-in real user.
  void withUser(
    void Function(FakeAsync a, FakeAuth auth, NotificationProvider n) body, {
    UserModel user = me,
  }) {
    fakeAsync((a) {
      final auth = FakeAuth();
      final n = make(auth);
      auth.signIn(user);
      a.flushMicrotasks();
      a.elapse(const Duration(milliseconds: 50));
      body(a, auth, n);
      n.dispose();
      auth.dispose();
      a.flushTimers();
    });
  }

  group('demo (debug role preview)', () {
    test('sample items, mark all read, swipe + undo, clear', () {
      fakeAsync((a) {
        final auth = AuthProvider(minSplash: Duration.zero)
          ..debugSignInAs(UserRole.student);
        final n = make(auth, firestore: false);
        a.flushMicrotasks();
        expect(n.isDemo, isTrue);
        expect(n.items, hasLength(6));
        expect(n.unreadCount, 3);
        expect(n.items.first.title, 'Leave Now!'); // newest first

        n.markAllRead();
        a.flushMicrotasks();
        expect(n.unreadCount, 0);

        final first = n.items.first;
        n.remove(first);
        expect(n.items, hasLength(5));
        n.undoRemove(first.id);
        expect(n.items, hasLength(6));

        n.remove(first);
        a.elapse(NotificationProvider.undoWindow);
        n.undoRemove(first.id); // too late
        expect(n.items, hasLength(5));

        n.debugSendTestNotification();
        expect(n.items.first.title, 'Test notification');

        n.clearAll();
        a.flushMicrotasks();
        expect(n.items, isEmpty);
        n.dispose();
        auth.dispose();
        a.flushTimers();
      });
    });
  });

  group('Firestore path', () {
    test('first snapshot never pops up; new ones pop up once', () {
      fakeAsync((a) {
        seed(2);
        a.flushMicrotasks();
        final auth = FakeAuth();
        final n = make(auth);
        auth.signIn(me);
        a.elapse(const Duration(milliseconds: 50));
        expect(n.isDemo, isFalse);
        expect(n.items, hasLength(2));
        expect(local.shown, isEmpty);
        expect(prefs.getInt(PrefKeys.notifLastSeen('u1')), isNotNull);

        repo.create(
          userId: 'u1',
          title: 'Booking Confirmed',
          body: 'Ready',
          type: 'bookingConfirmed',
          category: NotificationCategory.bookings,
          createdBy: 'org',
        );
        a.elapse(const Duration(milliseconds: 50));
        expect(n.items, hasLength(3));
        expect(n.unreadCount, 3);
        expect(local.shown, ['Booking Confirmed']);

        n.markRead(n.items.firstWhere((x) => x.title == 'Old 0'));
        a.elapse(const Duration(milliseconds: 50));
        expect(local.shown, hasLength(1)); // no duplicate popup
        n.dispose();
        auth.dispose();
        a.flushTimers();
      });
    });

    test('Settings switch off → listed but no popup', () {
      withUser((a, auth, n) {
        repo.create(
          userId: 'u1',
          title: 'Booking Confirmed',
          body: 'Ready',
          type: 'bookingConfirmed',
          category: NotificationCategory.bookings,
          createdBy: 'org',
        );
        a.elapse(const Duration(milliseconds: 50));
        expect(n.items, hasLength(1));
        expect(local.shown, isEmpty);
      }, user: me.copyWithPrefs(bookingUpdates: false));
    });

    test('markRead / markAllRead / delete reach Firestore', () async {
      await seed(3);
      withUser((a, auth, n) {
        expect(n.unreadCount, 3);
        n.markRead(n.items.first);
        a.elapse(const Duration(milliseconds: 50));
        expect(n.unreadCount, 2);

        n.markAllRead();
        a.elapse(const Duration(milliseconds: 50));
        expect(n.unreadCount, 0);

        n.remove(n.items.first);
        expect(n.items, hasLength(2));
        a.elapse(NotificationProvider.undoWindow);
        a.elapse(const Duration(milliseconds: 50));
        db.collection(FirestorePaths.notifications).get().then((s) {
          expect(s.docs, hasLength(2));
          expect(s.docs.every((d) => d['isRead'] == true), isTrue);
        });
        a.flushMicrotasks();
      });
    });

    test('30 live + load more pages of 20', () async {
      await seed(45);
      withUser((a, auth, n) {
        expect(n.items, hasLength(30));
        expect(n.hasMore, isTrue);
        n.loadMore();
        a.elapse(const Duration(milliseconds: 50));
        expect(n.items, hasLength(45));
        expect(n.hasMore, isFalse);
      });
    });

    test('sign-out stops everything and cancels reminders', () async {
      await seed(2);
      withUser((a, auth, n) {
        expect(n.items, hasLength(2));
        auth.fakeSignOut();
        a.flushMicrotasks();
        expect(n.items, isEmpty);
        expect(local.cancelledAll, isTrue);
      });
    });
  });

  group('taps', () {
    test('safe routes are opened, others ignored', () {
      withUser((a, auth, n) {
        final routes = <String>[];
        n.routeRequests.listen(routes.add);
        local.tap('/ticket/t1');
        local.tap('https://evil.com');
        a.flushMicrotasks();
        expect(routes, ['/ticket/t1']);
      });
    });

    test('launch tap before sign-in opens after sign-in', () {
      fakeAsync((a) {
        local.launchRoute = '/event/e1';
        final auth = FakeAuth();
        final n = make(auth);
        final routes = <String>[];
        n.routeRequests.listen(routes.add);
        a.flushMicrotasks();
        expect(routes, isEmpty);
        auth.signIn(me);
        a.elapse(const Duration(milliseconds: 50));
        expect(routes, ['/event/e1']);
        n.dispose();
        auth.dispose();
        a.flushTimers();
      });
    });
  });

  group('reminders', () {
    test('24 h + 1 h scheduled, listed after they fire', () {
      withUser((a, auth, n) {
        n.scheduleEventReminders(
          eventId: 'e1',
          eventTitle: 'Code Fest',
          start: now.add(const Duration(days: 2)),
        );
        a.flushMicrotasks();
        expect(local.scheduled, hasLength(2));
        expect(n.items, isEmpty); // not fired yet

        now = now.add(const Duration(days: 1, minutes: 1));
        expect(n.items.single.body, 'Code Fest starts tomorrow');
        expect(n.items.single.id, startsWith(ReminderLog.idPrefix));
        expect(n.unreadCount, 1);

        n.markRead(n.items.single);
        a.flushMicrotasks();
        expect(n.unreadCount, 0);

        n.cancelEventReminders('e1');
        a.flushMicrotasks();
        expect(local.cancelled, hasLength(2));
        expect(n.items, isEmpty);
      });
    });

    test('Event Reminders switch off → nothing scheduled', () {
      withUser((a, auth, n) {
        n.scheduleEventReminders(
          eventId: 'e1',
          eventTitle: 'Code Fest',
          start: now.add(const Duration(days: 2)),
        );
        a.flushMicrotasks();
        expect(local.scheduled, isEmpty);
      }, user: me.copyWithPrefs(eventReminders: false));
    });

    test('starts in 30 min → nothing scheduled', () {
      withUser((a, auth, n) {
        n.scheduleEventReminders(
          eventId: 'e1',
          eventTitle: 'Code Fest',
          start: now.add(const Duration(minutes: 30)),
        );
        a.flushMicrotasks();
        expect(local.scheduled, isEmpty);
      });
    });
  });

  group('permission', () {
    test('asked once; Allow grants', () {
      withUser((a, auth, n) {
        expect(n.permissionGranted, isFalse);
        bool? ask;
        n.shouldAskPermission().then((v) => ask = v);
        a.flushMicrotasks();
        expect(ask, isTrue);

        n.requestPermission();
        a.flushMicrotasks();
        expect(n.permissionGranted, isTrue);
        expect(prefs.getBool(PrefKeys.notifPermissionAsked), isTrue);

        local.granted = false;
        n.shouldAskPermission().then((v) => ask = v);
        a.flushMicrotasks();
        expect(ask, isFalse); // never nags again
      });
    });

    test('Web / tests (service not ready) → never asks', () {
      local.ready = false;
      withUser((a, auth, n) {
        bool? ask;
        n.shouldAskPermission().then((v) => ask = v);
        a.flushMicrotasks();
        expect(ask, isFalse);
        expect(n.permissionGranted, isNull);
      });
    });
  });
}

extension on UserModel {
  UserModel copyWithPrefs({
    bool eventReminders = true,
    bool bookingUpdates = true,
  }) => UserModel(
    uid: uid,
    name: name,
    email: email,
    notificationPrefs: NotificationPrefs(
      eventReminders: eventReminders,
      bookingUpdates: bookingUpdates,
    ),
  );
}
