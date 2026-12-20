import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/waitlist_repository.dart';
import '../features/waitlist/logic/waitlist_logic.dart';
import 'auth_provider.dart';

/// One card of My Waitlist.
class WaitlistItem {
  const WaitlistItem({
    required this.entry,
    required this.event,
    this.inventory,
    this.position,
  });

  final WaitlistEntry entry;
  final EventModel event;
  final InventoryModel? inventory;
  final int? position;

  String get key => '${entry.eventId}_${entry.uid}';
}

/// M09 — My Waitlist: my places (live), their events, seats and queue
/// numbers, plus Leave / Book Now / Join Again.
class MyWaitlistProvider extends ChangeNotifier {
  MyWaitlistProvider({
    required this._auth,
    required this._repo,
    required this._bookings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final WaitlistRepository? _repo;
  final BookingRepository? _bookings;
  final DateTime Function() _clock;

  StreamSubscription<List<WaitlistEntry>>? _sub;
  final Map<String, (EventModel?, InventoryModel?)> _cards = {};
  final Set<String> _synced = {};
  List<WaitlistEntry> _entries = const [];
  List<WaitlistItem> _items = const [];
  bool _loading = true;
  AppException? _error;
  String? _busyKey;
  int _gen = 0;
  bool _disposed = false;

  List<WaitlistItem> get items => _items;
  bool get loading => _loading;
  AppException? get error => _error;
  String? get busyKey => _busyKey;
  DateTime get now => _clock();

  int get offers => _items
      .where((i) => WaitlistLogic.view(i.entry, now) == WaitlistView.offered)
      .length;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    final uid = _auth.user?.uid, repo = _repo;
    _sub?.cancel();
    if (uid == null || repo == null) {
      _loading = false;
      _notify();
      return;
    }
    _error = null;
    _sub = repo
        .watchMine(uid)
        .listen(
          (list) {
            _entries = list;
            unawaited(_build());
          },
          onError: (Object e) {
            _error = e is AppException ? e : ErrorMapper.map(e);
            _loading = false;
            _notify();
          },
        );
  }

  /// Pull-to-refresh: fresh seats + queue numbers.
  Future<void> refresh() async {
    _cards.clear();
    _synced.clear();
    if (_sub == null || _error != null) {
      _loading = true;
      _notify();
      start();
      return;
    }
    await _build();
  }

  Future<void> _build() async {
    final repo = _repo;
    if (repo == null) return;
    final gen = ++_gen;
    final entries = _entries;
    try {
      final built = await Future.wait(entries.map((e) => _item(repo, e)));
      if (gen != _gen || _disposed) return;
      final t = _clock();
      _items =
          built
              .whereType<WaitlistItem>()
              .where((i) => WaitlistLogic.visible(i.entry, i.event, t))
              .toList()
            ..sort((a, b) {
              final r = _rank(
                WaitlistLogic.view(a.entry, t),
              ).compareTo(_rank(WaitlistLogic.view(b.entry, t)));
              return r != 0 ? r : b.entry.joinedAt.compareTo(a.entry.joinedAt);
            });
      _error = null;
    } catch (e) {
      if (gen != _gen) return;
      _error = e is AppException ? e : ErrorMapper.map(e);
    }
    _loading = false;
    _notify();
    _syncDue();
  }

  /// Offered first, then waiting, then expired.
  static int _rank(WaitlistView v) => switch (v) {
    WaitlistView.offered => 0,
    WaitlistView.waiting => 1,
    WaitlistView.expired => 2,
  };

  Future<WaitlistItem?> _item(WaitlistRepository repo, WaitlistEntry e) async {
    final key = '${e.eventId}_${e.uid}';
    final card = _cards[key] ??= await repo.fetchCard(e.eventId, e.tierId);
    final event = card.$1;
    if (event == null) return null;
    int? pos;
    if (e.isWaiting) {
      try {
        pos = await repo.position(e);
      } catch (_) {}
    }
    return WaitlistItem(
      entry: e,
      event: event,
      inventory: card.$2,
      position: pos,
    );
  }

  /// Once per event and visit: free abandoned holds, pass time-outs on,
  /// offer free seats (no server, so the app does it lazily).
  void _syncDue() {
    final uid = _auth.user?.uid, repo = _bookings;
    if (uid == null || repo == null) return;
    for (final i in _items) {
      if (!WaitlistLogic.isOpen(i.entry) || !_synced.add(i.key)) continue;
      unawaited(
        repo.syncWaitlist(i.entry.eventId, tiers: [i.entry.tierId], by: uid),
      );
    }
  }

  /// The countdown hit 0: show it as expired and pass the seat on.
  void offerTimedOut(WaitlistItem i) {
    final uid = _auth.user?.uid, repo = _bookings;
    _notify();
    if (uid == null || repo == null) return;
    unawaited(repo.syncWaitlist(i.entry.eventId, by: uid));
  }

  Future<T?> _busy<T>(WaitlistItem i, Future<T> Function() run) async {
    if (_busyKey != null) return null;
    _busyKey = i.key;
    _notify();
    try {
      return await run();
    } finally {
      _busyKey = null;
      _notify();
    }
  }

  /// Leave (waiting / offered) or remove an expired card.
  Future<void> leave(WaitlistItem i) async {
    final repo = _repo;
    if (repo == null) return;
    await _busy(i, () => repo.leave(i.entry.eventId, i.entry.uid));
  }

  /// Book Now → `(bookingId, confirmed)`. Throws [AppException].
  Future<(String, bool)?> claim(WaitlistItem i) async {
    final u = _auth.user, repo = _bookings;
    if (u == null || repo == null) return null;
    return _busy(
      i,
      () => repo.claimOffer(event: i.event, user: u, entry: i.entry),
    );
  }

  /// Back to the end of the queue after an expired offer.
  Future<void> rejoin(WaitlistItem i) async {
    final u = _auth.user, repo = _repo;
    if (u == null || repo == null) return;
    await _busy(
      i,
      () => repo.join(
        event: i.event,
        user: u,
        tierId: i.entry.tierId,
        quantity: i.entry.quantity,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
