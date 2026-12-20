import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/repositories/lifecycle_repository.dart';
import '../features/lifecycle/logic/lifecycle_logic.dart';
import 'auth_provider.dart';

/// M22 — actions on one event used by Event Status (organizer) and
/// Review Event (admin): Mark as Completed and the cancellation refunds
/// (with live progress; a stopped run continues with "Continue refunds").
class EventLifecycleProvider extends ChangeNotifier {
  EventLifecycleProvider({required this._auth, required this._repository});

  final AuthProvider _auth;
  final LifecycleRepository? _repository;

  String? _checked;
  int? _remaining;
  RefundRun? _run;
  bool _running = false;
  bool _completing = false;
  bool _disposed = false;

  /// Open bookings of the cancelled event (null = not known yet).
  int? get remaining => _remaining;

  /// The run of this session (progress card).
  RefundRun? get run => _run;
  bool get running => _running;
  bool get completing => _completing;
  bool get isAvailable => _repository != null && _auth.user != null;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Counts the bookings still waiting for a refund (once per event).
  Future<void> check(EventModel e) async {
    final repo = _repository;
    if (repo == null || e.status != EventStatus.cancelled) return;
    if (_checked == e.id || _running) return;
    _checked = e.id;
    try {
      _remaining = await repo.openCount(e);
      _notify();
    } catch (_) {
      _checked = null; // retried next time
    }
  }

  /// Refunds every open booking. Returns the finished run (null = busy
  /// or unavailable). Throws `AppException`.
  Future<RefundRun?> refundAll(EventModel e) async {
    final repo = _repository;
    final user = _auth.user;
    if (repo == null || user == null || _running) return null;
    _running = true;
    _run = null;
    _notify();
    try {
      final run = await repo.refundAll(
        staff: user,
        event: e,
        onProgress: (r) {
          _run = r;
          _notify();
        },
      );
      _run = run;
      _remaining = run.failed;
      _checked = e.id;
      return run;
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _running = false;
      _notify();
    }
  }

  /// Mark as Completed. Throws `AppException`.
  Future<EventModel?> complete(EventModel e) async {
    final repo = _repository;
    final user = _auth.user;
    if (repo == null || user == null || _completing) return null;
    _completing = true;
    _notify();
    try {
      return await repo.complete(actor: user, event: e);
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _completing = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
