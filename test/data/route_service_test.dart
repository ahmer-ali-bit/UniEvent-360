import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/data/services/route_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';

import '../helpers/osrm_fake.dart';

void main() {
  final pts = straightRoute();
  const to = LatLng(29.38, 71.7412);
  late DateTime now;
  late List<Uri> calls;

  setUp(() {
    now = DateTime(2026, 10, 20, 10);
    calls = [];
  });

  RouteService make(http.Response Function() reply) => RouteService(
    clock: () => now,
    client: MockClient((req) async {
      calls.add(req.url);
      return reply();
    }),
  );

  test('builds the FOSSGIS URL per mode and parses steps', () async {
    final s = make(() => http.Response(osrmJson(pts), 200));
    final plan = await s.route(pts.first, to, TravelMode.walk);
    expect(plan, isNotNull);
    expect(plan!.mode, TravelMode.walk);
    expect(plan.points.length, 5);
    expect(plan.steps.map((e) => e.instruction), [
      'Head out on University Road',
      'Turn left onto Canal Road',
      'Arrive — the venue is on your right',
    ]);
    final u = calls.single;
    expect(u.host, 'routing.openstreetmap.de');
    expect(u.path, startsWith('/routed-foot/route/v1/driving/71.7,29.38;'));
    expect(u.queryParameters['geometries'], 'polyline6');
    expect(u.queryParameters['steps'], 'true');
  });

  test('caches 5 min per mode', () async {
    final s = make(() => http.Response(osrmJson(pts), 200));
    await s.route(pts.first, to, TravelMode.car);
    await s.route(pts.first, to, TravelMode.car);
    await s.route(pts.first, to, TravelMode.cycle);
    expect(calls.length, 2);
    now = now.add(const Duration(minutes: 6));
    await s.route(pts.first, to, TravelMode.car);
    expect(calls.length, 3);
  });

  test('errors / bad JSON → null (not cached)', () async {
    var body = '{"code":"NoRoute"}';
    final s = make(() => http.Response(body, 200));
    expect(await s.route(pts.first, to, TravelMode.car), isNull);
    body = 'oops';
    expect(await s.route(pts.first, to, TravelMode.car), isNull);
    final down = make(() => http.Response('', 503));
    expect(await down.route(pts.first, to, TravelMode.car), isNull);
    expect(
      RouteService.parse({'code': 'Ok', 'routes': []}, TravelMode.car),
      isNull,
    );
    expect(calls.length, 3);
  });
}
