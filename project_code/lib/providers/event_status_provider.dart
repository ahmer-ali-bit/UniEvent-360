import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/widgets/app_toast.dart';
import '../data/models/event_model.dart';
import '../data/repositories/event_repository.dart';
import '../features/events/logic/approval_tracking_logic.dart';
import 'auth_provider.dart';

/// M19 — Event Status: listens to ONE event doc (1 read per change), so
/// an admin's decision shows up instantly. A change after the first
/// snapshot bumps [changes] → the screen shows [change] as a toast.
class EventStatusProvider extends ChangeNotifier {
  EventStatusProvider({
    required this._repository,
    required this._auth,
    required this._eventId,
    EventModel? initial,
    DateTime Function()? clock,
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final EventRepository _repository;
  final AuthProvider _auth;
  final String _eventId;
  final DateTime Function() _clock;

  StreamSubscription<EventModel?>? _sub;
  EventModel? _event;
  bool _streamed = false;
  bool _missing = false;
  AppException? _error;
  int _changes = 0;
  (String, ToastType)? _change;
  bool _disposed = false;

  EventModel? get event => _event;

  /// First snapshot arrived (or an initial event was passed in).
  bool get loaded => _streamed || _event != null;

  /// Deleted, or not this organizer's event.
  bool get missing => _missing;
  AppException? get error => _error;
  int get changes => _changes;

  /// Latest toast (text + type) for [changes].
  (String, ToastType)? get change => _change;
  DateTime get now => _clock();

  TrackKind? get kind {
    final e = _event;
    return e == null ? null : ApprovalTracking.kind(e, _clock());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    _sub?.cancel();
    _error = null;
    _sub = _repository
        .watch(_eventId)
        .listen(_onEvent, onError: _onError, cancelOnError: true);
    _notify();
  }

  void _onEvent(EventModel? e) {
    final mine = e != null && e.organizerId == _auth.user?.uid;
    final old = _event;
    if (_streamed && old != null && mine) {
      final change = ApprovalTracking.changeNote(old, e);
      if (change != null) {
        _change = change;
        _changes++;
      }
    }
    _event = mine ? e : null;
    _missing = !mine;
    _streamed = true;
    _error = null;
    _notify();
  }

  void _onError(Object e, StackTrace st) {
    _error = ErrorMapper.map(e, st);
    _streamed = true;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
