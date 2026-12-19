import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/repositories/bookmark_repository.dart';
import '../features/bookmarks/logic/saved_logic.dart';
import 'auth_provider.dart';
import 'bookmark_provider.dart';
import 'discovery_provider.dart';

/// M10 — Saved Events screen state. Live event data comes from the Home
/// cache (0 extra reads); only events missing there (ended, far away)
/// are read once, plus my order for each upcoming one.
class SavedEventsProvider extends ChangeNotifier {
  SavedEventsProvider({
    required this._auth,
    required this._bookmarks,
    required this._discovery,
    BookmarkRepository? repository,
    DateTime Function()? clock,
  }) : _repo = repository,
       _clock = clock ?? DateTime.now {
    _bookmarks.addListener(_onChange);
    _discovery.addListener(_onChange);
  }

  final AuthProvider _auth;
  final BookmarkProvider _bookmarks;
  final DiscoveryProvider _discovery;
  final BookmarkRepository? _repo;
  final DateTime Function() _clock;

  final Map<String, EventModel?> _fetched = {};
  final Map<String, BookingModel?> _orders = {};
  final Set<String> _inFlight = {};
  final Set<String> _reminded = {};
  final Set<String> _autoRemoveInFlight = {};
  final Set<String> _autoRemoveFailed = {};
  Timer? _autoRemoveTimer;
  SavedFilter _filter = SavedFilter.all;
  SavedSort _sort = SavedSort.soonest;
  bool _pastOpen = false;
  bool _ready = false;
  AppException? _error;
  bool _disposed = false;

  SavedFilter get filter => _filter;
  SavedSort get sort => _sort;
  bool get pastOpen => _pastOpen;
  DateTime get now => _clock();
  bool get loading => !_bookmarks.loaded || !_ready;
  AppException? get error => _bookmarks.error ?? _error;

  /// All saved events (also the ones still loading).
  int get total => _bookmarks.bookmarks.length;

  Map<String, EventModel> get _cache => {
    for (final e in _discovery.events) e.id: e,
  };

  List<SavedItem> get _all {
    final cache = _cache;
    return [
      for (final b in _bookmarks.bookmarks)
        if (cache.containsKey(b.eventId) || _fetched.containsKey(b.eventId))
          SavedItem(
            bookmark: b,
            event: cache[b.eventId] ?? _fetched[b.eventId],
            booking: _orders[b.eventId],
          ),
    ];
  }

  List<SavedItem> get _upcoming =>
      _all.where((i) => !SavedLogic.isPast(i, now)).toList(growable: false);

  /// Upcoming saved events of the selected chip, sorted.
  List<SavedItem> get items => SavedLogic.sorted(
    _upcoming.where((i) => SavedLogic.matches(_filter, i.event!, now)),
    _sort,
  );

  /// Ended / cancelled / gone — newest first.
  List<SavedItem> get past => SavedLogic.sorted(
    _all.where((i) => SavedLogic.isPast(i, now)),
    SavedSort.soonest,
  ).reversed.toList(growable: false);

  int countOf(SavedFilter f) =>
      _upcoming.where((i) => SavedLogic.matches(f, i.event!, now)).length;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    _discovery.start();
    unawaited(_resolve());
  }

  void _onChange() {
    unawaited(_resolve());
    _notify();
  }

  Future<void> refresh() {
    _fetched.clear();
    _orders.clear();
    _reminded.clear();
    _autoRemoveFailed.clear();
    _autoRemoveTimer?.cancel();
    _error = null;
    _ready = false;
    _notify();
    return _resolve();
  }

  void setFilter(SavedFilter f) {
    if (f == _filter) return;
    _filter = f;
    _notify();
  }

  void setSort(SavedSort s) {
    if (s == _sort) return;
    _sort = s;
    _notify();
  }

  void togglePast() {
    _pastOpen = !_pastOpen;
    _notify();
  }

  /// Reads what is missing: events not in the Home cache, and my order
  /// for each upcoming saved event (each once per screen visit).
  Future<void> _resolve() async {
    final repo = _repo, uid = _auth.user?.uid;
    // Wait for the Home cache, so cached events are never read twice.
    if (!_bookmarks.loaded || !_discovery.loaded) return;
    if (repo == null || uid == null) {
      _ready = true;
      _notify();
      return;
    }
    final cache = _cache;
    Future<void> once(String key, Future<void> Function() read) =>
        _inFlight.add(key)
        ? read().whenComplete(() => _inFlight.remove(key))
        : Future.value();
    try {
      await Future.wait([
        for (final b in _bookmarks.bookmarks)
          if (!cache.containsKey(b.eventId) && !_fetched.containsKey(b.eventId))
            once(
              'e:${b.eventId}',
              () async =>
                  _fetched[b.eventId] = await repo.fetchEvent(b.eventId),
            ),
      ]);
      await _removeEndedBookmarks();
      await Future.wait([
        for (final i in _upcoming)
          if (!_orders.containsKey(i.id))
            once(
              'o:${i.id}',
              () async => _orders[i.id] = await repo.fetchBooking(uid, i.id),
            ),
      ]);
    } on AppException catch (e) {
      _error = e;
    }
    _ready = true;
    _syncReminders();
    _scheduleAutoRemoval();
    _notify();
  }

  /// Remove only ended/completed events from the bookmark list. Ticket and
  /// booking history is untouched; the repository also decrements the event
  /// bookmark counter in the same batch.
  Future<void> _removeEndedBookmarks() async {
    final now = _clock();
    final ids = <String>[
      for (final item in _all)
        if (SavedLogic.shouldRemoveEndedBookmark(item, now) &&
            !_autoRemoveFailed.contains(item.id) &&
            _autoRemoveInFlight.add(item.id))
          item.id,
    ];
    await Future.wait([for (final id in ids) _removeEndedBookmark(id)]);
  }

  Future<void> _removeEndedBookmark(String id) async {
    try {
      await _bookmarks.remove(id);
      _autoRemoveFailed.remove(id);
    } catch (e) {
      _autoRemoveFailed.add(id);
      _error = e is AppException ? e : AppException.unknown(e);
    } finally {
      _autoRemoveInFlight.remove(id);
    }
  }

  /// Expire a saved bookmark at the event end while the Saved page is open.
  /// On the next visit, the same cleanup runs immediately if it ended earlier.
  void _scheduleAutoRemoval() {
    _autoRemoveTimer?.cancel();
    if (_disposed || !_ready || _repo == null) return;

    final now = _clock();
    DateTime? next;
    for (final item in _all) {
      final event = item.event;
      if (event == null ||
          _autoRemoveFailed.contains(item.id) ||
          _autoRemoveInFlight.contains(item.id)) {
        continue;
      }
      if (SavedLogic.shouldRemoveEndedBookmark(item, now)) {
        next = now;
        break;
      }
      if (next == null || event.endAt.isBefore(next)) next = event.endAt;
    }
    if (next == null) return;
    final delay = next.difference(now);
    _autoRemoveTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      () {
        _autoRemoveTimer = null;
        if (!_disposed) unawaited(_resolve());
      },
    );
  }

  /// Postponed / cancelled since saving → the reminder follows.
  void _syncReminders() {
    for (final i in _all) {
      final e = i.event;
      if (e == null || _reminded.contains(i.id)) continue;
      if (e.startAt != i.bookmark.startAt ||
          e.status == EventStatus.cancelled) {
        _reminded.add(i.id);
        unawaited(_bookmarks.syncReminder(e));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _autoRemoveTimer?.cancel();
    _bookmarks.removeListener(_onChange);
    _discovery.removeListener(_onChange);
    super.dispose();
  }
}
