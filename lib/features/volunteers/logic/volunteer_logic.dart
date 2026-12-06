import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/models/volunteer_models.dart';

/// M21 — what the organizer can do with a search result.
enum VolunteerCandidate {
  /// A student → becomes a volunteer + gets this event.
  makeVolunteer,

  /// Already a volunteer → only gets this event.
  assign,

  /// Already on this event's team.
  assigned,

  /// Staff / deactivated accounts can't volunteer.
  notAllowed,
}

/// One hour of the "Scan Activity (Today)" chart.
class HourBucket {
  const HourBucket(this.hour, this.count);

  /// PKT hour 0–23.
  final int hour;
  final int count;

  /// `10 AM`, `12 PM`.
  String get label {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h ${hour < 12 ? 'AM' : 'PM'}';
  }
}

/// Total / valid scans of one volunteer for one event.
class ScanStats {
  const ScanStats({required this.total, required this.valid});

  static const zero = ScanStats(total: 0, valid: 0);

  final int total;
  final int valid;

  int get rejected => total - valid;

  /// Valid share in percent (0 when nothing was scanned).
  double get accuracy => total == 0 ? 0 : valid * 100 / total;
}

/// Pure rules of Volunteer Management (unit-tested).
abstract final class VolunteerLogic {
  static const List<String> defaultGates = ['Gate 1', 'Gate 2', 'Gate 3'];
  static const int maxGates = 20;
  static const int searchLimit = 20;
  static const int messageMax = 300;

  /// Max scans read for the hourly chart (free-plan reads).
  static const int chartScanLimit = 500;

  static final RegExp _gate = RegExp(r'^Gate (\d{1,2})$');

  static String assignmentId(String eventId, String uid) => '${eventId}_$uid';

  static bool isGate(String gate) => _gate.hasMatch(gate);

  static int gateNumber(String gate) =>
      int.tryParse(_gate.firstMatch(gate)?.group(1) ?? '') ?? 0;

  /// [current] gates (Gates 1–3 when there are none) + [extra] new ones
  /// after the highest number, in number order. Deleted gates stay gone.
  static List<String> gates(Iterable<String> current, [int extra = 0]) {
    final set = {...current.where(isGate)};
    final list = (set.isEmpty ? [...defaultGates] : set.toList())
      ..sort((a, b) => gateNumber(a).compareTo(gateNumber(b)));
    var next = list.isEmpty ? 1 : gateNumber(list.last) + 1;
    for (var i = 0; i < extra && list.length < maxGates; i++) {
      list.add('Gate ${next++}');
    }
    return list;
  }

  /// The organizer's gate list plus every gate a volunteer still works at
  /// (sorted by number).
  static List<String> mergeGates(Iterable<String> list, Iterable<String> used) {
    final set = {...list, ...used}.where(isGate).toList()
      ..sort((a, b) => gateNumber(a).compareTo(gateNumber(b)));
    return set;
  }

  /// Students + volunteers only; staff can't be event volunteers.
  static VolunteerCandidate candidate(UserModel u, Set<String> assignedIds) {
    if (!u.isActive) return VolunteerCandidate.notAllowed;
    if (assignedIds.contains(u.uid)) return VolunteerCandidate.assigned;
    return switch (u.role) {
      UserRole.student =>
        u.isIubStudent
            ? VolunteerCandidate.makeVolunteer
            : VolunteerCandidate.notAllowed,
      UserRole.volunteer => VolunteerCandidate.assign,
      _ => VolunteerCandidate.notAllowed,
    };
  }

  /// Volunteers can be changed until the event ends (approved/postponed).
  static (bool, String?) canManage(EventModel e, DateTime now) {
    final s = e.effectiveStatusAt(now);
    if (s == EventStatus.completed || !now.isBefore(e.endAt)) {
      return (false, 'This event has ended — the team can no longer change.');
    }
    if (s == EventStatus.cancelled) return (false, 'This event was cancelled.');
    if (s != EventStatus.approved && s != EventStatus.postponed) {
      return (false, 'Volunteers can be added once the event is approved.');
    }
    return (true, null);
  }

  /// Another live duty of the same volunteer at the same time.
  static VolunteerAssignment? conflict(
    Iterable<VolunteerAssignment> others,
    EventModel e,
    DateTime now,
  ) {
    for (final a in others) {
      if (!a.isActive || a.eventId == e.id || !now.isBefore(a.eventEndAt)) {
        continue;
      }
      if (DateUtilsX.overlaps(
        a.eventStartAt,
        a.eventEndAt,
        e.startAt,
        e.endAt,
      )) {
        return a;
      }
    }
    return null;
  }

