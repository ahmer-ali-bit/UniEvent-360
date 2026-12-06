import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_sub_models.dart';
import '../data/models/user_model.dart';
import '../data/models/volunteer_models.dart';
import '../data/repositories/attendance_repository.dart';
import '../data/repositories/volunteer_repository.dart';
import '../features/attendance/logic/attendance_logic.dart';
import '../features/duty/logic/duty_logic.dart';
import 'auth_provider.dart';

/// M17 — Live Attendance (`/v/attendance`): ring, stat grid, gate bars and
/// the Recent Scans feed of one assigned event, updated in real time.
/// Listeners run only while the tab is on screen ([setVisible]).
class AttendanceProvider extends ChangeNotifier {
  AttendanceProvider({
    required this._auth,
    required this._volunteers,
    required this._repo,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VolunteerRepository? _volunteers;
  final AttendanceRepository? _repo;
  final DateTime Function() _clock;

  List<VolunteerAssignment> _assignments = const [];
  VolunteerAssignment? _selected;
  LiveStatsModel _stats = LiveStatsModel.empty;
  int _sold = 0;
  Set<String>? _staffed;
  List<ScanModel> _scans = const [];
  Set<String>? _baseline;
  String? _gate;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loading = true;
  bool _feedReady = false;
  AppException? _error;
  bool _visible = false;
  bool _disposed = false;
  int _epoch = 0;

  StreamSubscription<LiveStatsModel>? _liveSub;
  StreamSubscription<int>? _soldSub;
  StreamSubscription<List<ScanModel>>? _feedSub;
  Timer? _ticker;

  List<VolunteerAssignment> get assignments => _assignments;
  VolunteerAssignment? get selected => _selected;
  List<ScanModel> get scans => _scans;
  String? get gateFilter => _gate;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loading => _loading;

  /// The first Recent Scans snapshot has not arrived yet.
  bool get feedLoading => !_feedReady;
  AppException? get error => _error;
  DateTime get now => _clock();

  /// Listeners attached right now ("Live updates").
  bool get listening => _feedSub != null;

  UserModel? get _me {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  bool get isAvailable => _volunteers != null && _repo != null && _me != null;

  AttendanceSummary get summary => AttendanceLogic.summary(_stats, _sold);

  List<GateRow> get gates => switch (_selected) {
    final a? => AttendanceLogic.gates(_stats.gateCounts, a.gate, _staffed),
    null => const [],
  };

  AttendancePhase? get phase => switch (_selected) {
    final a? => AttendanceLogic.phase(a, now),
    null => null,
  };

  /// "NEW": the newest row, if it arrived while I was watching.
  bool isNew(ScanModel s) {
    final base = _baseline;
    return base != null &&
        _scans.isNotEmpty &&
        _scans.first.id == s.id &&
        !base.contains(s.id);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    final volunteers = _volunteers, me = _me;
    if (volunteers == null || _repo == null || me == null) {
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _error = null;
    _notify();
    try {
      final all = await volunteers.activeAssignmentsOf(me.uid);
      _assignments = DutyLogic.sorted(all, now);
      final keep = _selected?.id;
      final next = _assignments.isEmpty
          ? null
          : _assignments.firstWhere(
              (a) => a.id == keep,
              orElse: () => _assignments.first,
            );
      _loading = false;
      _open(next);
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
      _loading = false;
      _notify();
    }
  }

  Future<void> refresh() => start();

  /// Event selector.
  void select(VolunteerAssignment a) {
    if (a.id == _selected?.id) return;
    _open(a);
  }

  /// Gate row tap: show only that gate (tap again → all gates).
  void filterGate(String? gate) {
    final next = gate == _gate ? null : gate;
    if (next == _gate) return;
    _gate = next;
    _resetFeed();
    _detachFeed();
    _attach();
    _notify();
  }

  /// Tab shown / hidden (or the app paused): attach / detach listeners.
  void setVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      _attach();
    } else {
      _detach();
    }
    _notify();
  }

  void _open(VolunteerAssignment? a) {
    _epoch++;
    _detach();
    _selected = a;
    _gate = null;
    _stats = LiveStatsModel.empty;
    _sold = 0;
    _staffed = null;
    _error = null;
    _resetFeed();
    final repo = _repo;
    if (a != null && repo != null) unawaited(_loadTeam(repo, a, _epoch));
    _attach();
    _notify();
  }

  void _resetFeed() {
    _scans = const [];
    _baseline = null;
    _hasMore = false;
    _loadingMore = false;
    _feedReady = false;
  }

  Future<void> _loadTeam(
    AttendanceRepository repo,
    VolunteerAssignment a,
    int epoch,
  ) async {
    try {
      final gates = await repo.staffedGates(a.eventId);
      if (epoch != _epoch) return;
      _staffed = gates;
      _notify();
    } on AppException catch (_) {
      // Unknown team → no gate is shown as closed.
    }
  }

  void _attach() {
    final repo = _repo, a = _selected;
    if (!_visible || repo == null || a == null || _error != null) return;
    _liveSub ??= repo.watchLive(a.eventId).listen((s) {
      _stats = s;
      _notify();
    }, onError: _fail);
    _soldSub ??= repo.watchSold(a.eventId).listen((v) {
      _sold = v;
      _notify();
    }, onError: _fail);
    _feedSub ??= repo
        .watchRecent(a.eventId, gate: _gate)
        .listen(_onHead, onError: _fail);
    // The LIVE / ENDED badge follows the clock.
    _ticker ??= Timer.periodic(const Duration(minutes: 1), (_) => _notify());
  }

  void _onHead(List<ScanModel> head) {
    final first = _baseline == null;
    _scans = AttendanceLogic.merge(_scans, head);
    if (first) {
      _baseline = {for (final s in head) s.id};
      _hasMore = head.length >= AttendanceLogic.pageSize;
    }
    _feedReady = true;
    _notify();
  }

  void _fail(Object e, StackTrace st) {
    _error = e is AppException ? e : ErrorMapper.map(e, st);
    _detach();
    _notify();
  }

  void _detachFeed() {
    unawaited(_feedSub?.cancel());
    _feedSub = null;
  }

  void _detach() {
    unawaited(_liveSub?.cancel());
    unawaited(_soldSub?.cancel());
    _liveSub = null;
    _soldSub = null;
    _detachFeed();
    _ticker?.cancel();
    _ticker = null;
  }

  /// "Load more": the next older page of the current filter.
  /// Throws [AppException] (the screen shows a toast).
  Future<void> loadMore() async {
    final repo = _repo, a = _selected;
    if (repo == null || a == null || _loadingMore || !_hasMore) return;
    if (_scans.isEmpty) return;
    final epoch = _epoch, gate = _gate;
    _loadingMore = true;
    _notify();
    try {
      final page = await repo.olderScans(
        a.eventId,
        before: _scans.last.at,
        gate: gate,
      );
      if (epoch != _epoch || gate != _gate) return;
      _scans = AttendanceLogic.merge(_scans, page);
      _baseline = {...?_baseline, for (final s in page) s.id};
      _hasMore = page.length >= AttendanceLogic.pageSize;
    } finally {
      if (epoch == _epoch) {
        _loadingMore = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _detach();
    super.dispose();
  }
}
