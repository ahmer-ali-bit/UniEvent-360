import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'map_logic.dart';

/// Decodes an encoded polyline (OSRM `geometries=polyline6`).
abstract final class PolylineCodec {
  static List<LatLng> decode(String encoded, {int precision = 6}) {
    final factor = math.pow(10, precision).toDouble();
    final points = <LatLng>[];
    var index = 0, lat = 0, lng = 0;
    int next() {
      var result = 0, shift = 0, b = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20 && index < encoded.length);
      return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
    }

    while (index < encoded.length) {
      lat += next();
      if (index >= encoded.length) break;
      lng += next();
      points.add(LatLng(lat / factor, lng / factor));
    }
    return points;
  }
}

/// Turn arrow shown for a step.
enum Maneuver {
  depart,
  straight,
  slightLeft,
  left,
  sharpLeft,
  slightRight,
  right,
  sharpRight,
  uturn,
  roundabout,
  arrive,
}

/// One instruction of a route ("Turn left onto Canal Road").
class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.maneuver,
    required this.distanceM,
    required this.location,
    required this.pointIndex,
  });

  final String instruction;
  final Maneuver maneuver;

  /// Length of this step (until the next maneuver).
  final double distanceM;
  final LatLng location;

  /// Index of [location] inside [RoutePlan.points].
  final int pointIndex;
}

/// A full road route from the user to the venue.
class RoutePlan {
  RoutePlan({
    required this.mode,
    required this.points,
    required this.distanceM,
    required this.duration,
    required this.steps,
  }) : cumulativeM = _cumulative(points);

  final TravelMode mode;
  final List<LatLng> points;
  final double distanceM;
  final Duration duration;
  final List<RouteStep> steps;

  /// Distance along [points] up to each point.
  final List<double> cumulativeM;

  double get lengthM => cumulativeM.last;

  TravelEstimate get estimate =>
      TravelEstimate(distanceKm: distanceM / 1000, duration: duration);

  static List<double> _cumulative(List<LatLng> pts) {
    final out = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      out.add(out.last + NavLogic.metersBetween(pts[i - 1], pts[i]));
    }
    return out;
  }

  /// The point [meters] along the route (clamped to both ends).
  LatLng pointAt(double meters) {
    if (meters <= 0) return points.first;
    if (meters >= lengthM) return points.last;
    var i = 1;
    while (cumulativeM[i] < meters) {
      i++;
    }
    final a = points[i - 1], b = points[i];
    final seg = cumulativeM[i] - cumulativeM[i - 1];
    final t = seg == 0 ? 0.0 : (meters - cumulativeM[i - 1]) / seg;
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  /// Route split at [meters]: (already driven, still ahead).
  (List<LatLng>, List<LatLng>) splitAt(double meters) {
    if (meters <= 0) return (const [], points);
    final cut = pointAt(meters);
    var i = 1;
    while (i < points.length && cumulativeM[i] <= meters) {
      i++;
    }
    return ([...points.take(i), cut], [cut, ...points.skip(i)]);
  }
}

/// English text for OSRM maneuvers.
abstract final class RouteText {
  static Maneuver maneuverOf(String type, String? modifier) {
    switch (type) {
      case 'depart':
        return Maneuver.depart;
      case 'arrive':
        return Maneuver.arrive;
      case 'roundabout' ||
          'rotary' ||
          'roundabout turn' ||
          'exit roundabout' ||
          'exit rotary':
        return Maneuver.roundabout;
    }
    return switch (modifier) {
      'slight left' => Maneuver.slightLeft,
      'left' => Maneuver.left,
      'sharp left' => Maneuver.sharpLeft,
      'slight right' => Maneuver.slightRight,
      'right' => Maneuver.right,
      'sharp right' => Maneuver.sharpRight,
      'uturn' => Maneuver.uturn,
      _ => Maneuver.straight,
    };
  }

