import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../data/models/event_model.dart';
import '../data/models/user_extras.dart';
import '../data/repositories/bookmark_repository.dart';
import '../features/bookmarks/logic/saved_logic.dart';
import 'auth_provider.dart';
import 'notification_provider.dart';

/// M10 — app-wide saved events: ONE listener on `users/{uid}/bookmarks`.
/// Every heart / bookmark icon reads [isSaved]; [toggle] updates the UI
/// at once (optimistic) and rolls back if the write fails. Saving also
/// schedules a reminder 24 h before the event (phones only).
class BookmarkProvider extends ChangeNotifier {
  BookmarkProvider({
    required this._auth,
    BookmarkRepository? repository,
    this._notifications,
    DateTime Function()? clock,
  }) : _repo = repository,
       _clock = clock ?? DateTime.now {
    _auth.addListener(_syncUser);
    _syncUser();
  }

  /// Fast double taps on the same event are ignored.
  static const Duration debounce = Duration(milliseconds: 500);

  final AuthProvider _auth;
  final BookmarkRepository? _repo;
  final NotificationProvider? _notifications;
  final DateTime Function() _clock;

  StreamSubscription<List<BookmarkModel>>? _sub;
  String? _uid;
  List<BookmarkModel> _list = const [];
  Set<String> _ids = const {};
  final Map<String, bool> _override = {};
  final Map<String, DateTime> _lastTap = {};
  final Set<String> _busy = {};
  bool _loaded = false;
  bool _remindersSynced = false;
  AppException? _error;
  bool _disposed = false;

  bool get loaded => _loaded;
  AppException? get error => _error;

  /// Saved events (an un-save in progress is already hidden).
  List<BookmarkModel> get bookmarks =>
      _list.where((b) => _override[b.eventId] ?? true).toList(growable: false);

  Set<String> get bookmarkedIds => {
    for (final id in {..._ids, ..._override.keys})
      if (isSaved(id)) id,
  };

  bool isSaved(String eventId) => _override[eventId] ?? _ids.contains(eventId);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _syncUser() {
    final uid = _auth.isAuthenticated ? _auth.user?.uid : null;
    if (uid == _uid) return;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _list = const [];
    _ids = const {};
    _override.clear();
    _lastTap.clear();
    _error = null;
    _remindersSynced = false;
    final repo = _repo;
    _loaded = uid == null || repo == null;
    if (uid != null && repo != null) {
      _sub = repo.watch(uid).listen(_onData, onError: _onError);
    }
    _notify();
  }

  void _onData(List<BookmarkModel> list) {
    _list = list;
    _ids = {for (final b in list) b.eventId};
    _override.removeWhere(
      (id, v) => !_busy.contains(id) && _ids.contains(id) == v,
    );
    _loaded = true;
    _error = null;
    if (!_remindersSynced) {
      _remindersSynced = true;
      unawaited(_syncReminders(list));
    }
    _notify();
  }

  void _onError(Object e) {
    _error = e is AppException ? e : AppException.unknown(e);
    _loaded = true;
    _notify();
  }

  /// A new phone / reinstall: reminders of saved events come back.
  Future<void> _syncReminders(List<BookmarkModel> list) async {
    final n = _notifications;
    if (n == null) return;
    for (final b in list) {
      await n.scheduleSavedReminder(
        eventId: b.eventId,
        eventTitle: b.title,
        start: b.startAt,
      );
    }
  }

  /// Postponed → reminder moves; cancelled / ended → reminder goes.
  Future<void> syncReminder(EventModel e) async {
    final n = _notifications;
    if (n == null || !isSaved(e.id)) return;
    if (e.status == EventStatus.cancelled || !e.endAt.isAfter(_clock())) {
      await n.cancelSavedReminder(e.id);
    } else {
      await n.scheduleSavedReminder(
        eventId: e.id,
        eventTitle: e.title,
        start: e.startAt,
      );
    }
  }

  /// Saves / un-saves [e]. Returns the new state (unchanged when the tap
  /// was ignored as a double tap). Throws [AppException] after a rollback.
  Future<bool> toggle(EventModel e) async {
    final target = !isSaved(e.id);
    if (target) {
      if (!SavedLogic.canSave(e, _clock())) {
        throw AppException.validation('Only upcoming events can be saved.');
      }
      if (bookmarkedIds.length >= BookmarkRepository.maxSaved) {
        throw AppException.validation(
          'You can save up to ${BookmarkRepository.maxSaved} events. '
          'Remove a few first.',
        );
      }
    }
    final done = await _write(
      e.id,
      target,
      (repo, uid) => target ? repo.add(uid, e) : repo.remove(uid, e.id),
    );
    if (!done) return !target;
    final n = _notifications;
    if (n != null) {
      if (target) {
        await n.scheduleSavedReminder(
          eventId: e.id,
          eventTitle: e.title,
          start: e.startAt,
        );
      } else {
        await n.cancelSavedReminder(e.id);
      }
    }
    return target;
  }

  /// Removes a saved event that is no longer available.
  Future<void> remove(String eventId) async {
    if (!isSaved(eventId)) return;
    final done = await _write(
      eventId,
      false,
      (repo, uid) => repo.remove(uid, eventId),
    );
    if (done) await _notifications?.cancelSavedReminder(eventId);
  }

  /// False = ignored (double tap / already running).
  Future<bool> _write(
    String id,
    bool target,
    Future<void> Function(BookmarkRepository repo, String uid) op,
  ) async {
    final uid = _uid, repo = _repo;
    if (uid == null || repo == null) {
      throw const AppException('unauthenticated', 'Please sign in first.');
    }
    // The debounce is about two taps arriving quickly, so it must measure
    // REAL elapsed time — never the injectable clock (a fixed clock would
    // block every later tap on the same event forever).
    final tappedAt = DateTime.now(), last = _lastTap[id];
    if (_busy.contains(id) ||
        (last != null && tappedAt.difference(last).abs() < debounce)) {
      return false;
    }
    _lastTap[id] = tappedAt;
    _busy.add(id);
    _override[id] = target;
    _notify();
    try {
      await op(repo, uid);
      if (_ids.contains(id) == target) _override.remove(id);
      return true;
    } on AppException {
      _override.remove(id);
      rethrow;
    } finally {
      _busy.remove(id);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_syncUser);
    _sub?.cancel();
    super.dispose();
  }
}
