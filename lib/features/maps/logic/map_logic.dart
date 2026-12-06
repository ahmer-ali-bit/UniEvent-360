import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Map setup — 100% free: OpenStreetMap + Esri imagery tiles, no API key.
abstract final class MapDefaults {
  /// IUB Baghdad-ul-Jadeed Campus, Bahawalpur (OSM "The Islamia
  /// University of Bahawalpur").
  static const LatLng iubCampus = LatLng(29.3790, 71.7647);

  static const double venueZoom = 16.5;
  static const double pickerZoom = 16;
  static const double minZoom = 4;
  static const double maxZoom = 20;

  /// Sent to OSM / OSRM / Nominatim (their usage policies need it).
  static const String userAgent = 'pk.edu.iub.unievent360';

  static const String streetTiles =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String satelliteTiles =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
  static const String satelliteLabels =
      'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}';
  static const String satelliteRoads =
      'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}';
}

/// What a place is (icon + colour on the map).
enum PlaceKind {
  campus,
  education,
  worship,
  food,
  health,
  shop,
  stay,
  park,
  bank,
  transport,
  office,
  coordinates,
  other;

  static PlaceKind parse(String? v) =>
      values.firstWhere((k) => k.name == v, orElse: () => other);

  /// From OSM tags (Photon osm_key/osm_value, Nominatim category/type).
  static PlaceKind fromOsm(String key, String value) => switch (value) {
    'university' || 'college' => campus,
    'school' ||
    'kindergarten' ||
    'library' ||
    'educational_institution' ||
    'training' => education,
    'place_of_worship' || 'mosque' => worship,
    'cafe' ||
    'restaurant' ||
    'fast_food' ||
    'food_court' ||
    'ice_cream' ||
    'bakery' => food,
    'hospital' || 'clinic' || 'doctors' || 'pharmacy' || 'dentist' => health,
    'hotel' || 'guest_house' || 'hostel' || 'motel' => stay,
    'park' ||
    'garden' ||
    'stadium' ||
    'sports_centre' ||
    'pitch' ||
    'playground' => park,
    'bank' || 'atm' => bank,
    'bus_station' ||
    'bus_stop' ||
    'station' ||
    'fuel' ||
    'parking' ||
    'taxi' => transport,
    _ => switch (key) {
      'shop' => shop,
      'office' || 'government' => office,
      _ => other,
    },
  };
}

/// One place (search result, nearby place, recent place).
class PlaceResult {
  const PlaceResult({
    required this.name,
    required this.address,
    required this.point,
    this.kind = PlaceKind.other,
  });

  final String name;
  final String address;
  final LatLng point;
  final PlaceKind kind;

  Map<String, Object> toJson() => {
    'n': name,
    'a': address,
    'lat': point.latitude,
    'lng': point.longitude,
    'k': kind.name,
  };

  static PlaceResult? fromJson(Object? j) {
    if (j is! Map) return null;
    final lat = j['lat'], lng = j['lng'], n = j['n'];
    if (lat is! num || lng is! num || n is! String) return null;
    return PlaceResult(
      name: n,
      address: j['a'] is String ? j['a'] as String : '',
      point: LatLng(lat.toDouble(), lng.toDouble()),
      kind: PlaceKind.parse(j['k'] as String?),
    );
  }

  /// Same spot (≤ 15 m) or same name within 150 m.
  bool sameAs(PlaceResult o) {
    final m = GeoMath.haversineKm(point, o.point) * 1000;
    return m <= 15 ||
        (m <= 150 && name.trim().toLowerCase() == o.name.trim().toLowerCase());
  }
}

/// IUB quick picks — work offline and appear first in search.
abstract final class CampusPlaces {
  static const List<PlaceResult> all = [
    PlaceResult(
      name: 'IUB Baghdad-ul-Jadeed Campus',
      address: 'Main campus, Hasilpur Road, Bahawalpur',
      point: LatLng(29.3790280, 71.7647072),
      kind: PlaceKind.campus,
    ),
    PlaceResult(
      name: 'IUB Abbasia Campus',
      address: 'University Chowk, Bahawalpur',
      point: LatLng(29.3982985, 71.6910248),
      kind: PlaceKind.campus,
    ),
    PlaceResult(
      name: 'UCET (Engineering)',
      address: 'Baghdad-ul-Jadeed Campus',
      point: LatLng(29.3757726, 71.7604940),
      kind: PlaceKind.campus,
    ),
    PlaceResult(
      name: 'Sir Sadiq Muhammad Khan Library',
      address: 'Baghdad-ul-Jadeed Campus',
      point: LatLng(29.3793277, 71.7593921),
      kind: PlaceKind.education,
    ),
  ];

  /// Every typed word must appear in the name or address.
  static List<PlaceResult> match(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return const [];
    return [
      for (final p in all)
        if (words.every('iub ${p.name} ${p.address}'.toLowerCase().contains)) p,
    ];
  }
}

/// Coordinates typed or pasted (also from a Google / OSM map link).
abstract final class GeoParse {
  static final RegExp _pair = RegExp(
    r'(-?\d{1,2}\.\d{3,})\s*,\s*(-?\d{1,3}\.\d{3,})',
  );

  static LatLng? coordinates(String text) {
    final m = _pair.firstMatch(text);
    if (m == null) return null;
    final lat = double.parse(m.group(1)!);
    final lng = double.parse(m.group(2)!);
    if (lat.abs() > 90 || lng.abs() > 180) return null;
    return LatLng(lat, lng);
  }

