import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/models/volunteer_models.dart';
import '../data/repositories/duty_repository.dart';
import '../data/repositories/scan_repository.dart';
import '../data/repositories/volunteer_repository.dart';
import '../features/scanner/logic/scan_logic.dart';
import '../features/volunteers/logic/volunteer_logic.dart';
import 'auth_provider.dart';

/// M15 — Volunteer Dashboard (`/v/scanner`): my assigned event, Start
/// Scanning, today's figures and my latest scans.
class VolunteerHomeProvider extends ChangeNotifier {
  VolunteerHomeProvider({
    required this._auth,
    required this._volunteers,
    required this._scans,
    this._dutyRepo,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VolunteerRepository? _volunteers;
  final ScanRepository? _scans;

  /// M16: closes forgotten duty logs when the app opens.
  final DutyRepository? _dutyRepo;
  final DateTime Function() _clock;

  List<VolunteerAssignment> _duties = const [];
  VolunteerAssignment? _selected;
  EventModel? _event;
  ScanStats _today = ScanStats.zero;
  DutyLog? _duty;
  List<ScanModel> _recent = const [];
  bool _loading = true;
  bool _loadingEvent = false;
  AppException? _error;
  Timer? _ticker;
  bool _disposed = false;

  List<VolunteerAssignment> get duties => _duties;
  VolunteerAssignment? get selected => _selected;
  EventModel? get event => _event;
  ScanStats get today => _today;
  DutyLog? get duty => _duty;
  List<ScanModel> get recent => _recent;
  bool get loading => _loading;
  bool get loadingEvent => _loadingEvent;
  AppException? get error => _error;
  DateTime get now => _clock();

  UserModel? get _me {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  bool get isAvailable => _volunteers != null && _scans != null && _me != null;

  /// Start Scanning on/off + why.
  (bool, String?) get scan => switch (_event) {
    final e? => ScanLogic.canScan(e, now),
    null => (false, null),
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    final repo = _volunteers, me = _me;
    if (repo == null || me == null || _scans == null) {
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _error = null;
    _notify();
    try {
      try {
        await _dutyRepo?.autoClose(me.uid);
      } on AppException catch (_) {
        // Not fatal: the Duty tab tries again.
      }
      final all = await repo.activeAssignmentsOf(me.uid);
      _duties = ScanLogic.upcoming(all, now);
      final keep = _selected?.id;
      _selected = _duties.isEmpty
          ? null
          : _duties.firstWhere((a) => a.id == keep, orElse: () => _duties[0]);
      await Future.wait([_loadSelected(), _loadRecent()]);
      // Start Scanning turns on by itself one hour before the event.
      _ticker ??= Timer.periodic(const Duration(minutes: 1), (_) => _notify());
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => start();

  Future<void> _loadSelected() async {
    final a = _selected, repo = _volunteers, scans = _scans;
    if (a == null || repo == null || scans == null) {
      _event = null;
      _today = ScanStats.zero;
      _duty = null;
      return;
    }
    final r = await Future.wait([
      repo.fetchEvent(a.eventId),
      scans.today(a),
      scans.openDuty(a),
    ]);
    _event = r[0] as EventModel?;
    _today = r[1] as ScanStats;
    _duty = r[2] as DutyLog?;
  }

  Future<void> _loadRecent() async {
    final scans = _scans, me = _me;
    if (scans == null || me == null) return;
    _recent = await scans.recent(me.uid, limit: ScanLogic.recentLimit);
  }

  /// Chooser → another assigned event.
  Future<void> select(VolunteerAssignment a) async {
    if (a.id == _selected?.id || _loadingEvent) return;
    _selected = a;
    _loadingEvent = true;
    _notify();
    try {
      await _loadSelected();
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _loadingEvent = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
