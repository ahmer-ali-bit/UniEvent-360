import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/data/models/venue_model.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/data/services/location_service.dart';
import 'package:unievent_360/data/services/nav_assist.dart';
import 'package:unievent_360/data/services/route_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';
import 'package:unievent_360/features/maps/logic/route_logic.dart';
import 'package:unievent_360/providers/venue_map_provider.dart';

import '../helpers/osrm_fake.dart';

class FakeLocation extends LocationService {
  FakeLocation(this.point);

  LatLng? point;
  final StreamController<LatLng> moves = StreamController.broadcast();

  @override
  Future<LocationAccess> access({bool request = false}) async =>
      LocationAccess.granted;

  @override
  Future<LatLng?> position() async => point;

  @override
  Stream<LatLng> watch() => moves.stream;
}

class FakeAssist extends NavAssist {
  final List<String> said = [];
  bool awake = false;

  @override
  Future<void> begin() async => awake = true;

  @override
  Future<void> say(String text) async => said.add(text);

  @override
  Future<void> silence() async {}

  @override
  Future<void> end() async => awake = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final pts = straightRoute();
  late List<Uri> calls;
  late DateTime now;
  late FakeLocation gps;
  late FakeAssist assist;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    now = DateTime(2026, 10, 20, 10);
    gps = FakeLocation(pts.first);
    assist = FakeAssist();
  });

  Future<VenueMapProvider> make({
    Future<VenueModel?> Function()? source,
  }) async => VenueMapProvider(
    venueId: DemoVenues.auditoriumId,
    repository: VenueRepository(),
    routes: RouteService(
      client: MockClient((req) async {
        calls.add(req.url);
        return http.Response(osrmJson(pts), 200);
      }),
    ),
    prefs: await SharedPreferences.getInstance(),
    location: gps,
    assist: assist,
    source: source,
    clock: () => now,
  );

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test('load → routes for car first, then cycle + walk', () async {
    final p = await make();
    await p.load();
    expect(p.me, pts.first);
    expect(calls.map((u) => u.pathSegments.first), [
      'routed-car',
      'routed-bike',
      'routed-foot',
    ]);
    expect(p.route!.mode, TravelMode.car);
    expect(p.estimate!.approximate, isFalse);
    expect(p.driveEta, const Duration(minutes: 10));
    expect(p.canNavigate, isTrue);
    p.setMode(TravelMode.walk);
    expect(p.route!.mode, TravelMode.walk);
    expect(calls.length, 3); // cached
    p.dispose();
  });

  test('event place: the organizer pin is the destination (#3)', () async {
    const pin = VenueModel(
      id: '',
      name: 'Hotel One Banquet Hall',
      address: 'Model Town A',
      lat: 29.40,
      lng: 71.68,
    );
    final p = await make(source: () async => pin);
    await p.load();
    expect(p.venue?.name, 'Hotel One Banquet Hall');
    expect(p.venuePoint, const LatLng(29.40, 71.68));
    expect(p.route, isNotNull);
    p.dispose();

    final none = await make(source: () async => null);
    await none.load();
    expect(none.venue, isNull);
    expect(calls.length, 3);
    none.dispose();
  });

  test('far venue → only car is offered', () async {
    gps.point = const LatLng(31.5204, 74.3587); // Lahore
    final p = await make();
    await p.load();
    expect(p.modeAvailable(TravelMode.car), isTrue);
    expect(p.modeAvailable(TravelMode.walk), isFalse);
    p.setMode(TravelMode.walk);
    expect(p.mode, TravelMode.car);
    expect(calls.length, 1);
    p.dispose();
  });

  test('navigation: progress, next step, arrival time, arrive', () async {
    final p = await make();
    await p.load();
    p.startNavigation();
    expect(p.navigating, isTrue);
    expect(p.canNavigate, isFalse);
    expect(p.currentStep!.maneuver, Maneuver.left);
    gps.moves.add(p.route!.pointAt(1500));
    await flush();
    expect(p.progress!.travelledM, closeTo(1500, 3));
    expect(p.progress!.stepIndex, 1);
    expect(p.thenStep!.maneuver, Maneuver.arrive);
    expect(p.arrivalAt, now.add(p.progress!.remaining));
    gps.moves.add(p.route!.pointAt(p.route!.lengthM - 5));
    await flush();
    expect(p.arrived, isTrue);
    expect(gps.moves.hasListener, isFalse);
    p.stopNavigation();
    expect((p.navigating, p.progress), (false, null));
    p.dispose();
  });

  test('wrong turn → one reroute per 15 s', () async {
    final p = await make();
    await p.load();
    p.startNavigation();
    const off = LatLng(29.3812, 71.71);
    gps.moves.add(off);
    await flush();
    await flush();
    expect(calls.length, 4);
    expect(p.rerouting, isFalse);
    gps.moves.add(const LatLng(29.3815, 71.711));
    await flush();
    expect(calls.length, 4);
    now = now.add(const Duration(seconds: 16));
    gps.moves.add(const LatLng(29.3820, 71.712));
    await flush();
    await flush();
    expect(calls.length, 5);
    p.dispose();
  });

  test('voice: start, 400 m, at the turn, arrival; screen on/off', () async {
    final p = await make();
    await p.load();
    p.startNavigation();
    expect(assist.awake, isTrue);
    expect(
      assist.said.single,
      startsWith('Starting navigation. In 2.0 kilometers'),
    );
    Future<void> at(double m) async {
      gps.moves.add(p.route!.pointAt(m));
      await flush();
    }

    await at(1000); // far → silent
    await at(p.route!.cumulativeM[2] - 350);
    await at(p.route!.cumulativeM[2] - 300); // same stage → once
    await at(p.route!.cumulativeM[2] - 20);
    await at(p.route!.lengthM - 5);
    expect(assist.said.skip(1), [
      'In 350 meters, turn left onto Canal Road',
      'Turn left onto Canal Road',
      'You have arrived at IUB Main Auditorium',
    ]);
    p.stopNavigation();
    expect(assist.awake, isFalse);
    p.dispose();
  });

  test('mute is saved and silences cues', () async {
    final p = await make();
    await p.load();
    await p.toggleVoice();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(PrefKeys.navVoice), isFalse);
    p.startNavigation();
    expect(assist.said, isEmpty);
    expect(assist.awake, isTrue);
    p.dispose();
  });

  test('debug simulate drives to the venue', () async {
    final p = await make();
    await p.load();
    fakeAsync((async) {
      p.startNavigation();
      p.debugSimulate();
      expect(p.simulating, isTrue);
      async.elapse(const Duration(minutes: 2));
      expect(p.arrived, isTrue);
      expect(p.simulating, isFalse);
    });
    p.dispose();
  });
}
