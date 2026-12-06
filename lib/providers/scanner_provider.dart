import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/models/volunteer_models.dart';
import '../data/repositories/scan_repository.dart';
import '../data/repositories/volunteer_repository.dart';
import '../features/scanner/logic/scan_logic.dart';
import '../features/volunteers/logic/volunteer_logic.dart';
import 'auth_provider.dart';

/// M15 — QR Scanner (`/v/scan/:eventId`): camera + Manual Entry → the
/// verify pipeline, one result at a time (auto-hides after 2.5 s).
class ScannerProvider extends ChangeNotifier {
  ScannerProvider({
    required this._auth,
    required this._volunteers,
    required this._scans,
    required this._eventId,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VolunteerRepository? _volunteers;
  final ScanRepository? _scans;
  final String _eventId;
  final DateTime Function() _clock;

  static const int sessionLimit = 20;

  final ScanDebouncer _debouncer = ScanDebouncer();
  VolunteerAssignment? _assignment;
  EventModel? _event;
  bool _loading = true;
  AppException? _error;
  bool _busy = false;
  ScanVerdict? _verdict;
  final List<ScanVerdict> _session = [];
  Timer? _hide;
  bool _disposed = false;

  VolunteerAssignment? get assignment => _assignment;
  EventModel? get event => _event;
  bool get loading => _loading;
  AppException? get error => _error;
  bool get busy => _busy;
  ScanVerdict? get verdict => _verdict;
  List<ScanVerdict> get session => List.unmodifiable(_session);
  int get validCount => _session.where((v) => v.outcome.isValid).length;
  int get rejectedCount => _session
      .where((v) => v.outcome.result != null && !v.outcome.isValid)
      .length;
  DateTime get now => _clock();

  UserModel? get _me {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  bool get isAvailable => _volunteers != null && _scans != null && _me != null;

  /// False when env.json has no QR keys (Manual Entry still works).
  bool get canDecode => _scans?.canDecode ?? false;

  (bool, String?) get window => switch (_event) {
    final e? => ScanLogic.canScan(e, now),
    null => (false, null),
  };

  /// Loaded, on the team and inside the event window.
  bool get ready => _assignment != null && window.$1;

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
      final r = await Future.wait([
        repo.fetchAssignment(VolunteerLogic.assignmentId(_eventId, me.uid)),
        repo.fetchEvent(_eventId),
      ]);
      final a = r[0] as VolunteerAssignment?;
      if (a == null || !a.isActive) {
        throw const AppException(
          'permission-denied',
          'You are not on the volunteer team of this event.',
        );
      }
      final e = r[1] as EventModel?;
      if (e == null) {
        throw const AppException('not-found', 'This event no longer exists.');
      }
      _assignment = a;
      _event = e;
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => start();

  /// Camera read. Null = ignored (busy, result showing, same QR < 3 s).
  Future<ScanVerdict?> submitRaw(String raw) async {
    final repo = _scans, a = _assignment, me = _me;
    if (repo == null || a == null || me == null || !ready) return null;
    if (_busy || _verdict != null || !_debouncer.accept(raw, now)) return null;
    return _run(() => repo.verify(raw: raw, assignment: a, me: me));
  }

  /// Manual Entry: a single match is verified at once (verdict); several
  /// tickets come back for the volunteer to pick one.
  Future<(ScanVerdict?, List<TicketModel>)> manual(String text) async {
    final repo = _scans, a = _assignment, me = _me;
    if (repo == null || a == null || me == null || !ready || _busy) {
      return (null, const <TicketModel>[]);
    }
    final code = ScanLogic.parseManual(text);
    if (code == null) {
      throw const AppException(
        'validation',
        'Enter a Booking ID like UE2510254789 or a Ticket ID.',
      );
    }
    if (code.kind == ManualKind.qr) {
      return (
        await _run(() => repo.verify(raw: code.value, assignment: a, me: me)),
        const <TicketModel>[],
      );
    }
    final List<TicketModel> found;
    try {
      found = await repo.findTickets(code, _eventId);
    } on AppException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      throw _notFound;
    }
    if (found.isEmpty) throw _notFound;
    if (found.length > 1) return (null, found);
    return (await submitTicket(found.first), found);
  }

  static const _notFound = AppException(
    'not-found',
    'No ticket of this event matches that ID.',
  );

  /// A ticket picked in Manual Entry.
  Future<ScanVerdict?> submitTicket(TicketModel t) async {
    final repo = _scans, a = _assignment, me = _me;
    if (repo == null || a == null || me == null || !ready || _busy) {
      return null;
    }
    return _run(
      () => repo.verifyTicket(ticketId: t.ticketId, assignment: a, me: me),
    );
  }

  Future<ScanVerdict> _run(Future<ScanVerdict> Function() job) async {
    _hide?.cancel();
    _verdict = null;
    _busy = true;
    _notify();
    try {
      final v = await job();
      _show(v);
      return v;
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _show(ScanVerdict v) {
    _verdict = v;
    _session.insert(0, v);
    if (_session.length > sessionLimit) _session.removeLast();
    _hide = Timer(ScanLogic.resultTime, dismiss);
  }

  /// Tap on the result (or 2.5 s) → ready for the next ticket.
  void dismiss() {
    _hide?.cancel();
    if (_verdict == null) return;
    _verdict = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _hide?.cancel();
    super.dispose();
  }
}
