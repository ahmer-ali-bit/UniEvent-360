import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../core/errors/app_exception.dart';
import '../../features/maps/logic/map_logic.dart';

/// Free place search — no key, no billing:
/// • Photon (komoot): typo-tolerant, finds small shops, cafes, rooms.
/// • Nominatim (OSM): addresses + reverse lookup (max 1 request/second).
/// Both are asked together and merged; IUB quick picks come first.
class GeocodingService {
  GeocodingService({
    http.Client? client,
    DateTime Function()? clock,
    Future<void> Function(Duration)? wait,
  }) : _client = client ?? http.Client(),
       _now = clock ?? DateTime.now,
       _wait = wait ?? Future<void>.delayed;

  static const Duration minGap = Duration(seconds: 1);
  static const Duration timeout = Duration(seconds: 8);
  static const int minQueryLength = 3;
  static const int maxResults = 8;

  /// Half-size (degrees ≈ 33 km) of the local search box around the map.
  static const double localSpan = 0.3;

  /// Nearby places radius (km).
  static const double nearbyRadiusKm = 0.3;

  final http.Client _client;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;
  DateTime? _last;

  Map<String, String>? get _headers =>
      kIsWeb ? null : {'User-Agent': MapDefaults.userAgent};

  Future<void> _throttle() async {
    final last = _last;
    if (last != null) {
      final gap = minGap - _now().difference(last);
      if (gap > Duration.zero) await _wait(gap);
    }
    _last = _now();
  }

  Future<dynamic> _fetch(Uri uri) async {
    final res = await _client.get(uri, headers: _headers).timeout(timeout);
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    return jsonDecode(res.body);
  }

  Future<dynamic> _nominatim(String path, Map<String, String> query) async {
    await _throttle();
    return _fetch(
      Uri.https('nominatim.openstreetmap.org', path, {
        'format': 'jsonv2',
        'accept-language': 'en',
        'addressdetails': '1',
        ...query,
      }),
    );
  }

  Future<dynamic> _photon(String path, Map<String, String> query) =>
      _fetch(Uri.https('photon.komoot.io', path, {'lang': 'en', ...query}));

  /// Places matching [query], nearest area to [near] first.
  Future<List<PlaceResult>> search(
    String query, {
    LatLng near = MapDefaults.iubCampus,
  }) async {
    final q = query.trim();
    if (q.length < minQueryLength) return const [];
    final both = await Future.wait([
      _photonSearch(q, near),
      _nominatimSearch(q, near),
    ]);
    final photon = both[0], nominatim = both[1];
    if (photon == null && nominatim == null) {
      throw const AppException(
        'geocode-failed',
        'Search is not available right now. Check your internet.',
      );
    }
    final merged = <PlaceResult>[];
    for (final r in [...CampusPlaces.match(q), ...?photon, ...?nominatim]) {
      if (merged.length == maxResults) break;
      if (!merged.any(r.sameAs)) merged.add(r);
    }
    return merged;
  }

  Future<List<PlaceResult>?> _photonSearch(String q, LatLng near) async {
    try {
      final body = await _photon('/api/', {
        'q': q,
        'limit': '$maxResults',
        'lat': near.latitude.toStringAsFixed(4),
        'lon': near.longitude.toStringAsFixed(4),
        'bbox': [
          near.longitude - localSpan,
          near.latitude - localSpan,
          near.longitude + localSpan,
          near.latitude + localSpan,
        ].map((v) => v.toStringAsFixed(4)).join(','),
      });
      return _features(body);
    } catch (_) {
      return null;
    }
  }

  Future<List<PlaceResult>?> _nominatimSearch(String q, LatLng near) async {
    try {
      final body = await _nominatim('/search', {
        'q': q,
        'limit': '6',
        'countrycodes': 'pk',
        'viewbox': [
          near.longitude - localSpan,
          near.latitude + localSpan,
          near.longitude + localSpan,
          near.latitude - localSpan,
        ].map((v) => v.toStringAsFixed(4)).join(','),
      });
      if (body is! List) return const [];
      return [
        for (final m in body.whereType<Map>())
          if (_point(m) case final point?)
            PlaceResult(
              name: _name(m),
              address: shortAddress(_address(m), m['display_name']),
              point: point,
              kind: PlaceKind.fromOsm('${m['category']}', '${m['type']}'),
            ),
      ];
    } catch (_) {
      return null;
    }
  }

