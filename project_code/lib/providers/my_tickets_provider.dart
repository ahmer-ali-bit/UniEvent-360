import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide count;
import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/repositories/ticket_repository.dart';
import '../features/tickets/logic/ticket_logic.dart';
import 'auth_provider.dart';

class _TabState {
  final List<TicketModel> items = [];
  DocumentSnapshot<Map<String, dynamic>>? cursor;
  bool hasMore = true;
  bool loading = false;
  bool loaded = false;
  AppException? error;

  void reset() {
    items.clear();
    cursor = null;
    hasMore = true;
    loaded = false;
    error = null;
  }
}

/// M08 — Student "Tickets" tab: 3 paged tabs (20 per page) grouped by
/// booking, server counts, search, open orders and each card's event.
class MyTicketsProvider extends ChangeNotifier {
  MyTicketsProvider({
    required this._auth,
    required this._repo,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final TicketRepository? _repo;
  final DateTime Function() _clock;

  final Map<TicketTab, _TabState> _tabs = {
    for (final t in TicketTab.values) t: _TabState(),
  };
  TicketTab _tab = TicketTab.upcoming;
  Map<TicketTab, int>? _counts;
  final Map<String, EventModel?> _events = {};
  List<BookingModel> _orders = const [];
  StreamSubscription<List<BookingModel>>? _ordersSub;
  String _query = '';
  bool _disposed = false;

  String? get _uid => _auth.user?.uid;
  _TabState get _now => _tabs[_tab]!;

  TicketTab get tab => _tab;
  String get query => _query;
  DateTime get now => _clock();
  bool get loading => _now.loading && _now.items.isEmpty;
  bool get loadingMore => _now.loading && _now.items.isNotEmpty;
  bool get hasMore => _now.hasMore;
  AppException? get error => _now.items.isEmpty ? _now.error : null;
  int? countOf(TicketTab t) => _counts?[t];
  EventModel? eventOf(String id) => _events[id];

  List<TicketGroup> get groups => [
    for (final g in TicketLogic.group(_now.items))
      if (TicketLogic.matches(g, _query)) g,
  ];

  /// Unpaid holds that are still running + payments under review.
  List<BookingModel> get orders => [
    for (final b in _orders)
      if (b.isPending ||
          (b.status == BookingStatus.reserved &&
              (b.reservedUntil?.isAfter(_clock()) ?? false)))
        b,
  ];

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    final repo = _repo;
    final uid = _uid;
    if (_disposed) return;
    if (repo == null || uid == null) {
      for (final s in _tabs.values) {
        s
          ..hasMore = false
          ..loaded = true;
      }
      _notify();
      return;
    }
    _ordersSub?.cancel();
    _ordersSub = repo.watchOpenOrders(uid).listen((list) {
      _orders = list;
      _notify();
    }, onError: (Object _) {});
    unawaited(refresh());
  }

  /// Pull to refresh: counts + the open tab again (others reload on visit).
  Future<void> refresh() async {
    for (final s in _tabs.values) {
      if (!s.loading) s.reset();
    }
    await Future.wait([_loadCounts(), _load(_tab)]);
  }

  void setTab(TicketTab t) {
    if (t == _tab) return;
    _tab = t;
    _notify();
    if (!_now.loaded) unawaited(_load(t));
  }

  void search(String q) {
    if (q == _query) return;
    _query = q;
    _notify();
  }

  Future<void> loadMore() => _load(_tab);

  Future<void> _load(TicketTab t) async {
    final repo = _repo;
    final uid = _uid;
    final s = _tabs[t]!;
    if (repo == null || uid == null || s.loading || !s.hasMore) return;
    s
      ..loading = true
      ..error = null;
    _notify();
    try {
      final page = await repo.fetchTickets(uid, t, startAfter: s.cursor);
      s.items.addAll(page.items);
      s
        ..cursor = page.lastDoc
        ..hasMore = page.hasMore;
      unawaited(_loadEvents(page.items));
    } catch (e) {
      s.error = ErrorMapper.map(e);
    } finally {
      s
        ..loading = false
        ..loaded = true;
      _notify();
    }
  }

  Future<void> _loadCounts() async {
    final repo = _repo;
    final uid = _uid;
    if (repo == null || uid == null) return;
    try {
      _counts = await repo.counts(uid);
      _notify();
    } catch (_) {
      // Offline: counts stay as they were.
    }
  }

  Future<void> _loadEvents(List<TicketModel> tickets) async {
    final repo = _repo;
    if (repo == null) return;
    final ids = {
      for (final t in tickets)
        if (!_events.containsKey(t.eventId)) t.eventId,
    };
    if (ids.isEmpty) return;
    await Future.wait([
      for (final id in ids)
        repo
            .fetchEvent(id)
            .then((e) => _events[id] = e)
            .catchError((Object _) => null),
    ]);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _ordersSub?.cancel();
    super.dispose();
  }
}
