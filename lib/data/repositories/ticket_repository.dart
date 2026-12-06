import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/router/route_names.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../../features/tickets/logic/ticket_logic.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import 'base_repository.dart';
import 'notification_repository.dart';
import 'stats_repository.dart';
import 'waitlist_repository.dart';

/// M08 — the student's QR wallet: paged tabs, server counts, open orders
/// and self-cancel (ticket + booking + seat + counter in ONE transaction,
/// checked by `firestore.rules`). The freed seat goes to the waitlist.
class TicketRepository extends BaseRepository {
  TicketRepository({
    super.firestore,
    StatsRepository? stats,
    NotificationRepository? notifications,
    WaitlistRepository? waitlist,
    DateTime Function()? clock,
  }) : _stats = stats ?? StatsRepository(firestore: firestore),
       _notifications =
           notifications ?? NotificationRepository(firestore: firestore),
       _waitlist =
           waitlist ??
           WaitlistRepository(
             firestore: firestore,
             notifications: notifications,
             clock: clock,
           ),
       _clock = clock ?? DateTime.now;

  final StatsRepository _stats;
  final NotificationRepository _notifications;
  final WaitlistRepository _waitlist;
  final DateTime Function() _clock;

  static const _shown = ['active', 'used'];
  static const _gone = ['cancelled', 'refunded'];

  static AppException _fail(String message) =>
      AppException('validation', message);

  /// Indexes: `userId ASC, status ASC, eventStartAt ASC|DESC`.
  Query<Map<String, dynamic>> _tab(String uid, TicketTab tab) {
    final base = db
        .collection(FirestorePaths.tickets)
        .where('userId', isEqualTo: uid);
    final cut = Timestamp.fromDate(TicketLogic.pastCutoff(_clock()));
    return switch (tab) {
      TicketTab.upcoming =>
        base
            .where('status', whereIn: _shown)
            .where('eventStartAt', isGreaterThanOrEqualTo: cut)
            .orderBy('eventStartAt'),
      TicketTab.past =>
        base
            .where('status', whereIn: _shown)
            .where('eventStartAt', isLessThan: cut)
            .orderBy('eventStartAt', descending: true),
      TicketTab.cancelled =>
        base
            .where('status', whereIn: _gone)
            .orderBy('eventStartAt', descending: true),
    };
  }

  Future<PageResult<TicketModel>> fetchTickets(
    String uid,
    TicketTab tab, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: _tab(uid, tab),
    fromMap: TicketModel.fromMap,
    startAfter: startAfter,
  );

  /// One `count()` per tab (1 read each).
  Future<Map<TicketTab, int>> counts(String uid) async {
    final n = await Future.wait([
      for (final t in TicketTab.values) count(_tab(uid, t)),
    ]);
    return {for (final (i, t) in TicketTab.values.indexed) t: n[i]};
  }

  /// Live date / cover / status of a ticket's event (cache first offline).
  Future<EventModel?> fetchEvent(String id) => safeCall(() async {
    final s = await db.doc(FirestorePaths.event(id)).get();
    final data = s.data();
    return data == null ? null : EventModel.fromMap(data, s.id);
  });

  /// Unpaid holds + live payments under review (shown above the tabs).
  Stream<List<BookingModel>> watchOpenOrders(String uid) => safeStream(
    db
        .collection(FirestorePaths.bookings)
        .where('userId', isEqualTo: uid)
        .where(
          'status',
          whereIn: [BookingStatus.reserved.value, BookingStatus.pending.value],
        )
        .snapshots()
        .map(
          (s) =>
              s.docs.map((d) => BookingModel.fromMap(d.data(), d.id)).toList(),
        ),
  );

  /// Cancels one unused ticket. Paid (sandbox) → `refunded`, free →
  /// `cancelled`; the last seat closes the booking. Returns the refund.
  Future<int> cancelTicket(String ticketId, {required String uid}) =>
      safeCall(() async {
        late TicketModel ticket;
        final refund = await db.runTransaction((tx) async {
          final tRef = db.doc(FirestorePaths.ticket(ticketId));
          final tSnap = await tx.get(tRef);
          final tData = tSnap.data();
          if (tData == null) throw _fail('Ticket not found.');
          final t = TicketModel.fromMap(tData, tSnap.id);
          if (t.userId != uid) throw _fail('This is not your ticket.');
          final bRef = db.doc(FirestorePaths.booking(t.bookingId));
          final eRef = db.doc(FirestorePaths.event(t.eventId));
          final bSnap = await tx.get(bRef);
          final eSnap = await tx.get(eRef);
          final bData = bSnap.data();
          final eData = eSnap.data();
          if (bData == null) throw _fail('Booking not found.');
          final b = BookingModel.fromMap(bData, bSnap.id);
          final e = eData == null ? null : EventModel.fromMap(eData, eSnap.id);
          final (ok, why) = TicketLogic.canCancel(t, b, e, _clock());
          if (!ok) throw _fail(why ?? 'This ticket cannot be cancelled.');

          final n = ((bData['cancelledSeats'] as num?) ?? 0).toInt() + 1;
          final last = n >= b.quantity;
          final paid = t.price > 0;
          final now = FieldValue.serverTimestamp();
          tx.update(tRef, {
            'status':
                (paid ? TicketStatus.refunded : TicketStatus.cancelled).value,
          });
          tx.update(bRef, {
            'status':
                (!last
                        ? BookingStatus.confirmed
                        : b.total > 0
                        ? BookingStatus.refunded
                        : BookingStatus.cancelled)
                    .value,
            'cancelledSeats': n,
            'lastCancelledTicketId': ticketId,
            'refund': {
              'amount': n * b.unitPrice,
              'reason': 'User cancelled',
              'note': null,
              'processedBy': uid,
              'processedAt': now,
            },
            'updatedAt': now,
          });
          tx.update(db.doc(FirestorePaths.inventoryTier(t.eventId, t.tierId)), {
            'sold': FieldValue.increment(-1),
            'onlineSold': FieldValue.increment(-1),
            'opId': ticketId,
            'updatedAt': now,
          });
          tx.update(eRef, {
            'counters.bookings': FieldValue.increment(-1),
            'lastBookingId': b.id,
          });
          if (paid) _stats.incrementInTransaction(tx, refunds: t.price);
          ticket = t;
          return t.price;
        });
        if (refund > 0) await _notifyRefund(ticket, refund, uid);
        await _waitlist.offerNext(ticket.eventId, ticket.tierId, by: uid);
        return refund;
      });

  /// A bonus: never fails the cancel.
  Future<void> _notifyRefund(TicketModel t, int amount, String uid) async {
    final d = NotificationFactory.refundProcessed(
      eventTitle: t.eventTitle,
      bookingId: t.bookingId,
      amount: amount,
    );
    try {
      await _notifications.create(
        userId: uid,
        title: d.title,
        body: d.body,
        type: d.type,
        category: d.category,
        createdBy: uid,
        route: RouteNames.ticket(t.ticketId),
      );
    } catch (_) {}
  }
}
