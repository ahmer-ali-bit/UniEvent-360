import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/services/geocoding_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';

Map<String, Object> feature(
  String name,
  double lat,
  double lng, {
  String key = 'amenity',
  String value = 'cafe',
  String country = 'PK',
  String street = 'University Road',
}) => {
  'type': 'Feature',
  'properties': {
    'name': name,
    'osm_key': key,
    'osm_value': value,
    'street': street,
    'city': 'Bahawalpur',
    'countrycode': country,
  },
  'geometry': {
    'type': 'Point',
    'coordinates': [lng, lat],
  },
};

String collection(List<Map<String, Object>> f) =>
    jsonEncode({'type': 'FeatureCollection', 'features': f});

void main() {
  late DateTime now;
  late List<Duration> waits;
  late List<Uri> uris;

  setUp(() {
    now = DateTime(2026, 10, 20, 10);
    waits = [];
    uris = [];
  });

  GeocodingService make(http.Response Function(Uri) reply) => GeocodingService(
    clock: () => now,
    wait: (d) async {
      waits.add(d);
      now = now.add(d);
    },
    client: MockClient((req) async {
      uris.add(req.url);
      return reply(req.url);
    }),
  );

  bool isPhoton(Uri u) => u.host == 'photon.komoot.io';

  final nominatimBody = jsonEncode([
    {
      'lat': '29.3771',
      'lon': '71.7570',
      'name': 'Main Cafe',
      'category': 'amenity',
      'type': 'cafe',
      'display_name': 'Main Cafe, Bahawalpur',
      'address': {'amenity': 'Main Cafe', 'city': 'Bahawalpur'},
    },
    {'lat': 'bad', 'lon': '71'},
    {
      'lat': '29.39',
      'lon': '71.68',
      'name': '',
      'category': 'highway',
      'type': 'primary',
      'display_name': 'Farid Gate, Bahawalpur, Punjab',
      'address': <String, dynamic>{},
    },
  ]);

  final photonBody = collection([
    feature('main cafe', 29.37738, 71.75709),
    feature('Black Box Cafe', 29.3951, 71.6637, value: 'fast_food'),
    feature('Cafe Abroad', 51.5, -0.1, country: 'GB'),
    feature('', 29.38, 71.76),
  ]);

  test('search merges Photon + Nominatim, dedupes, Pakistan only', () async {
    final g = make(
      (u) => http.Response(isPhoton(u) ? photonBody : nominatimBody, 200),
    );
    final r = await g.search('  cafe ');
    expect(r.map((e) => e.name), ['main cafe', 'Black Box Cafe', 'Farid Gate']);
    expect(r.first.kind, PlaceKind.food);
    expect(r.first.address, 'University Road, Bahawalpur');
    expect(r.first.point, const LatLng(29.37738, 71.75709));
    expect(r.last.kind, PlaceKind.other);

    final photon = uris.firstWhere(isPhoton).queryParameters;
    expect(photon['q'], 'cafe');
    expect(photon['lang'], 'en');
    expect(photon['bbox'], '71.4647,29.0790,72.0647,29.6790');
    final nom = uris.firstWhere((u) => !isPhoton(u)).queryParameters;
    expect(nom['countrycodes'], 'pk');
    expect(nom['viewbox'], '71.4647,29.6790,72.0647,29.0790');
  });

  test('IUB quick picks come first and work when offline APIs fail', () async {
    final g = make(
      (u) => isPhoton(u)
          ? http.Response('down', 500)
          : http.Response(jsonEncode([]), 200),
    );
    final r = await g.search('ucet');
    expect(r.first.name, 'UCET (Engineering)');
    expect(r.first.kind, PlaceKind.campus);
  });

  test('short queries never hit the network', () async {
    final g = make((_) => http.Response('[]', 200));
    expect(await g.search('ab'), isEmpty);
    expect(uris, isEmpty);
  });

  test(
    'Nominatim max 1 request per second (Photon is not throttled)',
    () async {
      final g = make(
        (u) => http.Response(isPhoton(u) ? collection([]) : '[]', 200),
      );
      await g.search('first');
      now = now.add(const Duration(milliseconds: 300));
      await g.search('second');
      expect(waits, [const Duration(milliseconds: 700)]);
      now = now.add(const Duration(seconds: 2));
      await g.search('third');
      expect(waits, hasLength(1));
    },
  );

  test('both services down → friendly AppException', () async {
    final g = make((_) => http.Response('down', 500));
    expect(
      () => g.search('jamia masjid'),
      throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'geocode-failed'),
      ),
    );
  });

  test('nearby skips roads + duplicates, nearest first', () async {
    const here = LatLng(29.3956, 71.6836);
    final g = make(
      (_) => http.Response(
        collection([
          feature('Allied Bank', 29.3939, 71.6830, value: 'bank'),
          feature('Farid Gate', 29.3956, 71.6835, key: 'highway'),
          feature('MCB Bank', 29.3967, 71.6834, value: 'bank'),
          feature('MCB Bank', 29.3968, 71.6835, value: 'atm'),
          feature('Board Rd', 29.3952, 71.6823, key: 'landuse'),
        ]),
        200,
      ),
    );
    final r = await g.nearby(here);
    expect(r.map((e) => e.name), ['MCB Bank', 'Allied Bank']);
    expect(r.first.kind, PlaceKind.bank);
    final q = uris.single.queryParameters;
    expect(uris.single.path, '/reverse');
    expect(q['radius'], '0.3');

    final down = make((_) => http.Response('', 503));
    expect(await down.nearby(here), isEmpty);
  });

  test('reverse returns a short address, null on errors', () async {
    final ok = make(
      (_) => http.Response(
        jsonEncode({
          'display_name': 'x',
          'address': {
            'amenity': 'The Islamia University of Bahawalpur',
            'road': 'Chistian-Bahawalpur Road',
          },
        }),
        200,
      ),
    );
    expect(
      await ok.reverse(const LatLng(29.379, 71.7647)),
      'The Islamia University of Bahawalpur, Chistian-Bahawalpur Road',
    );
    expect(uris.single.queryParameters['lat'], '29.379000');

    final notFound = make(
      (_) => http.Response(jsonEncode({'error': 'Unable to geocode'}), 200),
    );
    expect(await notFound.reverse(const LatLng(0, 0)), isNull);
    final down = make((_) => http.Response('', 503));
    expect(await down.reverse(const LatLng(0, 0)), isNull);
  });
}