  /// Named places around [p] (shops, cafes, offices…), nearest first.
  /// Empty on errors.
  Future<List<PlaceResult>> nearby(LatLng p) async {
    try {
      final body = await _photon('/reverse', {
        'lat': p.latitude.toStringAsFixed(6),
        'lon': p.longitude.toStringAsFixed(6),
        'radius': '$nearbyRadiusKm',
        'limit': '15',
      });
      final out = <PlaceResult>[];
      for (final r in _features(body, skipRoads: true)) {
        if (!out.any((o) => o.name == r.name)) out.add(r);
      }
      double d(PlaceResult r) => GeoMath.haversineKm(p, r.point);
      out.sort((a, b) => d(a).compareTo(d(b)));
      return out.take(maxResults).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Short address of a point, or null if it can't be found.
  Future<String?> reverse(LatLng p) async {
    try {
      final body = await _nominatim('/reverse', {
        'lat': p.latitude.toStringAsFixed(6),
        'lon': p.longitude.toStringAsFixed(6),
        'zoom': '18',
      });
      if (body is! Map || body['error'] != null) return null;
      final a = shortAddress(_address(body), body['display_name']);
      return a.isEmpty ? null : a;
    } catch (_) {
      return null;
    }
  }

  /// Photon GeoJSON → Pakistan places with a name.
  static List<PlaceResult> _features(Object? body, {bool skipRoads = false}) {
    if (body is! Map || body['features'] is! List) return const [];
    final out = <PlaceResult>[];
    for (final f in (body['features'] as List).whereType<Map>()) {
      final pr = f['properties'], geo = f['geometry'];
      if (pr is! Map || geo is! Map) continue;
      final c = geo['coordinates'];
      final name = '${pr['name'] ?? ''}'.trim();
      final key = '${pr['osm_key'] ?? ''}';
      if (c is! List || c.length < 2 || c[0] is! num || c[1] is! num) {
        continue;
      }
      if (name.isEmpty || pr['countrycode'] != 'PK') continue;
      if (skipRoads && const {'highway', 'landuse', 'boundary'}.contains(key)) {
        continue;
      }
      final parts = <String>[];
      for (final k in ['street', 'district', 'locality', 'city', 'county']) {
        final v = '${pr[k] ?? ''}'.trim();
        if (v.isNotEmpty && v != name && !parts.contains(v)) parts.add(v);
        if (parts.length == 3) break;
      }
      out.add(
        PlaceResult(
          name: name,
          address: parts.join(', '),
          point: LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
          kind: PlaceKind.fromOsm(key, '${pr['osm_value'] ?? ''}'),
        ),
      );
    }
    return out;
  }

  static LatLng? _point(Map m) {
    final lat = double.tryParse('${m['lat']}');
    final lon = double.tryParse('${m['lon']}');
    return lat == null || lon == null ? null : LatLng(lat, lon);
  }

  static Map<String, dynamic> _address(Map m) => m['address'] is Map
      ? Map<String, dynamic>.from(m['address'] as Map)
      : const {};

  static String _name(Map m) {
    final n = m['name'];
    if (n is String && n.trim().isNotEmpty) return n.trim();
    return shortAddress(_address(m), m['display_name']).split(',').first;
  }

  /// "Place, Road, Area, City" from Nominatim address parts.
  static String shortAddress(Map<String, dynamic> a, Object? displayName) {
    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = a[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return null;
    }

    final parts = <String>[];
    for (final v in [
      pick(['amenity', 'building', 'office', 'shop', 'tourism', 'leisure']),
      pick(['road', 'pedestrian', 'footway']),
      pick(['neighbourhood', 'suburb', 'quarter', 'hamlet']),
      pick(['city', 'town', 'village', 'county']),
    ]) {
      if (v != null && !parts.contains(v)) parts.add(v);
    }
    if (parts.isNotEmpty) return parts.join(', ');
    if (displayName is! String) return '';
    return displayName.split(',').take(3).map((s) => s.trim()).join(', ');
  }

  void dispose() => _client.close();
}
