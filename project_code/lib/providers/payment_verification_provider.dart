import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide count;
import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/payment_models.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/payout_repository.dart';
import 'auth_provider.dart';

/// M07 — Organizer "Bookings" tab: live payments to check (live list,
/// oldest first) + checked history (paged) + payout account status.
class PaymentVerificationProvider extends ChangeNotifier {
  PaymentVerificationProvider({
    required this._auth,
    required this._bookings,
    this._payouts,
  });

  final AuthProvider _auth;
  final BookingRepository? _bookings;
  final PayoutRepository? _payouts;

  StreamSubscription<List<BookingModel>>? _queueSub;
  List<BookingModel> _queue = const [];
  bool _queueReady = false;
  AppException? _error;

  final List<BookingModel> _history = [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _historyMore = true;
  bool _historyLoading = false;
  bool _historyAsked = false;

  PayoutAccounts? _payout;
  bool _payoutLoaded = false;
  final Set<String> _busy = {};
  bool _disposed = false;

  List<BookingModel> get queue => _queue;
  bool get loading => !_queueReady && _error == null;
  AppException? get error => _error;
  List<BookingModel> get history => List.unmodifiable(_history);
  bool get historyMore => _historyMore;
  bool get historyLoading => _historyLoading;
  bool get historyAsked => _historyAsked;
  PayoutAccounts? get payout => _payout;
  bool get payoutLoaded => _payoutLoaded;
  bool isBusy(String bookingId) => _busy.contains(bookingId);

  String? get _uid => _auth.user?.uid;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    final repo = _bookings;
    final uid = _uid;
    if (repo == null || uid == null || _disposed) return;
    _queueSub?.cancel();
    _error = null;
    _queueSub = repo
        .watchVerificationQueue(uid)
        .listen(
          (list) {
            _queue = list;
            _queueReady = true;
            _notify();
          },
          onError: (Object e) {
            _error = ErrorMapper.map(e);
            _notify();
          },
          cancelOnError: true,
        );
    loadPayout();
  }

  void retry() => start();

  Future<void> loadPayout() async {
    final uid = _uid;
    final repo = _payouts;
    if (uid == null || repo == null) return;
    try {
      _payout = await repo.fetch(uid);
    } catch (_) {
      _payout = null;
    }
    _payoutLoaded = true;
    _notify();
  }

  Future<void> loadHistory({bool refresh = false}) async {
    final repo = _bookings;
    final uid = _uid;
    if (repo == null || uid == null || _historyLoading) return;
    if (!refresh && !_historyMore) return;
    if (refresh) {
      _history.clear();
      _cursor = null;
      _historyMore = true;
    }
    _historyAsked = true;
    _historyLoading = true;
    _notify();
    try {
      final page = await repo.fetchVerified(uid, startAfter: _cursor);
      _history.addAll(page.items);
      _cursor = page.lastDoc;
      _historyMore = page.hasMore;
    } catch (_) {
      _historyMore = false;
    } finally {
      _historyLoading = false;
      _notify();
    }
  }

  Future<void> _act(String id, Future<void> Function(String uid) run) async {
    final uid = _uid;
    if (uid == null || _busy.contains(id)) return;
    _busy.add(id);
    _notify();
    try {
      await run(uid);
      if (_historyAsked) unawaited(loadHistory(refresh: true));
    } finally {
      _busy.remove(id);
      _notify();
    }
  }

  /// Throws [AppException] on failure.
  Future<void> approve(BookingModel b) => _act(b.id, (uid) async {
    await _bookings?.approve(b.id, verifierId: uid);
  });

  Future<void> reject(BookingModel b, String reason) => _act(b.id, (uid) async {
    await _bookings?.reject(b.id, verifierId: uid, reason: reason);
  });

  @override
  void dispose() {
    _disposed = true;
    _queueSub?.cancel();
    super.dispose();
  }
}