  /// True when removing [eventId] leaves no live duty → may go back to
  /// Student.
  static bool canRevert(
    Iterable<VolunteerAssignment> all,
    String eventId,
    DateTime now,
  ) => !all.any(
    (a) => a.isActive && a.eventId != eventId && now.isBefore(a.eventEndAt),
  );

  /// Name A→Z (ties by id), filtered by name / roll / gate.
  static List<VolunteerAssignment> visible(
    Iterable<VolunteerAssignment> list,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    return [
      for (final a in list)
        if (q.isEmpty ||
            a.volunteerName.toLowerCase().contains(q) ||
            a.rollNumber.toLowerCase().contains(q) ||
            a.gate.toLowerCase() == q)
          a,
    ]..sort((a, b) {
      final c = a.volunteerName.toLowerCase().compareTo(
        b.volunteerName.toLowerCase(),
      );
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  }

  /// Minutes on duty today (PKT), an open session counts until [now].
  static int minutesToday(Iterable<DutyLog> logs, DateTime now) {
    final start = DateUtilsX.startOfDayPkt(now);
    var total = 0;
    for (final l in logs) {
      final from = l.checkInAt.isBefore(start) ? start : l.checkInAt;
      final to = l.checkOutAt ?? now;
      if (to.isAfter(from)) total += to.difference(from).inMinutes;
    }
    return total;
  }

  /// The open session (checked in, not out), newest first.
  static DutyLog? openLog(Iterable<DutyLog> logs) {
    DutyLog? open;
    for (final l in logs) {
      if (l.isOnDuty && (open == null || l.checkInAt.isAfter(open.checkInAt))) {
        open = l;
      }
    }
    return open;
  }

  /// Length of one session: stored minutes, or until [now] if still open.
  static int sessionMinutes(DutyLog l, DateTime now) =>
      l.durationMinutes ??
      (l.checkOutAt ?? now).difference(l.checkInAt).inMinutes;

  /// `4h 30m` / `45m`.
  static String hoursLabel(int minutes) {
    final m = minutes < 0 ? 0 : minutes;
    if (m < 60) return '${m}m';
    final r = m % 60;
    return '${m ~/ 60}h ${r.toString().padLeft(2, '0')}m';
  }

  /// `02:34` (hours:minutes).
  static String clock(int minutes) {
    final m = minutes < 0 ? 0 : minutes;
    return '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';
  }

  /// Scans per PKT hour. The range covers the event's hours today and
  /// every hour with a scan (at least [minHours] bars).
  static List<HourBucket> hourly(
    Iterable<DateTime> scans,
    EventModel e,
    DateTime now, {
    int minHours = 6,
  }) {
    final counts = <int, int>{};
    for (final t in scans) {
      if (!DateUtilsX.isSamePktDay(t, now)) continue;
      final h = DateUtilsX.toPkt(t).hour;
      counts[h] = (counts[h] ?? 0) + 1;
    }
    final today = DateUtilsX.startOfDayPkt(now);
    final dayEnd = today.add(const Duration(days: 1));
    var from = 23, to = 0;
    if (e.startAt.isBefore(dayEnd) && e.endAt.isAfter(today)) {
      final s = e.startAt.isBefore(today) ? today : e.startAt;
      final x = e.endAt.isAfter(dayEnd) ? dayEnd : e.endAt;
      from = DateUtilsX.toPkt(s).hour;
      to = x == dayEnd
          ? 23
          : DateUtilsX.toPkt(x.subtract(const Duration(minutes: 1))).hour;
    }
    for (final h in counts.keys) {
      if (h < from) from = h;
      if (h > to) to = h;
    }
    if (from > to) from = to = DateUtilsX.toPkt(now).hour;
    while (to - from + 1 < minHours) {
      if (to < 23) {
        to++;
      } else {
        from--;
      }
    }
    return [for (var h = from; h <= to; h++) HourBucket(h, counts[h] ?? 0)];
  }

  /// Message box → trimmed text or an error.
  static String? messageError(String text) {
    final t = text.trim();
    if (t.isEmpty) return 'Write a message first.';
    if (t.length > messageMax) return 'Keep it under $messageMax characters.';
    return null;
  }
}