  static String format(LatLng p) =>
      '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
}

abstract final class GeoMath {
  static const double earthRadiusKm = 6371.0088;

  /// Straight-line distance in km.
  static double haversineKm(LatLng a, LatLng b) {
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(b.latitude - a.latitude);
    final dLng = rad(b.longitude - a.longitude);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(a.latitude)) *
            math.cos(rad(b.latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * earthRadiusKm * math.asin(math.min(1, math.sqrt(h)));
  }
}

/// Road distance + driving time.
class TravelEstimate {
  const TravelEstimate({
    required this.distanceKm,
    required this.duration,
    this.approximate = false,
  });

  /// Offline estimate: straight line × 1.3 road factor at [kmh]
  /// (25 km/h city driving by default).
  factory TravelEstimate.fallback(
    LatLng from,
    LatLng to, {
    double kmh = citySpeedKmh,
  }) {
    final km = GeoMath.haversineKm(from, to) * roadFactor;
    return TravelEstimate(
      distanceKm: km,
      duration: Duration(seconds: (km / kmh * 3600).round()),
      approximate: true,
    );
  }

  static const double roadFactor = 1.3;
  static const double citySpeedKmh = 25;

  final double distanceKm;
  final Duration duration;

  /// True when OSRM was not reachable (shown as "approx.").
  final bool approximate;

  int get minutes => math.max(1, (duration.inSeconds / 60).round());
}

/// How the user travels. Routes come from the free FOSSGIS OSRM servers
/// (car / bicycle / foot profiles, no key).
enum TravelMode {
  car('Car', 'by car', 'routed-car', TravelEstimate.citySpeedKmh),
  cycle('Cycle', 'by cycle', 'routed-bike', 12),
  walk('Walk', 'on foot', 'routed-foot', 4.5);

  const TravelMode(this.label, this.verb, this.profile, this.fallbackKmh);

  final String label;
  final String verb;
  final String profile;

  /// Speed for the offline estimate.
  final double fallbackKmh;
}

/// Leave Now (FR040) decisions.
abstract final class LeaveNowLogic {
  /// Extra time to find the hall and a seat.
  static const Duration buffer = Duration(minutes: 10);

  /// Banner shows when the event starts within this window.
  static const Duration bannerWindow = Duration(hours: 3);

  /// Longer trips = user is out of town → no alert.
  static const Duration maxTravel = Duration(hours: 3);

  /// Only events in the next 24 h get a leave-now alert scheduled.
  static const Duration planningHorizon = Duration(hours: 24);

  static DateTime leaveAt(DateTime startAt, Duration eta) =>
      startAt.subtract(eta + buffer);

  static bool shouldAlert({
    required DateTime now,
    required DateTime startAt,
    required Duration eta,
    required bool alreadyAlerted,
  }) =>
      !alreadyAlerted &&
      eta <= maxTravel &&
      !now.isBefore(leaveAt(startAt, eta)) &&
      now.isBefore(startAt);

  static bool inBannerWindow(DateTime now, DateTime startAt) =>
      now.isBefore(startAt) && startAt.difference(now) <= bannerWindow;
}

abstract final class MapFormat {
  static String duration(Duration d) {
    final m = math.max(1, (d.inSeconds / 60).round());
    if (m < 60) return '$m min';
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? '$h hr' : '$h hr $r min';
  }

  static String distance(double km) => '${compact(km)} away';

  static String compact(double km) {
    if (km < 1) return '${(km * 1000).round()} m';
    if (km >= 100) return '${km.round()} km';
    return '${km.toStringAsFixed(1)} km';
  }

  static String travel(TravelEstimate e, {TravelMode mode = TravelMode.car}) =>
      '~${duration(e.duration)} ${mode.verb}'
      '${e.approximate ? ' (approx.)' : ''}';

  static String startsIn(Duration d) =>
      d.inMinutes < 1 ? 'Event starting now' : 'Event in ${duration(d)}';
}

/// Deep links — directions open in the Google Maps / Apple Maps app.
abstract final class MapLinks {
  static String _ll(LatLng p) =>
      '${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';

  static Uri googleDirections(LatLng to) => Uri.https(
    'www.google.com',
    '/maps/dir/',
    {'api': '1', 'destination': _ll(to), 'travelmode': 'driving'},
  );

  static Uri googleMapsIos(LatLng to) =>
      Uri.parse('comgooglemaps://?daddr=${_ll(to)}&directionsmode=driving');

  static Uri appleMaps(LatLng to) =>
      Uri.https('maps.apple.com', '/', {'daddr': _ll(to), 'dirflg': 'd'});

  /// Tried in order until one opens.
  static List<Uri> directionCandidates(LatLng to, {required bool ios}) => ios
      ? [googleMapsIos(to), appleMaps(to), googleDirections(to)]
      : [googleDirections(to)];

  static Uri place(LatLng p) => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': _ll(p),
  });

  static String shareText(String name, LatLng p, {String address = ''}) => [
    '📍 $name',
    if (address.trim().isNotEmpty) address.trim(),
    place(p).toString(),
  ].join('\n');

  static Uri tel(String phone) =>
      Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));

  static final Uri osmCopyright = Uri.https(
    'www.openstreetmap.org',
    '/copyright',
  );
}

/// Base map look. Saved on the device.
enum MapStyle {
  street,
  satellite;

  static MapStyle parse(String? v) => v == satellite.name ? satellite : street;

  MapStyle get toggled => this == street ? satellite : street;
}
