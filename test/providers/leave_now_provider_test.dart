import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/data/models/upcoming_trip.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/services/eta_service.dart';
import 'package:unievent_360/data/services/location_service.dart';
import 'package:unievent_360/data/services/reminder_log.dart';
import 'package:unievent_360/providers/leave_now_provider.dart';

import '../helpers/notification_fakes.dart';

const me = UserModel(uid: 'u1', name: 'Ahmer', email: 'a@iub.edu.pk');
const hall = LatLng(29.3779, 71.7631);

class FakeLocation extends LocationService {
  FakeLocation();

  LocationAccess value = LocationAccess.granted;
  LatLng? point = const LatLng(29.3956, 71.6836);
  int requests = 0;

  @override
  Future<LocationAccess> access({bool request = false}) async {
    if (request) requests++;
    return value;
  }

  @override
  Future<LatLng?> position() async => point;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late FakeLocalNotifications local;
  late FakeLocation location;
  late FakeAuth auth;
  late DateTime now;
  late int etaSeconds;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    local = FakeLocalNotifications();
    location = FakeLocation();
    auth = FakeAuth();
    now = DateTime(2026, 10, 20, 12);
    etaSeconds = 25 * 60;
  });

  tearDown(() => auth.dispose());

  LeaveNowProvider make() => LeaveNowProvider(
    auth: auth,
    prefs: prefs,
    eta: EtaService(
      clock: () => now,
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {'distance': 10000, 'duration': etaSeconds},
            ],
          }),
          200,
        ),
      ),
    ),
    location: location,
    local: local,
    clock: () => now,
  );

  UpcomingTrip trip(String id, DateTime start, {LatLng at = hall}) =>
      UpcomingTrip(
        eventId: id,
        title: 'Event $id',
        startAt: start,
        venueLat: at.latitude,
        venueLng: at.longitude,
      );

  test('cache keeps future trips only, soonest first', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([
      trip('late', DateTime(2026, 10, 22)),
      trip('past', DateTime(2026, 10, 19)),
      trip('soon', DateTime(2026, 10, 20, 15)),
    ]);
    expect(l.trips.map((t) => t.eventId), ['soon', 'late']);
    l.dispose();
  });

  test('schedules the alert at start − ETA − 10 min', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    expect(
      local.scheduled[LeaveNowProvider.idFor('e1')],
      DateTime(2026, 10, 20, 14, 25),
    );
    final log = ReminderLog(prefs).all().single;
    expect(log.title, 'Leave Now!');
    expect(log.body, contains('~25 min'));
    expect(log.route, '/event/e1');
    expect(local.shown, isEmpty);
    l.dispose();
  });

  test('events beyond 24 h are not planned yet', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 21, 13))]);
    expect(local.scheduled, isEmpty);
    l.dispose();
  });

  test('already late → pops up now, only once', () async {
    final l = make();
    auth.signIn(me);
    now = DateTime(2026, 10, 20, 14, 40);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    expect(local.shown, ['Leave Now!']);
    await l.reschedule();
    await l.reschedule();
    expect(local.shown, hasLength(1));
    expect(prefs.getStringList(PrefKeys.leaveNowAlerted), ['e1']);
    l.dispose();
  });

  test('a scheduled alert that already fired is not shown again', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    now = DateTime(2026, 10, 20, 14, 30); // fired at 14:25
    await l.reschedule();
    expect(local.shown, isEmpty);
    l.dispose();
  });

  test('ETA is refreshed on every reschedule', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    etaSeconds = 40 * 60;
    now = now.add(const Duration(minutes: 6)); // cache expired
    await l.reschedule();
    expect(
      local.scheduled[LeaveNowProvider.idFor('e1')],
      DateTime(2026, 10, 20, 14, 10),
    );
    l.dispose();
  });

  test('no permission → nothing, and never asks in the background', () async {
    location.value = LocationAccess.denied;
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    expect(local.scheduled, isEmpty);
    expect(location.requests, 0);
    l.dispose();
  });

  test('out of town (ETA > 3 h) → no alert', () async {
    etaSeconds = 5 * 3600;
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 23))]);
    expect(local.scheduled, isEmpty);
    expect(local.shown, isEmpty);
    l.dispose();
  });

  test('Settings switch off → cancels planned alerts', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    expect(local.scheduled, isNotEmpty);
    auth.signIn(
      me.copyWith(notificationPrefs: const NotificationPrefs(leaveNow: false)),
    );
    await l.reschedule();
    expect(local.scheduled, isEmpty);
    expect(ReminderLog(prefs).all(), isEmpty);
    l.dispose();
  });

  test('tripFor matches the event id, else the same venue', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([
      trip('e1', DateTime(2026, 10, 20, 15)),
      trip('e2', DateTime(2026, 10, 20, 18), at: const LatLng(29.40, 71.70)),
    ]);
    expect(l.tripFor(eventId: 'e2')?.eventId, 'e2');
    expect(l.tripFor(venue: const LatLng(29.3780, 71.7632))?.eventId, 'e1');
    expect(l.tripFor(venue: const LatLng(29.30, 71.60)), isNull);
    expect(l.tripFor(), isNull);
    l.dispose();
  });

  test('sign-out clears the cached tickets', () async {
    final l = make();
    auth.signIn(me);
    await l.cacheUpcomingTickets([trip('e1', DateTime(2026, 10, 20, 15))]);
    auth.fakeSignOut();
    await Future<void>.delayed(Duration.zero);
    expect(l.trips, isEmpty);
    l.dispose();
  });

  test('debug: leave-now in 1 min asks for location and plans it', () async {
    final l = make();
    auth.signIn(me);
    final msg = await l.debugLeaveNowIn1Min();
    expect(msg, contains('~1 min'));
    expect(location.requests, 1);
    expect(
      local.scheduled[LeaveNowProvider.idFor(LeaveNowProvider.debugEventId)],
      now.add(const Duration(minutes: 1)),
    );
    l.dispose();
  });
}
