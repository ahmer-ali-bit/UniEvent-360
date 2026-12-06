import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/data/services/eta_service.dart';

const from = LatLng(29.3956, 71.6836);
const to = LatLng(29.3779, 71.7631);

String osrm({num meters = 10774, num seconds = 980}) => jsonEncode({
  'code': 'Ok',
  'routes': [
    {'distance': meters, 'duration': seconds},
  ],
});

void main() {
  late DateTime now;
  late int calls;
  late Uri lastUri;

  setUp(() {
    now = DateTime(2026, 10, 20, 10);
    calls = 0;
  });

  EtaService make(http.Response Function() reply) => EtaService(
    clock: () => now,
    client: MockClient((req) async {
      calls++;
      lastUri = req.url;
      return reply();
    }),
  );

  test('uses the OSRM route (lng,lat order)', () async {
    final eta = make(() => http.Response(osrm(), 200));
    final e = await eta.estimate(from, to);
    expect(e.distanceKm, closeTo(10.774, 1e-9));
    expect(e.duration, const Duration(seconds: 980));
    expect(e.approximate, isFalse);
    expect(lastUri.host, 'router.project-osrm.org');
    expect(lastUri.path, '/route/v1/driving/71.6836,29.3956;71.7631,29.3779');
    expect(lastUri.queryParameters['overview'], 'false');
  });

  test('caches for 5 minutes per ~100 m cell', () async {
    final eta = make(() => http.Response(osrm(), 200));
    await eta.estimate(from, to);
    await eta.estimate(const LatLng(29.39561, 71.68362), to); // same cell
    expect(calls, 1);
    now = now.add(const Duration(minutes: 5));
    await eta.estimate(from, to);
    expect(calls, 2);
  });

  test('server error → approximate fallback', () async {
    final eta = make(() => http.Response('busy', 503));
    final e = await eta.estimate(from, to);
    expect(e.approximate, isTrue);
    expect(e.distanceKm, greaterThan(7));
  });

  test('no route / bad JSON → fallback', () async {
    for (final body in [
      jsonEncode({'code': 'NoRoute', 'routes': []}),
      'not json',
      jsonEncode({'code': 'Ok', 'routes': []}),
      jsonEncode({
        'code': 'Ok',
        'routes': [
          {'distance': 'x'},
        ],
      }),
    ]) {
      final eta = make(() => http.Response(body, 200));
      expect((await eta.estimate(from, to)).approximate, isTrue);
    }
  });

  test('network failure → fallback', () async {
    final eta = EtaService(
      clock: () => now,
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect((await eta.estimate(from, to)).approximate, isTrue);
  });
}
