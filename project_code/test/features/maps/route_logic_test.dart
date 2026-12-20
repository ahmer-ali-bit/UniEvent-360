import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/data/services/route_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';
import 'package:unievent_360/features/maps/logic/route_logic.dart';

import '../../helpers/osrm_fake.dart';

void main() {
  final pts = straightRoute();
  RoutePlan plan() =>
      RouteService.parse(jsonDecode(osrmJson(pts)), TravelMode.car)!;

  group('PolylineCodec', () {
    test('decodes the Google sample (precision 5)', () {
      final p = PolylineCodec.decode(
        '_p~iF~ps|U_ulLnnqC_mqNvxq`@',
        precision: 5,
      );
      expect(p.length, 3);
      expect(p[0].latitude, closeTo(38.5, 1e-6));
      expect(p[0].longitude, closeTo(-120.2, 1e-6));
      expect(p[2].latitude, closeTo(43.252, 1e-6));
      expect(p[2].longitude, closeTo(-126.453, 1e-6));
    });

    test('round-trips polyline6', () {
      final back = PolylineCodec.decode(encodePolyline(pts));
      expect(back.length, pts.length);
      expect(back.last.longitude, closeTo(pts.last.longitude, 1e-6));
    });
  });

  group('RouteText', () {
    test('instructions', () {
      String t(String type, String? mod, [String name = '', int? exit]) =>
          RouteText.instruction(type, mod, name, exit: exit);
      expect(t('depart', null, 'Canal Road'), 'Head out on Canal Road');
      expect(t('depart', null), 'Start your trip');
      expect(t('turn', 'left', 'Canal Road'), 'Turn left onto Canal Road');
      expect(t('end of road', 'sharp right'), 'Turn sharp right');
      expect(
        t('new name', 'slight left', 'Mall Rd'),
        'Keep slight left onto Mall Rd',
      );
      expect(t('continue', 'straight', 'Mall Rd'), 'Continue on Mall Rd');
      expect(t('turn', 'uturn'), 'Make a U-turn');
      expect(t('fork', 'slight right'), 'Keep right');
      expect(
        t('roundabout', 'right', 'University Road', 4),
        'At the roundabout, take the 4th exit onto University Road',
      );
      expect(t('exit roundabout', 'right'), 'Exit the roundabout');
      expect(t('arrive', 'right'), 'Arrive — the venue is on your right');
      expect(t('arrive', null), 'You have arrived');
    });

    test('maneuvers + ordinals', () {
      expect(RouteText.maneuverOf('turn', 'left'), Maneuver.left);
      expect(RouteText.maneuverOf('rotary', 'left'), Maneuver.roundabout);
      expect(RouteText.maneuverOf('arrive', 'left'), Maneuver.arrive);
      expect(RouteText.maneuverOf('continue', null), Maneuver.straight);
      expect(
        [1, 2, 3, 4, 11, 12, 13, 21, 22].map(RouteText.ordinal).join(' '),
        '1st 2nd 3rd 4th 11th 12th 13th 21st 22nd',
      );
    });
  });

  group('RoutePlan', () {
    test('steps snap to route points; length ≈ 4 km', () {
      final p = plan();
      expect(p.steps.map((s) => s.pointIndex), [0, 2, 4]);
      expect(p.steps[1].maneuver, Maneuver.left);
      expect(p.lengthM, closeTo(3996, 15));
      expect(p.estimate.minutes, 10);
    });

    test('pointAt + splitAt', () {
      final p = plan();
      expect(p.pointAt(-5), pts.first);
      expect(p.pointAt(99999), pts.last);
      final mid = p.pointAt(p.lengthM / 2);
      expect(mid.longitude, closeTo(pts[2].longitude, 1e-4));
      final (done, ahead) = p.splitAt(1500);
      expect(done.length, 3);
      expect(done.last, ahead.first);
      expect(ahead.last, pts.last);
      expect(p.splitAt(0).$1, isEmpty);
    });
  });

  group('NavLogic.progress', () {
    test('on route: remaining, next step, bearing east', () {
      final p = plan();
      final me = p.pointAt(500);
      final n = NavLogic.progress(p, me);
      expect(n.offRouteM, lessThan(1));
      expect(n.travelledM, closeTo(500, 2));
      expect(n.remainingM, closeTo(p.lengthM - 500, 2));
      expect(n.remaining.inSeconds, closeTo(600 * n.remainingM / p.lengthM, 1));
      expect(n.stepIndex, 1);
      expect(n.toStepM, closeTo(p.cumulativeM[2] - 500, 2));
      expect(n.bearing, closeTo(90, 1));
      expect(n.offRoute, isFalse);
      expect(n.arrived, isFalse);
    });

    test('after the turn → arrive step is next', () {
      final p = plan();
      final n = NavLogic.progress(p, p.pointAt(2500), fromSegment: 2);
      expect(n.stepIndex, 2);
    });

    test('off route > 50 m, arrived < 30 m', () {
      final p = plan();
      final off = NavLogic.progress(p, const LatLng(29.3812, 71.71));
      expect(off.offRouteM, greaterThan(NavLogic.offRouteM));
      expect(off.offRoute, isTrue);
      final end = NavLogic.progress(p, p.pointAt(p.lengthM - 10));
      expect(end.arrived, isTrue);
    });
  });

  test('NavVoiceLogic: stages + spoken lines', () {
    final p = plan();
    final turn = p.steps[1], arrive = p.steps[2];
    expect(NavVoiceLogic.stageFor(900, TravelMode.car), CueStage.none);
    expect(NavVoiceLogic.stageFor(380, TravelMode.car), CueStage.prepare);
    expect(NavVoiceLogic.stageFor(380, TravelMode.walk), CueStage.none);
    expect(NavVoiceLogic.stageFor(40, TravelMode.car), CueStage.now);
    expect(NavVoiceLogic.spokenDistance(337), '350 meters');
    expect(NavVoiceLogic.spokenDistance(10), '50 meters');
    expect(NavVoiceLogic.spokenDistance(2040), '2.0 kilometers');
    expect(
      NavVoiceLogic.ahead(turn, 337),
      'In 350 meters, turn left onto Canal Road',
    );
    expect(NavVoiceLogic.now(turn), 'Turn left onto Canal Road');
    expect(
      NavVoiceLogic.ahead(arrive, 200),
      'Your destination is in 200 meters',
    );
    expect(
      NavVoiceLogic.start(turn, 2000),
      'Starting navigation. In 2.0 kilometers, turn left onto Canal Road',
    );
    expect(NavVoiceLogic.arrived('Hall'), 'You have arrived at Hall');
  });

  test('NavFormat.meters', () {
    expect(NavFormat.meters(347), '350 m');
    expect(NavFormat.meters(1234), '1.2 km');
    expect(NavFormat.meters(12400), '12 km');
  });

  test('TravelMode + fallback + travel text', () {
    const a = LatLng(29.38, 71.70), b = LatLng(29.38, 71.75);
    final walk = TravelEstimate.fallback(
      a,
      b,
      kmh: TravelMode.walk.fallbackKmh,
    );
    final car = TravelEstimate.fallback(a, b);
    expect(walk.duration > car.duration, isTrue);
    expect(TravelMode.cycle.profile, 'routed-bike');
    expect(
      MapFormat.travel(
        const TravelEstimate(distanceKm: 1, duration: Duration(minutes: 20)),
        mode: TravelMode.walk,
      ),
      '~20 min on foot',
    );
  });
}
