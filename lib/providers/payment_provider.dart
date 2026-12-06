import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/app_settings.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/payment_models.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/event_details_repository.dart';
import '../data/repositories/payout_repository.dart';
import '../data/services/payment_gateway.dart';
import '../features/booking/logic/booking_logic.dart';

/// M07 — Payment: the live booking (countdown), the event (summary) and
/// either the sandbox checkout or the live "pay the organizer" proof.
class PaymentProvider extends ChangeNotifier {
  PaymentProvider({
    required this._bookingId,
    required this._bookings,
    required this._details,
    required this._settings,
    this._payouts,
    this._gateway = const SandboxPaymentGateway(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String _bookingId;
  final BookingRepository? _bookings;
  final EventDetailsRepository? _details;
  final PayoutRepository? _payouts;
  final PaymentGateway _gateway;
  final AppSettings Function() _settings;
  final DateTime Function() _clock;

  StreamSubscription<BookingModel?>? _bookingSub;
  StreamSubscription<EventModel?>? _eventSub;

  BookingModel? _booking;
  bool _streamed = false;
  AppException? _error;
  EventModel? _event;
  PayoutAccounts? _payout;
  bool _payoutLoaded = false;
  PaymentMethod? _method;
  bool _busy = false;
  PaymentResult? _unconfirmed;
  bool _disposed = false;

  String get bookingId => _bookingId;
  BookingModel? get booking => _booking;
  EventModel? get event => _event;
  PayoutAccounts? get payout => _payout;
  bool get payoutLoaded => _payoutLoaded;
  bool get busy => _busy;
  bool get loading => !_streamed && _error == null;
  bool get missing => _streamed && _booking == null;
  AppException? get error => _error;
  DateTime get now => _clock();

  /// Gateway said "paid" but saving failed (e.g. network) → retry button.
  PaymentResult? get unconfirmed => _unconfirmed;

  bool get isLive => _settings().paymentMode == PaymentMode.live;

  PaymentStage? get stage {
    final b = _booking;
    return b == null ? null : BookingLogic.stage(b, _clock());
  }

  List<PaymentMethod> get methods =>
      isLive ? (_payout?.methods ?? const []) : BookingLogic.sandboxMethods;

  PaymentMethod? get method {
    final m = _method;
    final all = methods;
    if (m != null && all.contains(m)) return m;
    return all.isEmpty ? null : all.first;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    final repo = _bookings;
    if (repo == null || _disposed) return;
    _bookingSub?.cancel();
    _error = null;
    _bookingSub = repo
        .watchBooking(_bookingId)
        .listen(
          (b) {
            _booking = b;
            _streamed = true;
            if (b != null) _watchEvent(b.eventId);
            _notify();
          },
          onError: (Object e) {
            _error = ErrorMapper.map(e);
            _notify();
          },
          cancelOnError: true,
        );
  }

  void retry() => start();

  void _watchEvent(String eventId) {
    final details = _details;
    if (_eventSub != null || details == null) return;
    _eventSub = details.watchEvent(eventId).listen((e) {
      _event = e;
      _notify();
      _loadPayout();
    }, onError: (Object _) {});
  }

  Future<void> _loadPayout() async {
    final b = _booking;
    final repo = _payouts;
    if (!isLive || _payoutLoaded || b == null || b.organizerId == null) return;
    _payoutLoaded = true;
    try {
      _payout = repo == null ? null : await repo.fetch(b.organizerId!);
    } catch (_) {
      _payout = null;
    }
    _notify();
  }

  void selectMethod(PaymentMethod m) {
    _method = m;
    _notify();
  }

  /// Sandbox: charge the test account, then confirm. Returns the gateway
  /// result (failures are shown on the result page). Throws
  /// [AppException] when saving fails.
  Future<PaymentResult?> paySandbox(String account) async {
    final b = _booking;
    final m = method;
    final repo = _bookings;
    if (_busy || b == null || m == null || repo == null) return null;
    _busy = true;
    _notify();
    try {
      final result = await _gateway.pay(
        PaymentRequest(
          bookingId: b.id,
          amount: b.total,
          method: m,
          account: account,
        ),
      );
      if (result.success) {
        _unconfirmed = result;
        await repo.confirmSandbox(
          b.id,
          method: m,
          transactionId: result.transactionId,
        );
        _unconfirmed = null;
      }
      return result;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Retries the confirm with the stored successful result (idempotent).
  Future<void> finalize() async {
    final r = _unconfirmed;
    final m = method;
    final repo = _bookings;
    if (_busy || r == null || m == null || repo == null) return;
    _busy = true;
    _notify();
    try {
      await repo.confirmSandbox(
        _bookingId,
        method: m,
        transactionId: r.transactionId,
      );
      _unconfirmed = null;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Live: proof of a direct transfer to the organizer.
  Future<void> submitProof({
    required String payerName,
    required String payerAccount,
    required String reference,
    required XFile receipt,
  }) async {
    final m = method;
    final repo = _bookings;
    if (_busy || m == null || repo == null) return;
    _busy = true;
    _notify();
    try {
      await repo.submitProof(
        bookingId: _bookingId,
        method: m,
        payerName: payerName,
        payerAccount: payerAccount,
        reference: reference,
        receipt: receipt,
      );
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> cancel() async {
    final repo = _bookings;
    if (_busy || repo == null) return;
    _busy = true;
    _notify();
    try {
      await repo.cancel(_bookingId);
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Timer reached 0 → seats back (best effort; others may free them too).
  Future<void> expire() async {
    try {
      await _bookings?.expire(_bookingId);
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _bookingSub?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}
