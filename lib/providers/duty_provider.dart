import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/user_model.dart';
import '../data/models/volunteer_models.dart';
import '../data/repositories/duty_repository.dart';
import '../data/repositories/volunteer_repository.dart';
import '../data/services/location_service.dart';
import '../features/duty/logic/duty_logic.dart';
import '../features/volunteers/logic/volunteer_logic.dart';
import 'auth_provider.dart';

/// M16 — Duty Management (`/v/duty`): on-duty card with a live timer,
/// my assignments with Check In, and today's summary.
class DutyProvider extends ChangeNotifier {
  DutyProvider({
    required this._auth,
    required this._volunteers,
    required this._duty,
    this._location = const LocationService(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VolunteerRepository? _volunteers;
  final DutyRepository? _duty;
  final LocationService _location;
  final DateTime Function() _clock;

  List<VolunteerAssignment> _assignments = const [];
  List<DutyLog> _logs = const [];
  int _scansToday = 0;
  bool _loading = true;
  AppException? _error;
  String? _busy;
  bool _expanded = false;
  Timer? _ticker;
  bool _disposed = false;

  List<VolunteerAssignment> get assignments => _assignments;
  List<DutyLog> get logs => _logs;
  int get scansToday => _scansToday;
  bool get loading => _loading;
  AppException? get error => _error;
  bool get expanded => _expanded;
  DateTime get now => _clock();

  UserModel? get _me {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  bool get isAvailable => _volunteers != null && _duty != null && _me != null;

  /// Check In / Check Out running for this assignment or log id.
  bool isBusy(String id) => _busy == id;
  bool get busy => _busy != null;

  List<VolunteerAssignment> get visible =>
      _expanded || _assignments.length <= DutyLogic.collapsedCount
      ? _assignments
      : _assignments.take(DutyLogic.collapsedCount).toList(growable: false);

  bool get canExpand => _assignments.length > DutyLogic.collapsedCount;

  /// My open session (any event).
  DutyLog? get open => VolunteerLogic.openLog(_logs);

  /// Assignment behind [open] (null if I was removed from that team).
  VolunteerAssignment? get openAssignment {
    final o = open;
    if (o == null) return null;
    for (final a in _assignments) {
      if (a.eventId == o.eventId) return a;
    }
    return null;
  }

  /// Off duty: the assignment the hero card offers.
  VolunteerAssignment? get next => DutyLogic.next(_assignments, now);

  int get minutesToday => VolunteerLogic.minutesToday(_logs, now);
  int get eventsToday => DutyLogic.eventsToday(_assignments, now);

  DutyPhase phase(VolunteerAssignment a) => DutyLogic.phase(a, now);

  (bool, String?) canCheckIn(VolunteerAssignment a) =>
      DutyLogic.canCheckIn(a, now, open: open);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    final volunteers = _volunteers, duty = _duty, me = _me;
    if (volunteers == null || duty == null || me == null) {
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _error = null;
    _notify();
    try {
      try {
        await duty.autoClose(me.uid);
      } on AppException catch (_) {
        // Not fatal: the next open tries again.
      }
      final r = await Future.wait([
        volunteers.activeAssignmentsOf(me.uid),
        duty.myLogs(me.uid),
        duty.scansToday(me.uid),
      ]);
      _assignments = DutyLogic.sorted(r[0] as List<VolunteerAssignment>, now);
      _logs = r[1] as List<DutyLog>;
      _scansToday = r[2] as int;
      // Phases + check-in windows change with time.
      _ticker ??= Timer.periodic(const Duration(minutes: 1), (_) => _notify());
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => start();

  void toggleExpanded() {
    _expanded = !_expanded;
    _notify();
  }

  Future<T> _run<T>(String id, Future<T> Function() action) async {
    if (_busy != null) throw const AppException('busy', 'Please wait…');
    _busy = id;
    _notify();
    try {
      return await action();
    } finally {
      _busy = null;
      _notify();
    }
  }

  /// GPS → distance to the venue.
  Future<DutyFix> _fix(VolunteerAssignment a) async {
    final double lat, lng;
    try {
      (lat, lng) = await _location.currentLatLng();
    } on AppException catch (e) {
      return DutyFix(problem: DutyLogic.locationProblem(e.code));
    }
    if (!DutyLogic.hasVenuePin(a)) {
      return DutyFix(
        lat: lat,
        lng: lng,
        problem:
            'This venue has no map pin, so your location can’t be '
            'verified.',
      );
    }
    return DutyFix(
      lat: lat,
      lng: lng,
      meters: DutyLogic.distanceMeters(lat, lng, a.venueLat, a.venueLng),
    );
  }

  /// Check In for [a]. Away from the venue (or no GPS) → [confirmAway]
  /// decides. Returns the new log, or null when cancelled.
  Future<DutyLog?> checkIn(
    VolunteerAssignment a, {
    required Future<bool> Function(DutyFix fix) confirmAway,
  }) {
    final duty = _duty;
    if (duty == null) {
      throw const AppException('unavailable', 'Duty is unavailable.');
    }
    final (ok, why) = canCheckIn(a);
    if (!ok) throw AppException('validation', why ?? 'Check-in is closed.');
    return _run(a.id, () async {
      final fix = await _fix(a);
      if (!fix.verified && !await confirmAway(fix)) return null;
      final log = await duty.checkIn(a, fix);
      _logs = [log, ..._logs.where((l) => l.id != log.id)];
      return log;
    });
  }

  /// Check Out of [log] now. Returns the closed log.
  Future<DutyLog> checkOut(DutyLog log) {
    final duty = _duty;
    if (duty == null) {
      throw const AppException('unavailable', 'Duty is unavailable.');
    }
    return _run(log.id, () async {
      final done = await duty.checkOut(log);
      _logs = [for (final l in _logs) l.id == log.id ? done : l];
      return done;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
