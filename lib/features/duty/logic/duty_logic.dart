import 'package:latlong2/latlong.dart';

import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/volunteer_models.dart';
import '../../maps/logic/map_logic.dart';

/// Where an assignment stands right now.
enum DutyPhase {
  upcoming('Upcoming'),
  active('Active'),
  completed('Completed');

  const DutyPhase(this.label);
  final String label;
}

/// GPS result at check-in. [meters] is null when there was no fix.
class DutyFix {
  const DutyFix({this.lat = 0, this.lng = 0, this.meters, this.problem});

  final double lat;
  final double lng;
  final int? meters;

  /// Why there is no fix (permission, GPS off, venue has no pin).
  final String? problem;

  bool get verified => DutyLogic.verified(meters);
}

/// M16 — pure duty rules (check-in window, GPS radius, timer, auto-close).
abstract final class DutyLogic {
  /// Within this distance of the venue = "Location Verified".
  static const int radiusMeters = 300;

  /// Check In opens this long before the event start.
  static const Duration checkInLead = Duration(hours: 1);

  /// An open log is closed by the app this long after the event end.
  static const Duration autoCloseAfter = Duration(hours: 2);

  /// My newest duty logs read per load.
  static const int logLimit = 30;

  /// Assignments shown before "View All".
  static const int collapsedCount = 4;

  static const Set<EventStatus> liveStatuses = {
    EventStatus.approved,
    EventStatus.postponed,
  };

  static DutyPhase phase(VolunteerAssignment a, DateTime now) {
    if (!now.isBefore(a.eventEndAt)) return DutyPhase.completed;
    if (!now.isBefore(a.eventStartAt)) return DutyPhase.active;
    return DutyPhase.upcoming;
  }

  /// Check In allowed from [checkInLead] before [start] until [end].
  static (bool, String?) window(DateTime start, DateTime end, DateTime now) {
    if (!now.isBefore(end)) return (false, 'This event has ended.');
    final opens = start.subtract(checkInLead);
    if (now.isBefore(opens)) {
      final day = DateUtilsX.isSamePktDay(opens, now)
          ? ''
          : '${Formatters.shortDate(opens)}, ';
      return (false, 'Check-in opens $day${Formatters.time(opens)}');
    }
    return (true, null);
  }

  /// Check In for [a]: window + only one open duty at a time.
  static (bool, String?) canCheckIn(
    VolunteerAssignment a,
    DateTime now, {
    DutyLog? open,
  }) {
    if (open != null) {
      return (
        false,
        open.eventId == a.eventId
            ? 'You are already checked in.'
            : 'Check out of your current duty first.',
      );
    }
    return window(a.eventStartAt, a.eventEndAt, now);
  }

  static bool hasVenuePin(VolunteerAssignment a) =>
      a.venueLat != 0 || a.venueLng != 0;

  static int distanceMeters(double lat, double lng, double vLat, double vLng) =>
      (GeoMath.haversineKm(LatLng(lat, lng), LatLng(vLat, vLng)) * 1000)
          .round();

  static bool verified(int? meters) => meters != null && meters <= radiusMeters;

  /// LocationService error code → short reason for the dialog.
  static String locationProblem(String code) => switch (code) {
    'location-off' => 'Location (GPS) is turned off.',
    'location-denied' => 'Location permission was not given.',
    'location-denied-forever' =>
      'Location is blocked for UniEvent 360 in Settings.',
    _ => 'Could not get your location.',
  };

  /// "You seem to be away from the venue (1.2 km)…" / no-GPS text.
  static String awayMessage(DutyFix f) => switch (f.meters) {
    final m? =>
      'You seem to be away from the venue '
          '(${Formatters.distance(m.toDouble())}). Check in anyway? '
          'It will be marked as not verified.',
    null =>
      '${f.problem ?? 'Your location is not available.'} Check in anyway? '
          'It will be marked as not verified.',
  };

  /// `02:34:15` — hours keep counting past 24.
  static String liveTimer(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(s ~/ 3600)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
  }

  /// Forgot to check out: the event ended more than [autoCloseAfter] ago.
  static bool autoCloseDue(DutyLog l, DateTime eventEnd, DateTime now) =>
      l.isOnDuty &&
      !eventEnd.isBefore(l.checkInAt) &&
      now.isAfter(eventEnd.add(autoCloseAfter));

  /// Active first, then upcoming (soonest), then completed (newest).
  static List<VolunteerAssignment> sorted(
    Iterable<VolunteerAssignment> all,
    DateTime now,
  ) {
    final list = [
      for (final a in all)
        if (a.isActive) a,
    ];
    list.sort((a, b) {
      final pa = phase(a, now), pb = phase(b, now);
      if (pa != pb) return _rank(pa).compareTo(_rank(pb));
      final c = pa == DutyPhase.completed
          ? b.eventEndAt.compareTo(a.eventEndAt)
          : a.eventStartAt.compareTo(b.eventStartAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  static int _rank(DutyPhase p) => switch (p) {
    DutyPhase.active => 0,
    DutyPhase.upcoming => 1,
    DutyPhase.completed => 2,
  };

  /// Off duty: the assignment to check in to (open window first, else
  /// the soonest upcoming). Null when nothing is left.
  static VolunteerAssignment? next(
    Iterable<VolunteerAssignment> sortedList,
    DateTime now,
  ) {
    VolunteerAssignment? soon;
    for (final a in sortedList) {
      if (phase(a, now) == DutyPhase.completed) continue;
      if (window(a.eventStartAt, a.eventEndAt, now).$1) return a;
      soon ??= a;
    }
    return soon;
  }

  /// Assignments happening today (PKT).
  static int eventsToday(Iterable<VolunteerAssignment> all, DateTime now) {
    final start = DateUtilsX.startOfDayPkt(now);
    final end = start.add(const Duration(days: 1));
    return all
        .where(
          (a) =>
              a.isActive &&
              a.eventStartAt.isBefore(end) &&
              a.eventEndAt.isAfter(start),
        )
        .length;
  }
}
