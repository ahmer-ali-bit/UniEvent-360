import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../features/maps/logic/map_logic.dart';
import '../../features/maps/logic/route_logic.dart';

/// Road routes (line + turn-by-turn steps) from the free FOSSGIS OSRM
/// servers — car, bicycle and foot, no API key. Cached for 5 minutes per
/// ~100 m start cell so mode switches and re-opens cost nothing.
class RouteService {
  RouteService({http.Client? client, DateTime Function()? clock})
    : _client = client ?? http.Client(),
      _now = clock ?? DateTime.now;

  static const String baseUrl = 'https://routing.openstreetmap.de';
  static const Duration timeout = Duration(seconds: 10);
  static const Duration cacheFor = Duration(minutes: 5);

  final http.Client _client;
  final DateTime Function() _now;
  final Map<String, (DateTime, RoutePlan)> _cache = {};

  static String _cell(LatLng p) =>
      '${p.latitude.toStringAsFixed(3)},${p.longitude.toStringAsFixed(3)}';

  /// Null when offline / no road connects the two points.
  Future<RoutePlan?> route(LatLng from, LatLng to, TravelMode mode) async {
    final key = '${mode.name}|${_cell(from)}|${_cell(to)}';
    final hit = _cache[key];
    if (hit != null && _now().difference(hit.$1) < cacheFor) return hit.$2;
    final uri = Uri.parse(
      '$baseUrl/${mode.profile}/route/v1/driving/'
      '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
      '?overview=full&geometries=polyline6&steps=true',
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
      final plan = parse(jsonDecode(res.body), mode);
      if (plan != null) _cache[key] = (_now(), plan);
      return plan;
    } catch (_) {
      return null;
    }
  }

  /// OSRM JSON → [RoutePlan] (null when malformed).
  static RoutePlan? parse(Object? body, TravelMode mode) {
    if (body is! Map || body['code'] != 'Ok') return null;
    final routes = body['routes'];
    if (routes is! List || routes.isEmpty || routes.first is! Map) return null;
    final route = routes.first as Map;
    final meters = route['distance'], seconds = route['duration'];
    final geometry = route['geometry'];
    if (meters is! num || seconds is! num || geometry is! String) return null;
    final points = PolylineCodec.decode(geometry);
    if (points.length < 2) return null;

    final steps = <RouteStep>[];
    var searchFrom = 0;
    final legs = route['legs'];
    for (final leg in legs is List ? legs : const []) {
      final raw = leg is Map ? leg['steps'] : null;
      for (final s in raw is List ? raw : const []) {
        if (s is! Map || s['maneuver'] is! Map) continue;
        final m = s['maneuver'] as Map;
        final loc = m['location'];
        if (loc is! List || loc.length < 2) continue;
        final at = LatLng(
          (loc[1] as num).toDouble(),
          (loc[0] as num).toDouble(),
        );
        final type = '${m['type'] ?? ''}';
        final modifier = m['modifier'] as String?;
        final exit = m['exit'];
        final name = '${s['name'] ?? ''}';
        final index = _nearestIndex(points, at, searchFrom);
        searchFrom = index;
        steps.add(
          RouteStep(
            instruction: RouteText.instruction(
              type,
              modifier,
              name,
              exit: exit is num ? exit.toInt() : null,
            ),
            maneuver: RouteText.maneuverOf(type, modifier),
            distanceM: (s['distance'] as num? ?? 0).toDouble(),
            location: at,
            pointIndex: index,
          ),
        );
      }
    }
    if (steps.isEmpty) return null;
    return RoutePlan(
      mode: mode,
      points: points,
      distanceM: meters.toDouble(),
      duration: Duration(seconds: seconds.round()),
      steps: steps,
    );
  }

  /// Steps come in order → search forward only.
  static int _nearestIndex(List<LatLng> pts, LatLng p, int from) {
    var best = double.infinity, index = from;
    for (var i = from; i < pts.length; i++) {
      final d =
          (pts[i].latitude - p.latitude).abs() +
          (pts[i].longitude - p.longitude).abs();
      if (d < best) {
        best = d;
        index = i;
      }
    }
    return index;
  }

  void dispose() => _client.close();
}
