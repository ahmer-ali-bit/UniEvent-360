import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/data/services/geocoding_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';
import 'package:unievent_360/providers/map_picker_provider.dart';

void main() {
  final searches = <Uri>[];
  final geo = GeocodingService(
    client: MockClient((req) async {
      if (req.url.host != 'photon.komoot.io') {
        return http.Response(
          jsonEncode({'display_name': 'Circular Road, Bahawalpur'}),
          200,
        );
      }
      if (req.url.path == '/api/') searches.add(req.url);
      return http.Response(
        jsonEncode({
          'features': [
            {
              'properties': {
                'name': 'Shahi Cafe',
                'osm_key': 'amenity',
                'osm_value': 'cafe',
                'countrycode': 'PK',
              },
              'geometry': {
                'coordinates': [71.7601, 29.3801],
              },
            },
          ],
        }),
        200,
      );
    }),
    wait: (_) async {},
  );
  const result = PlaceResult(
    name: 'Sports Complex',
    address: 'Baghdad Road, Bahawalpur',
    point: LatLng(29.38, 71.76),
    kind: PlaceKind.park,
  );

  Future<SharedPreferences> prefs([Map<String, Object> v = const {}]) {
    SharedPreferences.setMockInitialValues(v);
    return SharedPreferences.getInstance();
  }

  test('a chosen place gives its name; moving the pin clears it', () async {
    final sp = await prefs();
    fakeAsync((async) {
      final p = MapPickerProvider(
        geocoding: geo,
        prefs: sp,
        initial: const PickedLocation(
          point: LatLng(29.37, 71.76),
          address: 'IUB',
        ),
      );
      expect(p.result.name, '');
      p.select(result);
      expect(p.result.name, 'Sports Complex');
      expect(p.result.address, 'Baghdad Road, Bahawalpur');

      p.onMove(result.point);
      async.elapse(const Duration(seconds: 2));
      expect(p.result.name, 'Sports Complex');
      expect(p.nearby.single.name, 'Shahi Cafe');

      p.onMove(const LatLng(29.39, 71.70));
      async.elapse(const Duration(seconds: 2));
      expect(p.result.name, '');
      expect(p.address, 'Circular Road, Bahawalpur');
      p.dispose();
    });
  });

  test('start loads nearby places; search is biased to the pin', () async {
    final sp = await prefs();
    searches.clear();
    fakeAsync((async) {
      final p = MapPickerProvider(geocoding: geo, prefs: sp)..start();
      expect(p.loadingNearby, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(p.loadingNearby, isFalse);
      expect(p.nearby.single.kind, PlaceKind.food);
      expect(p.address, 'Circular Road, Bahawalpur');

      p.search('shahi');
      async.elapse(const Duration(seconds: 2));
      expect(p.results.first.name, 'Shahi Cafe');
      expect(searches.single.queryParameters['lat'], '29.3790');
      p.dispose();
    });
  });

  test('pasted coordinates / map link → Dropped pin, no search', () async {
    final sp = await prefs();
    searches.clear();
    fakeAsync((async) {
      final p = MapPickerProvider(geocoding: geo, prefs: sp);
      p.search('https://maps.google.com/?q=29.39561,71.68362');
      expect(p.results.single.name, 'Dropped pin');
      expect(p.results.single.address, '29.39561, 71.68362');
      p.select(p.results.single);
      expect(p.center, const LatLng(29.39561, 71.68362));
      expect(p.result.name, '');
      async.elapse(const Duration(seconds: 2));
      expect(p.address, 'Circular Road, Bahawalpur');
      expect(searches, isEmpty);
      p.dispose();
    });
  });

  test('confirm saves recent places (newest first, max 5)', () async {
    final sp = await prefs();
    final p = MapPickerProvider(geocoding: geo, prefs: sp);
    for (var i = 0; i < 6; i++) {
      p.select(
        PlaceResult(
          name: 'Hall $i',
          address: 'Campus',
          point: LatLng(29.37 + i / 100, 71.76),
        ),
      );
      expect(p.confirm().name, 'Hall $i');
    }
    p.select(result);
    p.confirm();
    expect(p.recent.map((r) => r.name), [
      'Sports Complex',
      'Hall 5',
      'Hall 4',
      'Hall 3',
      'Hall 2',
    ]);

    final again = MapPickerProvider(geocoding: geo, prefs: sp);
    expect(again.recent.first.name, 'Sports Complex');
    expect(again.recent, hasLength(MapPickerProvider.maxRecent));
    await again.clearRecent();
    expect(again.recent, isEmpty);
    expect(sp.getString(PrefKeys.mapRecentPlaces), isNull);
    p.dispose();
    again.dispose();
  });

  test('broken saved data is ignored', () async {
    final sp = await prefs({PrefKeys.mapRecentPlaces: '{oops'});
    final p = MapPickerProvider(geocoding: geo, prefs: sp);
    expect(p.recent, isEmpty);
    p.dispose();
  });
}
