import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/repositories/inventory_repository.dart';
import '../features/inventory/logic/inventory_logic.dart';
import 'auth_provider.dart';

/// M20 — Process Refund (`/o/booking/:bookingId/refund`): the booking,
/// its event and tickets, then ONE refund transaction.
class RefundProvider extends ChangeNotifier {
  RefundProvider({
    required this._auth,
    required this._repository,
    required this.bookingId,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final InventoryRepository? _repository;
  final String bookingId;
  final DateTime Function() _clock;

  BookingModel? _booking;
  EventModel? _event;
  List<TicketModel> _tickets = const [];
  bool _loaded = false;
  bool _saving = false;
  AppException? _error;
  bool _disposed = false;

  BookingModel? get booking => _booking;
  EventModel? get event => _event;
  List<TicketModel> get tickets => _tickets;
  bool get loaded => _loaded;
  bool get saving => _saving;
  AppException? get error => _error;

  int get max => switch (_booking) {
    final b? => InventoryLogic.maxRefund(b),
    null => 0,
  };

  /// `(true, null)` when the refund can go ahead.
  (bool, String?) get allowed => switch (_booking) {
    final b? => InventoryLogic.canRefund(b, _event, _tickets, _clock()),
    null => (false, 'Booking not found.'),
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final repo = _repository;
    if (repo == null) {
      _loaded = true;
      _notify();
      return;
    }
    _loaded = false;
    _error = null;
    _notify();
    try {
      final b = await repo.fetchBooking(bookingId);
      _booking = b;
      if (b != null) {
        final r = await Future.wait<Object?>([
          repo.watchEvent(b.eventId).first,
          repo.fetchTickets(b),
        ]);
        _event = r[0] as EventModel?;
        _tickets = r[1] as List<TicketModel>;
      }
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      _loaded = true;
      _notify();
    }
  }

  Future<BookingStatus?> submit({
    required int amount,
    required RefundReason reason,
    String? note,
  }) async {
    final repo = _repository, staff = _auth.user;
    if (repo == null || staff == null || _saving) return null;
    _saving = true;
    _notify();
    try {
      return await repo.close(
        bookingId: bookingId,
        staff: staff,
        amount: amount,
        reason: reason.label,
        note: note,
      );
    } finally {
      _saving = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
