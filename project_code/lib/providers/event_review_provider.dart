import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/approval_repository.dart';
import '../data/repositories/base_repository.dart';
import '../features/approvals/logic/approval_logic.dart';
import '../features/users/logic/scope_logic.dart';
import 'auth_provider.dart';

/// What the admin can do with the open event. [otherAdmin] = waiting
/// for the admin who manages its organizer.
enum ReviewMode { submission, change, readOnly, otherAdmin }

/// M25 — Review Event: one event + its live Validation Checks, the
/// pending queue for "1 of N" ‹ ›, and the decisions. After Approve /
/// Reject the next pending event loads by itself.
class EventReviewProvider extends ChangeNotifier {
  EventReviewProvider({
    required this._repository,
    required this._auth,
    required this._eventId,
    EventModel? initial,
    DateTime Function()? clock,
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final ApprovalRepository _repository;
  final AuthProvider _auth;
  final String _eventId;
  final DateTime Function() _clock;

  EventModel? _event;
  List<EventModel> _queue = const [];
  ReviewContext? _context;
  bool _loaded = false;
  bool _busy = false;
  bool _done = false;
  AppException? _error;
  int _token = 0;
  bool _disposed = false;

  EventModel? get event => _event;
  ReviewContext? get context => _context;
  bool get loaded => _loaded;
  bool get busy => _busy;

  /// The queue ran out after a decision → "All caught up".
  bool get done => _done;
  AppException? get error => _error;
  DateTime get now => _clock();
  int get total => _queue.length;

  int get index {
    final e = _event;
    return e == null ? -1 : _queue.indexWhere((q) => q.id == e.id);
  }

  bool get hasPrev => index > 0;
  bool get hasNext => index >= 0 && index < _queue.length - 1;

  /// Super Admin: any event. Admin: its own organizers' events only
  /// (Firestore rules check it again).
  bool get canDecide {
    final u = _auth.user;
    final e = _event;
    return u != null && e != null && ScopeLogic.canDecide(u, e);
  }

  ReviewMode get mode {
    final e = _event;
    if (e == null) return ReviewMode.readOnly;
    final open = e.status == EventStatus.pending || e.pendingChange != null;
    if (open && !canDecide) return ReviewMode.otherAdmin;
    if (e.status == EventStatus.pending) return ReviewMode.submission;
    if (e.pendingChange != null) return ReviewMode.change;
    return ReviewMode.readOnly;
  }

  List<ReviewCheck> get checks {
    final e = _event;
    final c = _context;
    return e == null || c == null ? const [] : ApprovalLogic.checks(e, c, now);
  }

  bool get canApprove {
    if (_busy || _context == null || !canDecide) return false;
    return mode != ReviewMode.submission || ApprovalLogic.canApprove(checks);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    _error = null;
    _notify();
    try {
      final r = await Future.wait<Object?>([
        _event == null ? _repository.fetch(_eventId) : Future.value(_event),
        _repository.fetchQueue(
          approver: _auth.user?.role == UserRole.superAdmin
              ? null
              : _auth.user?.uid,
          limit: ApprovalLogic.queueLimit,
        ),
      ]);
      _event = r[0] as EventModel?;
      _queue = (r[1] as PageResult<EventModel>).items;
      if (_event == null) throw AppException.notFound('Event');
      _loaded = true;
      _notify();
      await _loadContext();
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
      _loaded = true;
      _notify();
    }
  }

  Future<void> _loadContext() async {
    final e = _event;
    if (e == null) return;
    final token = ++_token;
    _context = null;
    _notify();
    try {
      final c = await _repository.loadContext(e);
      if (token == _token) _context = c;
    } catch (err, st) {
      if (token == _token) _error = ErrorMapper.map(err, st);
    } finally {
      if (token == _token) _notify();
    }
  }

  /// Open queue item [i] (‹ › and "Review next").
  void go(int i) {
    if (!_busy) _open(i);
  }

  void _open(int i) {
    if (i < 0 || i >= _queue.length) return;
    _event = _queue[i];
    _error = null;
    _loadContext();
  }

  void prev() => go(index - 1);
  void next() => go(index + 1);

  /// Drops the decided event from the queue and opens the next one.
  void _advance(EventModel saved) {
    final i = index;
    _queue = [
      for (final q in _queue)
        if (q.id != saved.id) q,
    ];
    if (_queue.isEmpty) {
      _event = saved;
      _done = true;
      _notify();
      return;
    }
    _open(i.clamp(0, _queue.length - 1));
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    if (_busy) throw AppException.validation('Please wait…');
    _busy = true;
    _notify();
    try {
      return await action();
    } on AppException {
      await _refresh();
      rethrow;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// After a failed decision: show the event as it is now.
  Future<void> _refresh() async {
    final e = _event;
    if (e == null) return;
    try {
      final fresh = await _repository.fetch(e.id);
      if (fresh == null) return;
      _event = fresh;
      if (fresh.status != EventStatus.pending) {
        _queue = [
          for (final q in _queue)
            if (q.id != fresh.id) q,
        ];
      }
      await _loadContext();
    } catch (_) {
      // Keep what is on screen; the decision error is already shown.
    }
  }

  UserModel get _actor {
    final u = _auth.user;
    if (u == null) throw AppException.permission();
    return u;
  }

  Future<void> approve() => _run(() async {
    final e = _event;
    if (e == null) return;
    final saved = await _repository.approve(actor: _actor, event: e, now: now);
    _advance(saved);
  });

  Future<void> reject(String reason, String? feedback) => _run(() async {
    final e = _event;
    if (e == null) return;
    final saved = await _repository.reject(
      actor: _actor,
      event: e,
      now: now,
      reason: reason,
      feedback: feedback,
    );
    _advance(saved);
  });

  /// Postpone / Cancel request approved → the event shows its new state.
  Future<void> approveChange() => _run(() async {
    final e = _event;
    if (e == null) return;
    _event = e.pendingChange?.type == PendingChangeType.cancel
        ? await _repository.approveCancel(actor: _actor, event: e, now: now)
        : await _repository.approvePostpone(actor: _actor, event: e, now: now);
  });

  Future<void> declineChange(String reason) => _run(() async {
    final e = _event;
    if (e == null) return;
    _event = await _repository.declineChange(
      actor: _actor,
      event: e,
      reason: reason,
    );
  });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
