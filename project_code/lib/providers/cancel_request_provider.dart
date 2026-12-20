import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/lifecycle_repository.dart';
import '../features/lifecycle/logic/lifecycle_logic.dart';
import 'auth_provider.dart';

/// M22 — Cancel Event (`/o/event/:id/cancel`): reason + notes + typed
/// "CANCEL", then a request the admin approves (refunds run after).
class CancelRequestProvider extends ChangeNotifier {
  CancelRequestProvider({
    required this._auth,
    required this._events,
    required this._repository,
    required this.eventId,
    EventModel? initial,
    DateTime Function()? clock,
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final EventRepository _events;
  final LifecycleRepository? _repository;
  final String eventId;
  final DateTime Function() _clock;

  EventModel? _event;
  bool _loaded = false;
  AppException? _error;
  CancelImpact? _impact;
  String? _reason;
  String _notes = '';
  String _typed = '';
  bool _saving = false;
  bool _disposed = false;

  EventModel? get event => _event;
  bool get loaded => _loaded;
  AppException? get error => _error;

  /// Null while loading (or when it could not be read).
  CancelImpact? get impact => _impact;
  String? get reason => _reason;
  String get notes => _notes;
  bool get saving => _saving;
  bool get confirmed => LifecycleLogic.confirmed(_typed);

  String? get block {
    final e = _event;
    return e == null ? null : LifecycleLogic.requestBlock(e, _clock());
  }

  String? get reasonError => LifecycleLogic.cancelReasonError(_reason, _notes);

  bool get canSubmit =>
      _event != null &&
      _repository != null &&
      block == null &&
      reasonError == null &&
      confirmed &&
      !_saving;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    _loaded = false;
    _error = null;
    _notify();
    try {
      final e = await _events.fetch(eventId);
      _event = e != null && e.organizerId == _auth.user?.uid ? e : null;
    } catch (err, st) {
      _error = ErrorMapper.map(err, st);
    } finally {
      _loaded = true;
      _notify();
    }
    final e = _event;
    final repo = _repository;
    if (e == null || repo == null) return;
    try {
      _impact = await repo.impact(e);
      _notify();
    } catch (_) {
      // The impact card is a bonus — the request still works.
    }
  }

  void setReason(String? v) {
    _reason = v;
    _notify();
  }

  void setNotes(String v) {
    _notes = v;
    _notify();
  }

  void setTyped(String v) {
    final was = confirmed;
    _typed = v;
    if (was != confirmed) _notify();
  }

  /// Sends the request. True when sent.
  Future<bool> submit() async {
    final e = _event;
    final repo = _repository;
    final user = _auth.user;
    final reason = _reason;
    if (!canSubmit ||
        e == null ||
        repo == null ||
        user == null ||
        reason == null) {
      return false;
    }
    _saving = true;
    _notify();
    try {
      _event = await repo.requestCancel(
        actor: user,
        event: e,
        reason: reason,
        notes: _notes,
      );
      return true;
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _saving = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
