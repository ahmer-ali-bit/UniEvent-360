import 'dart:convert';

import 'package:latlong2/latlong.dart';

/// Encodes points like OSRM `geometries=polyline6`.
String encodePolyline(List<LatLng> points, {int precision = 6}) {
  final factor = precision == 6 ? 1e6 : 1e5;
  final out = StringBuffer();
  var lastLat = 0, lastLng = 0;
  void write(int v) {
    var x = v < 0 ? ~(v << 1) : v << 1;
    while (x >= 0x20) {
      out.writeCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    out.writeCharCode(x + 63);
  }

  for (final p in points) {
    final lat = (p.latitude * factor).round();
    final lng = (p.longitude * factor).round();
    write(lat - lastLat);
    write(lng - lastLng);
    lastLat = lat;
    lastLng = lng;
  }
  return out.toString();
}

/// Straight east-west test route: 5 points ~1 km apart.
List<LatLng> straightRoute({double lat = 29.38, double lng = 71.70}) => [
  for (var i = 0; i < 5; i++) LatLng(lat, lng + i * 0.0103),
];

/// OSRM JSON: depart → turn left at point 2 → arrive at the end.
String osrmJson(List<LatLng> pts, {num seconds = 600}) {
  Map<String, Object?> step(
    String type,
    LatLng at,
    String name,
    num m, {
    String? modifier,
  }) => {
    'name': name,
    'distance': m,
    'duration': 60,
    'maneuver': {
      'type': type,
      'modifier': ?modifier,
      'location': [at.longitude, at.latitude],
    },
  };
  return jsonEncode({
    'code': 'Ok',
    'routes': [
      {
        'distance': 4000,
        'duration': seconds,
        'geometry': encodePolyline(pts),
        'legs': [
          {
            'steps': [
              step('depart', pts.first, 'University Road', 2000),
              step('turn', pts[2], 'Canal Road', 2000, modifier: 'left'),
              step('arrive', pts.last, '', 0, modifier: 'right'),
            ],
          },
        ],
      },
    ],
  });
}
