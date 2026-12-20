import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/repositories/inventory_repository.dart';
import '../features/inventory/logic/inventory_logic.dart';
import 'auth_provider.dart';

/// M20 — All Bookings of one event: filter chips, local search,
/// 20 per page, the count / money line and the row actions.
class EventBookingsProvider extends ChangeNotifier {
  EventBookingsProvider({
    required this._auth,
    required this._repository,
    required this.eventId,
    EventModel? initial,
  }) : _event = initial;

  final AuthProvider _auth;
  final InventoryRepository? _repository;
  final String eventId;

  EventModel? _event;
  BookingFilter _filter = BookingFilter.all;
  String _query = '';
  List<BookingModel> _items = const [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loaded = false;
  bool _loadingMore = false;
  BookingSummary? _summary;
  AppException? _error;
  final Set<String> _busy = {};
  int _token = 0;
  bool _disposed = false;

  EventModel? get event => _event;
  BookingFilter get filter => _filter;
  String get query => _query;
  bool get loaded => _loaded;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  BookingSummary? get summary => _summary;
  AppException? get error => _error;
  bool isBusy(String id) => _busy.contains(id);

  List<BookingModel> get items => [
    for (final b in _items)
      if (InventoryLogic.matches(b, _query)) b,
  ];

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    final repo = _repository;
    if (repo == null) {
      _loaded = true;
      _notify();
      return;
    }
    if (_event == null) {
      try {
        _event = await repo.watchEvent(eventId).first;
      } catch (e, st) {
        _error = ErrorMapper.map(e, st);
        _loaded = true;
        _notify();
        return;
      }
    }
    await reload();
  }

  Future<void> setFilter(BookingFilter f) async {
    if (f == _filter) return;
    _filter = f;
    await reload();
  }

  void setQuery(String q) {
    _query = q;
    _notify();
  }

  /// First page + summary of the current filter.
  Future<void> reload() async {
    final repo = _repository, e = _event;
    if (repo == null || e == null) {
      _loaded = true;
      _notify();
      return;
    }
    final token = ++_token;
    _loaded = false;
    _error = null;
    _summary = null;
    _notify();
    try {
      final page = await repo.fetchBookings(event: e, filter: _filter);
      if (token != _token) return;
      _items = page.items;
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (err, st) {
      if (token == _token) _error = ErrorMapper.map(err, st);
    } finally {
      if (token == _token) {
        _loaded = true;
        _notify();
      }
    }
    try {
      final s = await repo.summary(e, _filter);
      if (token != _token) return;
      _summary = s;
      _notify();
    } catch (_) {}
  }

  Future<void> loadMore() async {
    final repo = _repository, e = _event;
    if (repo == null || e == null || !_hasMore || _loadingMore) return;
    final token = _token;
    _loadingMore = true;
    _notify();
    try {
      final page = await repo.fetchBookings(
        event: e,
        filter: _filter,
        startAfter: _cursor,
      );
      if (token != _token) return;
      _items = [..._items, ...page.items];
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (err, st) {
      if (token == _token) _error = ErrorMapper.map(err, st);
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  Future<List<TicketModel>> tickets(BookingModel b) async =>
      await _repository?.fetchTickets(b) ?? const [];

  /// Cancel without money back, then refresh the list.
  Future<void> cancel(BookingModel b, String reason) async {
    final repo = _repository, staff = _auth.user;
    if (repo == null || staff == null || _busy.contains(b.id)) return;
    _busy.add(b.id);
    _notify();
    try {
      await repo.close(
        bookingId: b.id,
        staff: staff,
        amount: 0,
        reason: reason,
      );
    } finally {
      _busy.remove(b.id);
      _notify();
    }
    await reload();
  }

  /// The ticket again in the student's app (linked accounts only).
  Future<void> resend(BookingModel b) async {
    final repo = _repository, staff = _auth.user;
    if (repo == null || staff == null) return;
    await repo.resendTicket(b, staff);
  }

  /// Paid money is still with the organizer.
  bool canRefund(BookingModel b) =>
      b.status == BookingStatus.confirmed && InventoryLogic.maxRefund(b) > 0;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
