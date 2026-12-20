import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/id_generator.dart';
import '../../features/booking/logic/booking_logic.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../models/app_settings.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/user_model.dart';
import '../services/cloudinary_service.dart';
import 'base_repository.dart';
import 'notification_repository.dart';
import 'stats_repository.dart';
import 'waitlist_repository.dart';

/// M07 — race-safe booking engine (no server). Every step is ONE
/// transaction over booking + hold + seats, checked by `firestore.rules`:
/// reserve → (sandbox pay | free) confirm, or live proof → organizer
/// approve / reject. Seats always come back when a hold is released,
/// and every released seat is first offered to the waitlist (M09).
class BookingRepository extends BaseRepository {
  BookingRepository({
    super.firestore,
    StatsRepository? stats,
    NotificationRepository? notifications,
    WaitlistRepository? waitlist,
    this._cloudinary,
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
  final CloudinaryService? _cloudinary;
  final DateTime Function() _clock;

  DocumentReference<Map<String, dynamic>> _ref(String path) => db.doc(path);

  static AppException _fail(String message) =>
      AppException('validation', message);

  static BookingModel _booking(DocumentSnapshot<Map<String, dynamic>> s) {
    final data = s.data();
    if (data == null) throw _fail('Booking not found.');
    return BookingModel.fromMap(data, s.id);
  }

  // ───────────────────────── Read ─────────────────────────

  Stream<BookingModel?> watchBooking(String id) => safeStream(
    _ref(FirestorePaths.booking(id)).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : BookingModel.fromMap(data, s.id);
    }),
  );

  /// Tickets of one order (equality filters only → no composite index).
  Stream<List<TicketModel>> watchTickets(BookingModel b) => safeStream(
    db
        .collection(FirestorePaths.tickets)
        .where('userId', isEqualTo: b.userId)
        .where('bookingId', isEqualTo: b.id)
        .snapshots()
        .map(
          (s) =>
              s.docs.map((d) => TicketModel.fromMap(d.data(), d.id)).toList()
                ..sort((a, c) => a.seat.compareTo(c.seat)),
        ),
  );

  Future<TicketModel?> fetchTicket(String ticketId) => safeCall(() async {
    final s = await _ref(FirestorePaths.ticket(ticketId)).get();
    final data = s.data();
    return data == null ? null : TicketModel.fromMap(data, s.id);
  });

  /// Organizer: live payments waiting for a check (oldest first).
  /// Index: `organizerId ASC, status ASC, updatedAt ASC`.
  Stream<List<BookingModel>> watchVerificationQueue(String organizerId) =>
      safeStream(
        db
            .collection(FirestorePaths.bookings)
            .where('organizerId', isEqualTo: organizerId)
            .where('status', isEqualTo: BookingStatus.pending.value)
            .orderBy('updatedAt')
            .limit(50)
            .snapshots()
            .map(
              (s) => s.docs
                  .map((d) => BookingModel.fromMap(d.data(), d.id))
                  .toList(),
            ),
      );

  /// Organizer: checked live payments, newest first (20 per page).
  /// Index: `organizerId ASC, paymentMode ASC, status ASC, updatedAt DESC`.
  Future<PageResult<BookingModel>> fetchVerified(
    String organizerId, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: db
        .collection(FirestorePaths.bookings)
        .where('organizerId', isEqualTo: organizerId)
        .where('paymentMode', isEqualTo: PaymentMode.live.value)
        .where(
          'status',
          whereIn: [
            BookingStatus.confirmed.value,
            BookingStatus.rejected.value,
          ],
        )
        .orderBy('updatedAt', descending: true),
    fromMap: BookingModel.fromMap,
    startAfter: startAfter,
  );

  // ───────────────────────── Reserve ─────────────────────────

