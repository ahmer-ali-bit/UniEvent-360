import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/app_settings.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/models/payment_models.dart';
import '../data/models/user_model.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/event_details_repository.dart';
import '../data/repositories/payout_repository.dart';
import '../features/booking/logic/booking_logic.dart';
import '../features/event_details/logic/event_details_logic.dart';
import 'auth_provider.dart';

/// M07 — Select Tickets: live event + seats + "my booking", the chosen
/// tier / quantity and the reserve step.
class BookingFlowProvider extends ChangeNotifier {
  BookingFlowProvider({
    required this._eventId,
    required this._auth,
    required this._details,
    required this._bookings,
    required this._settings,
    this._payouts,
    EventModel? initial,
    DateTime Function()? clock,
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final String _eventId;
  final AuthProvider _auth;
  final EventDetailsRepository? _details;
  final BookingRepository? _bookings;
  final PayoutRepository? _payouts;
  final AppSettings Function() _settings;
  final DateTime Function() _clock;

  StreamSubscription<EventModel?>? _eventSub;
  StreamSubscription<Map<String, InventoryModel>>? _invSub;
  StreamSubscription<BookingModel?>? _bookingSub;

  EventModel? _event;
  bool _streamed = false;
  AppException? _error;
  Map<String, InventoryModel> _inventory = const {};
  bool _inventoryReady = false;
  BookingModel? _booking;
  String? _tierId;
  bool _busy = false;
  PayoutAccounts? _payout;
  bool _payoutAsked = false;
  bool _payoutLoaded = false;
  bool _disposed = false;

  UserModel? get user => _auth.user;
  AppSettings get settings => _settings();
  bool get busy => _busy;
  bool get inventoryReady => _inventoryReady;
  BookingModel? get booking => _booking;

  EventModel? get event {
    final e = _event;
    return e != null && EventDetailsLogic.isPublic(e) ? e : null;
  }

  bool get loading => !_streamed && _event == null && _error == null;
  bool get unavailable =>
      (_streamed && event == null) || _error?.code == 'permission-denied';
  AppException? get error => unavailable ? null : _error;

  List<TierStock> get stocks {
    final e = event;
    return e == null ? const [] : EventDetailsLogic.stocks(e, _inventory, user);
  }

  /// Chosen tier, else the first one with seats left.
  TierStock? get selected {
    final all = stocks;
    for (final s in all) {
      if (s.tier.id == _tierId && !s.soldOut) return s;
    }
    for (final s in all) {
      if (!s.soldOut) return s;
    }
    return null;
  }

  /// 1 (one ticket per student) or 0 when sold out.
  int get maxQuantity => BookingLogic.maxQuantity(selected?.left ?? 0);

  BookingQuote? get quote {
    final e = event;
    final s = selected;
    if (e == null || s == null) return null;
    return BookingLogic.quote(user, e, s.tier, BookingLogic.perStudent);
  }

  bool get isLive => settings.paymentMode == PaymentMode.live;

  PriceSummary? get price {
    final e = event;
    return e == null ? null : EventDetailsLogic.price(user, e);
  }

  /// Why the student cannot continue (null = OK).
  String? get blocker {
    final e = event;
    if (e == null) return null;
    final (ok, why) = BookingLogic.canReserve(user, e, now: _clock());
    if (!ok) return why;
    if (selected == null) return 'All tickets are sold out.';
    final q = quote;
    if (isLive && q != null && !q.isFree && _payoutLoaded) {
      if (_payout?.hasAny != true) {
        return "The organizer hasn't added payment accounts yet. "
            'Please try again later.';
      }
    }
    return null;
  }

  /// Ticket, proof under review or a running hold (an expired hold is
  /// freed on the next reserve).
  bool get hasActiveBooking {
    final b = _booking;
    return b != null &&
        (b.isConfirmed || b.isPending || !b.isReservationExpiredAt(_clock()));
  }

  bool get canProceed {
    final q = quote;
    final waitingPayout = isLive && q != null && !q.isFree && !_payoutLoaded;
    return !_busy &&
        _inventoryReady &&
        !hasActiveBooking &&
        blocker == null &&
        maxQuantity > 0 &&
        !waitingPayout;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    final details = _details;
    final uid = user?.uid;
    if (details == null || _disposed) return;
    _cancel();
    _error = null;
    _eventSub = details
        .watchEvent(_eventId)
        .listen(
          (e) {
            _event = e;
            _streamed = true;
            _loadPayout();
            _notify();
          },
          onError: (Object e) {
            _error = ErrorMapper.map(e);
            _notify();
          },
          cancelOnError: true,
        );
    _invSub = details
        .watchInventory(_eventId)
        .listen(
          (m) {
            _inventory = m;
            _inventoryReady = true;
            _notify();
          },
          onError: (Object _) {
            _inventoryReady = false;
            _notify();
          },
        );
    if (uid != null) {
      _bookingSub = details.watchMyBooking(uid: uid, eventId: _eventId).listen((
        b,
      ) {
        _booking = b;
        _notify();
      }, onError: (Object _) {});
    }
  }

  void retry() => start();

  /// Live mode only: can this organizer receive money? (1 read, once)
  Future<void> _loadPayout() async {
    final e = event;
    final repo = _payouts;
    if (!isLive || e == null || _payoutAsked) return;
    _payoutAsked = true;
    try {
      _payout = repo == null ? null : await repo.fetch(e.organizerId);
    } catch (_) {
      _payout = null;
    }
    _payoutLoaded = true;
    _notify();
  }

  void selectTier(String id) {
    if (_tierId == id) return;
    _tierId = id;
    _notify();
  }

  /// Holds the seats. Returns `(bookingId, confirmed)` — free tickets are
  /// confirmed right away. Throws [AppException] with a friendly message.
  Future<(String, bool)?> proceed() async {
    final e = event;
    final s = selected;
    final u = user;
    final repo = _bookings;
    if (_busy || e == null || s == null || u == null || repo == null) {
      return null;
    }
    final free = quote?.isFree ?? false;
    _busy = true;
    _notify();
    try {
      final id = await repo.reserve(
        event: e,
        user: u,
        tierId: s.tier.id,
        quantity: BookingLogic.perStudent,
      );
      if (free) await repo.confirmFree(id);
      return (id, free);
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _cancel() {
    _eventSub?.cancel();
    _invSub?.cancel();
    _bookingSub?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    super.dispose();
  }
}
