import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/models/volunteer_models.dart';
import '../data/repositories/volunteer_repository.dart';
import '../features/volunteers/logic/volunteer_logic.dart';
import 'auth_provider.dart';

/// M21 — Volunteer Performance (`/o/volunteer/:assignmentId`): duty
/// status, scan rings, duty log, today's scans per hour, message and
/// removal.
class VolunteerPerformanceProvider extends ChangeNotifier {
  VolunteerPerformanceProvider({
    required this._auth,
    required this._repository,
    required this._assignmentId,
    VolunteerAssignment? initial,
    DateTime Function()? clock,
  }) : _assignment = initial,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VolunteerRepository? _repository;
  final String _assignmentId;
  final DateTime Function() _clock;

  VolunteerAssignment? _assignment;
  UserModel? _volunteer;
  EventModel? _event;
  List<DutyLog> _logs = const [];
  ScanStats _stats = ScanStats.zero;
  List<DateTime> _scanTimes = const [];
  bool _loading = true;
  AppException? _error;
  bool _sending = false;
  bool _removing = false;
  Timer? _ticker;
  bool _disposed = false;

  VolunteerAssignment? get assignment => _assignment;
  UserModel? get volunteer => _volunteer;
  EventModel? get event => _event;
  List<DutyLog> get logs => _logs;
  ScanStats get stats => _stats;
  bool get loading => _loading;
  AppException? get error => _error;
  bool get sending => _sending;
  bool get removing => _removing;
  DateTime get now => _clock();
  bool get isAvailable => _repository != null && _actor != null;

  UserModel? get _actor {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  DutyLog? get openLog => VolunteerLogic.openLog(_logs);
  bool get onDuty => openLog != null;
  int get minutesToday => VolunteerLogic.minutesToday(_logs, now);

  List<HourBucket> get hourly => switch (_event) {
    final e? => VolunteerLogic.hourly(_scanTimes, e, now),
    null => const [],
  };

  (bool, String?) get manage => switch (_event) {
    final e? => VolunteerLogic.canManage(e, now),
    null => (false, null),
  };

  /// Removed volunteers stay readable but can't be changed.
  bool get canChange => (_assignment?.isActive ?? false) && manage.$1;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    final repo = _repository;
    if (repo == null || !isAvailable) {
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _error = null;
    _notify();
    try {
      final a = await repo.fetchAssignment(_assignmentId);
      if (a == null) {
        throw const AppException(
          'not-found',
          'This volunteer is no longer on the team.',
        );
      }
      _assignment = a;
      final r = await Future.wait([
        repo.fetchUser(a.volunteerId),
        repo.fetchEvent(a.eventId),
        repo.dutyLogs(a),
        repo.scanStats(a),
        repo.scanTimesToday(a),
      ]);
      _volunteer = r[0] as UserModel?;
      _event = r[1] as EventModel?;
      _logs = r[2] as List<DutyLog>;
      _stats = r[3] as ScanStats;
      _scanTimes = r[4] as List<DateTime>;
      _tick();
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  /// "Total Today" keeps counting while the volunteer is on duty.
  void _tick() {
    _ticker?.cancel();
    if (onDuty) {
      _ticker = Timer.periodic(const Duration(minutes: 1), (_) => _notify());
    }
  }

  Future<void> refresh() => start();

  Future<void> sendMessage(String text) async {
    final repo = _repository, a = _assignment, actor = _actor;
    if (repo == null || a == null || actor == null || _sending) return;
    _sending = true;
    _notify();
    try {
      await repo.sendMessage(actor: actor, a: a, text: text);
    } finally {
      _sending = false;
      _notify();
    }
  }

  Future<bool> canRevert() async {
    final repo = _repository, a = _assignment;
    if (repo == null || a == null) return false;
    try {
      return await repo.canRevert(a);
    } catch (_) {
      return false;
    }
  }

  Future<void> remove({required bool backToStudent}) async {
    final repo = _repository, a = _assignment, actor = _actor;
    if (repo == null || a == null || actor == null || _removing) return;
    _removing = true;
    _notify();
    try {
      await repo.remove(actor: actor, a: a, backToStudent: backToStudent);
      _assignment = a.copyWith(isActive: false);
    } finally {
      _removing = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