  static String ordinal(int n) {
    if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
    return switch (n % 10) {
      1 => '${n}st',
      2 => '${n}nd',
      3 => '${n}rd',
      _ => '${n}th',
    };
  }

  static String instruction(
    String type,
    String? modifier,
    String name, {
    int? exit,
  }) {
    final road = name.trim();
    final onto = road.isEmpty ? '' : ' onto $road';
    final dir = modifier ?? 'straight';
    switch (type) {
      case 'depart':
        return road.isEmpty ? 'Start your trip' : 'Head out on $road';
      case 'arrive':
        return modifier == 'left' || modifier == 'right'
            ? 'Arrive — the venue is on your $modifier'
            : 'You have arrived';
      case 'roundabout' || 'rotary':
        return exit == null
            ? 'Enter the roundabout$onto'
            : 'At the roundabout, take the ${ordinal(exit)} exit$onto';
      case 'exit roundabout' || 'exit rotary':
        return 'Exit the roundabout$onto';
      case 'fork':
        return 'Keep ${dir.contains('left') ? 'left' : 'right'}$onto';
      case 'merge':
        return 'Merge$onto';
      case 'on ramp':
        return 'Take the ramp$onto';
      case 'off ramp':
        return 'Take the exit$onto';
    }
    if (dir == 'uturn') return 'Make a U-turn$onto';
    if (dir == 'straight') {
      return road.isEmpty ? 'Continue straight' : 'Continue on $road';
    }
    return type == 'continue' || type == 'new name'
        ? 'Keep $dir$onto'
        : 'Turn $dir$onto';
  }
}

/// Where the user is on a route right now.
class NavProgress {
  const NavProgress({
    required this.segment,
    required this.offRouteM,
    required this.travelledM,
    required this.remainingM,
    required this.remaining,
    required this.stepIndex,
    required this.toStepM,
    required this.bearing,
  });

  /// Index of the route segment (points[segment] → points[segment+1]).
  final int segment;

  /// Distance from the route line (GPS drift / wrong turn).
  final double offRouteM;
  final double travelledM;
  final double remainingM;
  final Duration remaining;

  /// Next maneuver in [RoutePlan.steps].
  final int stepIndex;
  final double toStepM;

  /// Direction of travel, degrees clockwise from north.
  final double bearing;

  bool get arrived => remainingM <= NavLogic.arriveM;
  bool get offRoute => offRouteM > NavLogic.offRouteM;
}

/// Turn-by-turn maths (local flat projection — exact enough in a city).
abstract final class NavLogic {
  /// Further than this from the line = wrong turn → new route.
  static const double offRouteM = 50;

  /// Closer than this to the end = arrived.
  static const double arriveM = 30;

  /// At most one reroute request per this time (free server, be polite).
  static const Duration rerouteCooldown = Duration(seconds: 15);

  /// Earlier segments still searched (GPS jitter around a corner).
  static const int lookBack = 5;

  static const double _mPerDegLat = 110540;
  static const double _mPerDegLng = 111320;

  static double metersBetween(LatLng a, LatLng b) =>
      GeoMath.haversineKm(a, b) * 1000;