  /// Holds [quantity] seats for [settings] hold minutes and returns the
  /// booking id. Frees abandoned holds of this event first.
  /// [fromWaitlist]: the seats come from the student's waitlist offer
  /// (`heldForWaitlist`), which becomes `converted` in the same write.
  Future<String> reserve({
    required EventModel event,
    required UserModel user,
    required String tierId,
    required int quantity,
    bool fromWaitlist = false,
  }) => safeCall(() async {
    final (ok, why) = BookingLogic.canReserve(user, event, now: _clock());
    if (!ok) throw _fail(why ?? 'Booking is not open.');
    await releaseExpiredHolds(event.id, by: user.uid);
    final id = BookingLogic.bookingId(event.id, user.uid);
    await db.runTransaction((tx) async {
      final now = _clock();
      final settingsSnap = await tx.get(_ref(FirestorePaths.settingsApp));
      final eventSnap = await tx.get(_ref(FirestorePaths.event(event.id)));
      final invRef = _ref(FirestorePaths.inventoryTier(event.id, tierId));
      final invSnap = await tx.get(invRef);
      final bookingRef = _ref(FirestorePaths.booking(id));
      final bookingSnap = await tx.get(bookingRef);
      final holdRef = _ref(FirestorePaths.hold(event.id, user.uid));
      final holdSnap = await tx.get(holdRef);
      final entryRef = _ref(FirestorePaths.waitlistEntry(event.id, user.uid));
      final entryData = fromWaitlist ? (await tx.get(entryRef)).data() : null;

      final raw = eventSnap.data();
      if (raw == null) throw _fail('This event is no longer available.');
      final e = EventModel.fromMap(raw, eventSnap.id);
      final (open, reason) = BookingLogic.canReserve(user, e, now: now);
      if (!open) throw _fail(reason ?? 'Booking is not open.');
      if (bookingSnap.exists) {
        final old = _booking(bookingSnap);
        if (old.isConfirmed) {
          throw _fail('You already have tickets for this event.');
        }
        if (old.isPending) {
          throw _fail('Your payment for this event is being verified.');
        }
      }
      if (holdSnap.exists) {
        throw _fail('Your seats are already on hold. Complete the payment.');
      }
      final tier = e.tiers[tierId];
      final invData = invSnap.data();
      if (tier == null || invData == null) {
        throw _fail('This ticket type is not available.');
      }
      final inv = InventoryModel.fromMap(invData, invSnap.id);
      final settings = AppSettings.fromMap(settingsSnap.data() ?? const {});
      if (fromWaitlist) {
        final entry = entryData == null
            ? null
            : WaitlistEntry.fromMap(entryData, user.uid);
        if (entry == null || !entry.isOfferActiveAt(now)) {
          throw AppException('expired', 'Your waitlist offer has expired.');
        }
        if (entry.tierId != tierId ||
            entry.quantity != quantity ||
            inv.heldForWaitlist < quantity) {
          throw _fail('This waitlist offer is no longer valid.');
        }
      } else {
        if (inv.available <= 0) throw _fail('${tier.name} is sold out.');
        if (quantity != BookingLogic.maxQuantity(inv.available)) {
          throw _fail('Only one ticket per student.');
        }
      }
      final quote = BookingLogic.quote(user, e, tier, quantity);
      final until = now.add(
        Duration(
          minutes: BookingLogic.holdMinutes(settings.reservationHoldMinutes),
        ),
      );
      final booking = BookingModel(
        id: id,
        bookingCode: IdGenerator.bookingCode(now: now),
        orderId: IdGenerator.uuid(),
        userId: user.uid,
        organizerId: e.organizerId,
        holderName: user.name,
        holderRoll: user.rollNumber,
        eventId: e.id,
        eventTitle: e.title,
        eventStartAt: e.startAt,
        venueName: e.venueName,
        tierId: tier.id,
        tierName: tier.name,
        quantity: quantity,
        pricingType: quote.type,
        unitPrice: quote.unitPrice,
        total: quote.total,
        paymentMethod: quote.isFree
            ? PaymentMethod.free
            : PaymentMethod.sandbox,
        paymentMode: quote.isFree ? PaymentMode.offline : settings.paymentMode,
        reservedUntil: until,
        fromWaitlist: fromWaitlist,
        createdAt: now,
      );
      tx.set(bookingRef, {
        ...booking.toCreateMap(),
        // Copied as stored so the rules' equality checks always match.
        'eventStartAt': raw['startAt'],
      });
      tx.set(holdRef, {
        'tierId': tier.id,
        'quantity': quantity,
        'until': Timestamp.fromDate(until),
        'verifying': false,
      });
      tx.update(invRef, {
        'sold': inv.sold + quantity,
        'onlineSold': inv.onlineSold + quantity,
        if (fromWaitlist) 'heldForWaitlist': inv.heldForWaitlist - quantity,
        'opId': user.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (fromWaitlist) {
        tx.update(entryRef, {'status': WaitlistStatus.converted.value});
      }
    });
    return id;
  });

  /// M09 — Book Now on a waitlist offer: reserve the offered seats (free
  /// tickets are confirmed at once). Returns `(bookingId, confirmed)`.
  Future<(String, bool)> claimOffer({
    required EventModel event,
    required UserModel user,
    required WaitlistEntry entry,
  }) => safeCall(() async {
    final tier = event.tiers[entry.tierId];
    if (tier == null) throw _fail('This ticket type is not available.');
    final free = BookingLogic.quote(user, event, tier, entry.quantity).isFree;
    final id = await reserve(
      event: event,
      user: user,
      tierId: entry.tierId,
      quantity: entry.quantity,
      fromWaitlist: true,
    );
    if (free) await confirmFree(id);
    return (id, free);
  });

  /// M09 — lazy queue upkeep for one event: frees abandoned holds, passes
  /// timed-out offers on and offers free seats of [tiers]. Never throws.
  Future<void> syncWaitlist(
    String eventId, {
    Iterable<String> tiers = const [],
    required String by,
  }) async {
    await releaseExpiredHolds(eventId, by: by);
    await _waitlist.refresh(eventId, tiers: tiers, by: by);
  }

  /// Lazy cleanup (no server): frees up to 10 expired, unpaid holds of
  /// this event, then offers those seats to the waitlist. Best effort —
  /// a failed release is simply skipped.
  Future<void> releaseExpiredHolds(String eventId, {String by = ''}) async {
    final tiers = <String>{};
    try {
      final snap = await db
          .collection(FirestorePaths.eventHolds(eventId))
          .where('until', isLessThanOrEqualTo: Timestamp.fromDate(_clock()))
          .limit(10)
          .get();
      for (final d in snap.docs) {
        if (d.data()['verifying'] == true) continue;
        try {
          final tier = await db.runTransaction<String?>((tx) async {
            final h = await tx.get(d.reference);
            final data = h.data();
            if (data == null || data['verifying'] == true) return null;
            await _releaseSeats(tx, eventId, h.id, data);
            return data['tierId'] as String?;
          });
          if (tier != null) tiers.add(tier);
        } catch (_) {}
      }
    } catch (_) {}
    for (final t in tiers) {
      await _waitlist.offerNext(eventId, t, by: by);
    }
  }

  /// Seats of a hold back to the pool (reads first, then writes).
  Future<void> _releaseSeats(
    Transaction tx,
    String eventId,
    String holderId,
    Map<String, dynamic> hold,
  ) async {
    final tierId = hold['tierId'] as String? ?? '';
    final q = (hold['quantity'] as num?)?.toInt() ?? 0;
    final invRef = _ref(FirestorePaths.inventoryTier(eventId, tierId));
    final inv = InventoryModel.fromMap(
      (await tx.get(invRef)).data() ?? const {},
      tierId,
    );
    tx.delete(_ref(FirestorePaths.hold(eventId, holderId)));
    tx.update(invRef, {
      'sold': inv.sold - q,
      'onlineSold': inv.onlineSold - q,
      'opId': holderId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ───────────────────────── Cancel / expire ─────────────────────────

  /// Student gives the seats back (any time before paying).
  Future<void> cancel(String bookingId) =>
      _ownerRelease(bookingId, BookingStatus.cancelled);

  /// The hold time is over → seats back (called when the timer hits 0).
  Future<void> expire(String bookingId) =>
      _ownerRelease(bookingId, BookingStatus.expired);

  Future<void> _ownerRelease(String bookingId, BookingStatus to) =>
      safeCall(() async {
        final freed = await db.runTransaction<BookingModel?>((tx) async {
          final bookingRef = _ref(FirestorePaths.booking(bookingId));
          final b = _booking(await tx.get(bookingRef));
          if (b.status != BookingStatus.reserved) return null;
          if (to == BookingStatus.expired &&
              !b.isReservationExpiredAt(_clock())) {
            return null;
          }
          final holdRef = _ref(FirestorePaths.hold(b.eventId, b.userId ?? ''));
          final hold = (await tx.get(holdRef)).data();
          if (hold != null) {
            await _releaseSeats(tx, b.eventId, b.userId ?? '', hold);
          }
          tx.update(bookingRef, {
            'status': to.value,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return hold == null ? null : b;
        });
        if (freed != null) {
          await _waitlist.offerNext(
            freed.eventId,
            freed.tierId,
            by: freed.userId ?? '',
          );
        }
      });

  // ───────────────────────── Confirm ─────────────────────────

  /// Sandbox test payment succeeded → confirm + tickets.
  /// Idempotent: an already confirmed booking is returned as it is.
  Future<BookingModel> confirmSandbox(
    String bookingId, {
    required PaymentMethod method,
    required String transactionId,
  }) => _ownerConfirm(bookingId, {
    'paymentMethod': method.value,
    'paymentMode': PaymentMode.sandbox.value,
    'transactionId': transactionId,
  }, sandbox: true);

  /// Free tickets: confirm right after the reserve.
  Future<BookingModel> confirmFree(String bookingId) =>
      _ownerConfirm(bookingId, {
        'paymentMethod': PaymentMethod.free.value,
        'paymentMode': PaymentMode.offline.value,
        'transactionId': null,
      }, sandbox: false);

  Future<BookingModel> _ownerConfirm(
    String bookingId,
    Map<String, dynamic> payment, {
    required bool sandbox,
  }) => safeCall(() async {
    final done = await db.runTransaction<BookingModel>((tx) async {
      final bookingRef = _ref(FirestorePaths.booking(bookingId));
      final b = _booking(await tx.get(bookingRef));
      if (b.isConfirmed) return b;
      if (b.status != BookingStatus.reserved) {
        throw _fail('This booking is no longer active.');
      }
      if (b.isReservationExpiredAt(_clock())) {
        throw AppException('expired', 'Your seat hold has expired.');
      }
      if (sandbox == (b.total == 0)) {
        throw _fail('Wrong payment type for this booking.');
      }
      _finalize(tx, b, {
        ...payment,
        'confirmedAt': FieldValue.serverTimestamp(),
      });
      if (sandbox) {
        _stats.incrementInTransaction(
          tx,
          bookings: b.quantity,
          revenueSandbox: b.total,
        );
      } else {
        _stats.incrementInTransaction(tx, bookings: b.quantity);
      }
      return b.copyWith(status: BookingStatus.confirmed);
    });
    await _notifyConfirmed(done, createdBy: done.userId ?? '');
    return done;
  });

  /// booking → confirmed, hold → ticket(s), "x booked" counter.
  void _finalize(Transaction tx, BookingModel b, Map<String, dynamic> patch) {
    tx.update(_ref(FirestorePaths.booking(b.id)), {
      ...patch,
      'status': BookingStatus.confirmed.value,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    tx.delete(_ref(FirestorePaths.hold(b.eventId, b.userId ?? '')));
    for (var seat = 1; seat <= b.quantity; seat++) {
      final id = BookingLogic.ticketId(b.orderId, seat);
      tx.set(
        _ref(FirestorePaths.ticket(id)),
        TicketModel(
          ticketId: id,
          bookingId: b.id,
          bookingCode: b.bookingCode,
          eventId: b.eventId,
          eventTitle: b.eventTitle,
          eventStartAt: b.eventStartAt,
          venueName: b.venueName,
          userId: b.userId,
          organizerId: b.organizerId,
          holderName: b.holderName,
          tierId: b.tierId,
          tierName: b.tierName,
          price: b.unitPrice,
          seat: seat,
          createdAt: b.createdAt,
        ).toCreateMap(),
      );
    }
    tx.update(_ref(FirestorePaths.event(b.eventId)), {
      'counters.bookings': FieldValue.increment(b.quantity),
      'lastBookingId': b.id,
    });
  }

  Future<void> _notifyConfirmed(
    BookingModel b, {
    required String createdBy,
  }) async {
    final d = NotificationFactory.bookingConfirmed(
      eventTitle: b.eventTitle,
      ticketId: BookingLogic.ticketId(b.orderId, 1),
    );
    await _send(b.userId ?? '', d, createdBy);
  }

  /// Notifications are a bonus: never fail the booking because of them.
  Future<void> _send(String to, NotificationDraft d, String createdBy) async {
    if (to.isEmpty) return;
    try {
      await _notifications.create(
        userId: to,
        title: d.title,
        body: d.body,
        type: d.type,
        category: d.category,
        createdBy: createdBy,
        route: d.route,
      );
    } catch (_) {}
  }

  // ───────────────────────── Live (manual verify) ─────────────────────────

  /// Student paid the organizer directly → sends TID + receipt. The seats
  /// stay held until the organizer decides. One TID can be used once.
  Future<void> submitProof({
    required String bookingId,
    required PaymentMethod method,
    required String payerName,
    required String payerAccount,
    required String reference,
    required XFile receipt,
  }) => safeCall(() async {
    final cloudinary = _cloudinary;
    if (cloudinary == null) throw _fail('Receipt upload is not available.');
    final tid = PaymentValidators.normalizeReference(reference);
    final refDoc = _ref(
      FirestorePaths.paymentRef(BookingLogic.paymentRefKey(method, tid)),
    );
    if ((await refDoc.get()).exists) {
      throw _fail('This transaction ID has already been used.');
    }
    final url = await cloudinary.uploadImage(receipt, folder: 'payments');
    final b = await db.runTransaction<BookingModel?>((tx) async {
      final bookingRef = _ref(FirestorePaths.booking(bookingId));
      final b = _booking(await tx.get(bookingRef));
      if (b.isPending) return null;
      if (b.status != BookingStatus.reserved) {
        throw _fail('This booking is no longer active.');
      }
      if (b.isReservationExpiredAt(_clock())) {
        throw AppException('expired', 'Your seat hold has expired.');
      }
      final event = (await tx.get(
        _ref(FirestorePaths.event(b.eventId)),
      )).data();
      if ((await tx.get(refDoc)).exists) {
        throw _fail('This transaction ID has already been used.');
      }
      tx.update(bookingRef, {
        'status': BookingStatus.pending.value,
        'paymentMethod': method.value,
        'paymentMode': PaymentMode.live.value,
        'payment': {
          'payerName': payerName.trim(),
          'payerAccount': payerAccount.replaceAll(' ', ''),
          'reference': tid,
          'proofUrl': url,
          'submittedAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.update(_ref(FirestorePaths.hold(b.eventId, b.userId ?? '')), {
        'verifying': true,
        'until': event?['endAt'],
      });
      tx.set(refDoc, {
        'bookingId': b.id,
        'userId': b.userId,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return b;
    });
    if (b != null) {
      await _send(
        b.organizerId ?? '',
        PaymentNotices.submitted(
          eventTitle: b.eventTitle,
          holderName: b.holderName,
          amount: b.total,
        ),
        b.userId ?? '',
      );
    }
  });

  /// Organizer found the money → confirm + tickets.
  Future<void> approve(String bookingId, {required String verifierId}) =>
      safeCall(() async {
        final b = await db.runTransaction<BookingModel?>((tx) async {
          final b = _booking(
            await tx.get(_ref(FirestorePaths.booking(bookingId))),
          );
          if (b.isConfirmed) return null;
          if (!b.isPending) throw _fail('This payment was already handled.');
          _finalize(tx, b, {
            'verifiedBy': verifierId,
            'confirmedAt': FieldValue.serverTimestamp(),
          });
          _stats.incrementInTransaction(
            tx,
            bookings: b.quantity,
            revenueLive: b.total,
          );
          return b;
        });
        if (b != null) await _notifyConfirmed(b, createdBy: verifierId);
      });

  /// Organizer could not find the money → seats back, student told why.
  Future<void> reject(
    String bookingId, {
    required String verifierId,
    required String reason,
  }) => safeCall(() async {
    final b = await db.runTransaction<BookingModel?>((tx) async {
      final bookingRef = _ref(FirestorePaths.booking(bookingId));
      final b = _booking(await tx.get(bookingRef));
      if (b.status == BookingStatus.rejected) return null;
      if (!b.isPending) throw _fail('This payment was already handled.');
      final holdRef = _ref(FirestorePaths.hold(b.eventId, b.userId ?? ''));
      final hold = (await tx.get(holdRef)).data();
      if (hold != null) {
        await _releaseSeats(tx, b.eventId, b.userId ?? '', hold);
      }
      tx.update(bookingRef, {
        'status': BookingStatus.rejected.value,
        'verifiedBy': verifierId,
        'rejectionReason': BookingLogic.clampReason(reason),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return b;
    });
    if (b != null) {
      await _waitlist.offerNext(b.eventId, b.tierId, by: verifierId);
      await _send(
        b.userId ?? '',
        PaymentNotices.rejected(
          eventTitle: b.eventTitle,
          bookingId: b.id,
          reason: reason.trim(),
        ),
        verifierId,
      );
    }
  });
}
