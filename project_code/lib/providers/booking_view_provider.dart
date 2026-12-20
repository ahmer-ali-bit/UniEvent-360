import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/event_details_repository.dart';
import '../data/repositories/ticket_repository.dart';
import '../data/services/qr_crypto_service.dart';
import '../features/tickets/logic/ticket_logic.dart';

/// M07 / M08 — one booking, its tickets and the event. Opened by booking
/// id (Your Ticket) or by a ticket id (Ticket Details, with self-cancel).
class BookingViewProvider extends ChangeNotifier {
  BookingViewProvider({
    required this._bookings,
    required this._details,
    this._bookingId,
    this._ticketId,
    this._qr,
    this._wallet,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final BookingRepository? _bookings;
  final EventDetailsRepository? _details;
  final String? _ticketId;
  final QrCryptoService? _qr;
  final TicketRepository? _wallet;
  final DateTime Function() _clock;
  String? _bookingId;

  StreamSubscription<BookingModel?>? _bookingSub;
  StreamSubscription<List<TicketModel>>? _ticketSub;
  StreamSubscription<EventModel?>? _eventSub;

  BookingModel? _booking;
  List<TicketModel> _tickets = const [];
  bool _ticketsReady = false;
  EventModel? _event;
  bool _streamed = false;
  AppException? _error;
  final Map<String, String> _qrCache = {};
  String? _cancelling;
  bool _disposed = false;

  BookingModel? get booking => _booking;
  List<TicketModel> get tickets => _tickets;
  bool get ticketsReady => _ticketsReady;
  EventModel? get event => _event;
  bool get loading => !_streamed && _error == null;
  bool get missing => _streamed && _booking == null;
  AppException? get error => _error;
  bool isCancelling(TicketModel t) => _cancelling == t.ticketId;
  DateTime get now => _clock();

  /// (allowed, reason) for the Cancel Ticket action.
  (bool, String?) cancelState(TicketModel t) {
    final b = _booking;
    if (b == null || _wallet == null) return (false, 'Please try again.');
    return TicketLogic.canCancel(t, b, _event, _clock());
  }

  /// Throws [AppException]. Returns the refunded amount (0 when free).
  Future<int> cancel(TicketModel t) async {
    final repo = _wallet;
    final uid = _booking?.userId;
    if (repo == null || uid == null || _cancelling != null) return 0;
    _cancelling = t.ticketId;
    _notify();
    try {
      return await repo.cancelTicket(t.ticketId, uid: uid);
    } finally {
      _cancelling = null;
      _notify();
    }
  }

  /// False when the QR keys are missing from `env.json`.
  bool get qrReady => _qr != null;

  /// Encrypted QR text of [t] (made once per screen).
  String? qrFor(TicketModel t) {
    final qr = _qr;
    if (qr == null) return null;
    return _qrCache[t.ticketId] ??= qr.encode(t.ticketId, t.eventId);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _fail(Object e) {
    _error = ErrorMapper.map(e);
    _notify();
  }

  Future<void> start() async {
    final repo = _bookings;
    if (repo == null || _disposed) return;
    _cancel();
    _error = null;
    _notify();
    var id = _bookingId;
    final ticketId = _ticketId;
    if (id == null && ticketId != null) {
      try {
        id = (await repo.fetchTicket(ticketId))?.bookingId;
      } catch (e) {
        _fail(e);
        return;
      }
      if (id == null) {
        _streamed = true;
        _notify();
        return;
      }
      _bookingId = id;
    }
    if (id == null || _disposed) return;
    _bookingSub = repo
        .watchBooking(id)
        .listen(_onBooking, onError: _fail, cancelOnError: true);
  }

  void _onBooking(BookingModel? b) {
    _booking = b;
    _streamed = true;
    final repo = _bookings;
    if (b != null &&
        (b.isConfirmed || b.refund != null) &&
        _ticketSub == null &&
        repo != null) {
      _ticketSub = repo.watchTickets(b).listen((t) {
        _tickets = t;
        _ticketsReady = true;
        _notify();
      }, onError: _fail);
    }
    final details = _details;
    if (b != null && _eventSub == null && details != null) {
      _eventSub = details.watchEvent(b.eventId).listen((e) {
        _event = e;
        _notify();
      }, onError: (Object _) {});
    }
    _notify();
  }

  void retry() => start();

  void _cancel() {
    _bookingSub?.cancel();
    _ticketSub?.cancel();
    _eventSub?.cancel();
    _bookingSub = null;
    _ticketSub = null;
    _eventSub = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    super.dispose();
  }
}