  static double bearing(LatLng a, LatLng b) {
    double rad(double d) => d * math.pi / 180;
    final dLng = rad(b.longitude - a.longitude);
    final y = math.sin(dLng) * math.cos(rad(b.latitude));
    final x =
        math.cos(rad(a.latitude)) * math.sin(rad(b.latitude)) -
        math.sin(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.cos(dLng);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  /// Snaps [me] to the route (searching from [fromSegment]) and works out
  /// the remaining distance/time and the next maneuver.
  static NavProgress progress(
    RoutePlan plan,
    LatLng me, {
    int fromSegment = 0,
  }) {
    final pts = plan.points;
    final cosLat = math.cos(me.latitude * math.pi / 180);
    (double, double) xy(LatLng p) => (
      (p.longitude - me.longitude) * _mPerDegLng * cosLat,
      (p.latitude - me.latitude) * _mPerDegLat,
    );

    var best = double.infinity, seg = 0, t = 0.0;
    final start = math.max(0, math.min(fromSegment, pts.length - 2) - lookBack);
    for (var i = start; i < pts.length - 1; i++) {
      final (ax, ay) = xy(pts[i]);
      final (bx, by) = xy(pts[i + 1]);
      final dx = bx - ax, dy = by - ay;
      final len2 = dx * dx + dy * dy;
      final u = len2 == 0
          ? 0.0
          : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0).toDouble();
      final px = ax + dx * u, py = ay + dy * u;
      final d = math.sqrt(px * px + py * py);
      if (d < best) {
        best = d;
        seg = i;
        t = u;
      }
    }
    if (pts.length < 2) best = metersBetween(me, pts.first);

    final travelled = pts.length < 2
        ? 0.0
        : plan.cumulativeM[seg] +
              (plan.cumulativeM[seg + 1] - plan.cumulativeM[seg]) * t;
    final remainingM = math.max(0.0, plan.lengthM - travelled);
    final share = plan.lengthM == 0 ? 0.0 : remainingM / plan.lengthM;

    var step = plan.steps.length - 1;
    for (var i = 0; i < plan.steps.length; i++) {
      if (plan.steps[i].pointIndex > seg) {
        step = i;
        break;
      }
    }
    final toStep = step < 0
        ? remainingM
        : math.max(
            0.0,
            plan.cumulativeM[plan.steps[step].pointIndex] - travelled,
          );

    return NavProgress(
      segment: seg,
      offRouteM: best,
      travelledM: travelled,
      remainingM: remainingM,
      remaining: Duration(seconds: (plan.duration.inSeconds * share).round()),
      stepIndex: math.max(0, step),
      toStepM: toStep,
      bearing: pts.length < 2 ? 0 : bearing(pts[seg], pts[seg + 1]),
    );
  }
}

abstract final class NavFormat {
  /// "350 m", "1.2 km", "12 km".
  static String meters(double m) {
    if (m < 1000) return '${(m / 10).round() * 10} m';
    final km = m / 1000;
    return km >= 10 ? '${km.round()} km' : '${km.toStringAsFixed(1)} km';
  }
}

/// How close the next maneuver is, for spoken guidance.
enum CueStage { none, prepare, now }

/// Spoken turn-by-turn lines (read by on-device text-to-speech).
abstract final class NavVoiceLogic {
  /// "In 400 meters, turn left" — earlier when driving.
  static double prepareM(TravelMode m) => m == TravelMode.car ? 400 : 120;

  /// "Turn left onto …" — right at the turn.
  static double nowM(TravelMode m) => m == TravelMode.car ? 50 : 20;

  static CueStage stageFor(double toStepM, TravelMode m) {
    if (toStepM <= nowM(m)) return CueStage.now;
    if (toStepM <= prepareM(m)) return CueStage.prepare;
    return CueStage.none;
  }

  /// "350 meters", "1.2 kilometers".
  static String spokenDistance(double m) {
    if (m < 1000) return '${math.max(50, (m / 50).round() * 50)} meters';
    final km = m / 1000;
    return '${km >= 10 ? km.round() : km.toStringAsFixed(1)} kilometers';
  }

  static String _lowerFirst(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  static String ahead(RouteStep step, double toStepM) =>
      step.maneuver == Maneuver.arrive
      ? 'Your destination is in ${spokenDistance(toStepM)}'
      : 'In ${spokenDistance(toStepM)}, ${_lowerFirst(step.instruction)}';

  static String now(RouteStep step) => step.maneuver == Maneuver.arrive
      ? 'Your destination is just ahead'
      : step.instruction;

  static String start(RouteStep step, double toStepM) =>
      'Starting navigation. ${ahead(step, toStepM)}';

  static String arrived(String venue) => 'You have arrived at $venue';

  static const String rerouting = 'Rerouting';
}
