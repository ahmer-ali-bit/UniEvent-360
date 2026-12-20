import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../features/maps/logic/map_logic.dart';

/// Driving distance + time from the free public OSRM server (no key).
/// Fails → offline estimate (marked "approx."). Results are cached
/// for 5 minutes per ~100 m grid cell, so the server is rarely called.
class EtaService {
  EtaService({http.Client? client, DateTime Function()? clock})
    : _client = client ?? http.Client(),
      _now = clock ?? DateTime.now;

  static const Duration timeout = Duration(seconds: 6);
  static const Duration cacheFor = Duration(minutes: 5);

  final http.Client _client;
  final DateTime Function() _now;
  final Map<String, (DateTime, TravelEstimate)> _cache = {};

  static String _cell(LatLng p) =>
      '${p.latitude.toStringAsFixed(3)},${p.longitude.toStringAsFixed(3)}';

  Future<TravelEstimate> estimate(LatLng from, LatLng to) async {
    final key = '${_cell(from)}|${_cell(to)}';
    final hit = _cache[key];
    if (hit != null && _now().difference(hit.$1) < cacheFor) return hit.$2;
    final result = await _osrm(from, to) ?? TravelEstimate.fallback(from, to);
    _cache[key] = (_now(), result);
    return result;
  }

  Future<TravelEstimate?> _osrm(LatLng from, LatLng to) async {
    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
      '?overview=false',
    );
    try {
      final res = await _client
          .get(
            uri,
            // Browsers forbid setting User-Agent.
            headers: kIsWeb ? null : {'User-Agent': MapDefaults.userAgent},
          )
          .timeout(timeout);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      if (body is! Map || body['code'] != 'Ok') return null;
      final routes = body['routes'];
      if (routes is! List || routes.isEmpty || routes.first is! Map) {
        return null;
      }
      final route = routes.first as Map;
      final meters = route['distance'], seconds = route['duration'];
      if (meters is! num || seconds is! num) return null;
      return TravelEstimate(
        distanceKm: meters / 1000,
        duration: Duration(seconds: seconds.round()),
      );
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}
