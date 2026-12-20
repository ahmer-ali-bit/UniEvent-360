import 'package:cloud_firestore/cloud_firestore.dart' hide count, sum;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/id_generator.dart';
import '../../features/booking/logic/booking_logic.dart';
import '../../features/inventory/logic/inventory_logic.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../models/app_settings.dart';
import '../models/audit_log_model.dart';
import '../models/booking_models.dart';
import '../models/model_utils.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/user_model.dart';
import 'audit_repository.dart';
import 'base_repository.dart';
import 'notification_repository.dart';
import 'stats_repository.dart';
import 'waitlist_repository.dart';

/// M20 — organizer side of tickets: live seat counts, the event's
/// bookings, walk-in sales at the counter and refunds / cancellations.
/// Every sale or refund is ONE transaction checked by `firestore.rules`
/// (booking + tickets + inventory + counters move together).
class InventoryRepository extends BaseRepository {
  InventoryRepository({
    super.firestore,
    StatsRepository? stats,
    NotificationRepository? notifications,
    WaitlistRepository? waitlist,
    AuditRepository? audit,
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
       _audit = audit ?? AuditRepository(firestore: firestore),
       _clock = clock ?? DateTime.now;

  final StatsRepository _stats;
  final NotificationRepository _notifications;
  final WaitlistRepository _waitlist;
  final AuditRepository _audit;
  final DateTime Function() _clock;

  DocumentReference<Map<String, dynamic>> _ref(String path) => db.doc(path);

  static AppException _fail(String message) =>
      AppException('validation', message);

  // ───────────────────────── Read ─────────────────────────

  Stream<EventModel?> watchEvent(String id) => safeStream(
    _ref(FirestorePaths.event(id)).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : EventModel.fromMap(data, s.id);
    }),
  );

  Stream<List<InventoryModel>> watchInventory(String eventId) => safeStream(
    db
        .collection(FirestorePaths.eventInventory(eventId))
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => InventoryModel.fromMap(d.data(), d.id))
              .toList(growable: false),
        ),
  );

  /// Students still waiting for a seat (`count()`, 1 read).
  Future<int> waitlistCount(String eventId) => count(
    db
        .collection(FirestorePaths.eventWaitlist(eventId))
        .where('status', isEqualTo: WaitlistStatus.waiting.value),
  );

  /// Live payments waiting for the organizer's check.
  Future<int> toVerifyCount(String organizerId) => count(
    db
        .collection(FirestorePaths.bookings)
        .where('organizerId', isEqualTo: organizerId)
        .where('status', isEqualTo: BookingStatus.pending.value),
  );

  Query<Map<String, dynamic>> _base(EventModel e, BookingChannel? channel) {
    var q = db
        .collection(FirestorePaths.bookings)
        .where('organizerId', isEqualTo: e.organizerId)
        .where('eventId', isEqualTo: e.id);
    if (channel != null) q = q.where('channel', isEqualTo: channel.value);
    return q;
  }

  Query<Map<String, dynamic>> _filtered(EventModel e, BookingFilter f) {
    final q = _base(e, f.channel);
    final s = f.statuses;
    return s.length == 1
        ? q.where('status', isEqualTo: s.single.value)
        : q.where('status', whereIn: [for (final x in s) x.value]);
  }

  /// Newest first, 20 per page.
  /// Index: `organizerId, eventId, (channel), status, createdAt DESC`.
  Future<PageResult<BookingModel>> fetchBookings({
    required EventModel event,
    required BookingFilter filter,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: _filtered(event, filter).orderBy('createdAt', descending: true),
    fromMap: BookingModel.fromMap,
    startAfter: startAfter,
  );

  /// Count of the filter + money: collected (confirmed, minus partial
  /// self-cancel refunds) or refunded.
  Future<BookingSummary> summary(EventModel e, BookingFilter f) => safeCall(
    () async {
      final listed = _filtered(e, f);
      // Money is totalled in Dart: sum() implies an index on the summed field,
      // and those indexes are missing, which turned this block into the
      // "unknown" error. Only the filter's own index is needed now.
      if (f.showsRefunds) {
        final s = await listed
            .limit(AnalyticsLogic.scanCap)
            .get();
        var refunds = 0;
        for (final d in s.docs) {
          final refund = d.data()['refund'];
          if (refund is Map) refunds += Fx.integer(refund['amount']);
        }
        return BookingSummary(count: s.docs.length, amount: refunds);
      }
      final paid = _base(
        e,
        f.channel,
      ).where('status', isEqualTo: BookingStatus.confirmed.value);
      final r = await Future.wait([
        listed.count().get(),
        paid.limit(AnalyticsLogic.scanCap).get(),
      ]);
      var total = 0;
      var refunds = 0;
      for (final d in (r[1] as QuerySnapshot<Map<String, dynamic>>).docs) {
        final m = d.data();
        total += Fx.integer(m['total']);
        final refund = m['refund'];
        if (refund is Map) refunds += Fx.integer(refund['amount']);
      }
      return BookingSummary(
        count: (r[0] as AggregateQuerySnapshot).count ?? 0,
        amount: total - refunds,
      );
    },
  );

  Future<BookingModel?> fetchBooking(String id) => safeCall(() async {
    final s = await _ref(FirestorePaths.booking(id)).get();
    final data = s.data();
    return data == null ? null : BookingModel.fromMap(data, s.id);
  });

  /// Tickets of one booking by their ids (max 10 gets, no index).
  Future<List<TicketModel>> fetchTickets(BookingModel b) => safeCall(() async {
    final snaps = await Future.wait([
      for (var seat = 1; seat <= b.quantity; seat++)
        _ref(
          FirestorePaths.ticket(BookingLogic.ticketId(b.orderId, seat)),
        ).get(),
    ]);
    return [
      for (final s in snaps)
        if (s.data() case final d?) TicketModel.fromMap(d, s.id),
    ];
  });

  /// Roll number → the student's app account (null = not registered).
  Future<WalkInHolder?> lookupRoll(String roll) => safeCall(() async {
    final link = await _ref(FirestorePaths.rollNumber(roll)).get();
    final uid = link.data()?['uid'];
    if (uid is! String || uid.isEmpty) return null;
    final snap = await _ref(FirestorePaths.user(uid)).get();
    final data = snap.data();
    if (data == null) return null;
    final u = UserModel.fromMap(data, snap.id);
    if (u.role != UserRole.student || !u.isActive) {
      throw _fail('This account cannot get student tickets.');
    }
    return WalkInHolder.fromUser(u);
  });

  // ───────────────────────── Online switch ─────────────────────────

  Future<void> setOnlineBooking(String eventId, bool on) => safeCall(
    () => _ref(FirestorePaths.event(eventId)).update({
      'onlineBookingEnabled': on,
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  // ───────────────────────── Walk-in ─────────────────────────

  /// Sells [quantity] seats at the counter (cash, account transfer or
  /// complimentary) and issues the QR tickets at once. Returns the
  /// booking + its tickets.
  Future<(BookingModel, List<TicketModel>)> issueWalkIn({
    required EventModel event,
    required UserModel staff,
    required WalkInHolder holder,
    required String tierId,
    required int quantity,
    required WalkInPay pay,
  }) => safeCall(() async {
    final id = InventoryLogic.walkInBookingId(event.id, holder);
    final done = await db.runTransaction((tx) async {
      final now = _clock();
      final settingsSnap = await tx.get(_ref(FirestorePaths.settingsApp));
      final eventRef = _ref(FirestorePaths.event(event.id));
      final eventSnap = await tx.get(eventRef);
      final invRef = _ref(FirestorePaths.inventoryTier(event.id, tierId));
      final invSnap = await tx.get(invRef);
      final bookingRef = _ref(FirestorePaths.booking(id));
      final bookingSnap = await tx.get(bookingRef);
      final liveRef = _ref(FirestorePaths.eventLiveStats(event.id));
      final liveSnap = await tx.get(liveRef);
      final linkSnap = holder.registered
          ? null
          : await tx.get(_ref(FirestorePaths.rollNumber(holder.roll)));

      final raw = eventSnap.data();
      if (raw == null) throw _fail('This event is no longer available.');
      final e = EventModel.fromMap(raw, eventSnap.id);
      final (open, why) = InventoryLogic.canIssue(e, now);
      if (!open) throw _fail(why ?? 'Walk-in tickets are closed.');
      if (linkSnap?.exists ?? false) {
        throw _fail('This roll number has an app account. Look it up again.');
      }
      final (ok, reason) = InventoryLogic.canAttend(e, holder);
      if (!ok) throw _fail(reason ?? 'This student cannot attend.');
      final old = bookingSnap.data();
      if (old != null) {
        final status = BookingModel.fromMap(old, id).status;
        if (status == BookingStatus.confirmed ||
            status == BookingStatus.pending) {
          throw _fail('This student already has tickets for this event.');
        }
        if (status == BookingStatus.reserved) {
          throw _fail('This student is booking online right now.');
        }
      }
      final tier = e.tiers[tierId];
      final invData = invSnap.data();
      if (tier == null || invData == null) {
        throw _fail('This ticket type is not available.');
      }
      final inv = InventoryModel.fromMap(invData, invSnap.id);
      final settings = AppSettings.fromMap(settingsSnap.data() ?? const {});
      final max = InventoryLogic.maxQuantity(
        inv,
        settings.maxTicketsPerUserPerEvent,
      );
      if (inv.available <= 0) throw _fail('${tier.name} is sold out.');
      if (quantity < 1 || quantity > max) {
        throw _fail(
          quantity > inv.available
              ? 'Only ${inv.available} left in ${tier.name}.'
              : 'Up to $max tickets per student.',
        );
      }
      final type = InventoryLogic.pricingFor(e, holder);
      final unit = InventoryLogic.unitPrice(
        e,
        tier,
        type,
        free: pay == WalkInPay.free,
      );
      final booking = BookingModel(
        id: id,
        bookingCode: IdGenerator.bookingCode(now: now),
        orderId: IdGenerator.uuid(),
        userId: holder.uid,
        organizerId: e.organizerId,
        holderName: holder.name,
        holderRoll: holder.roll,
        eventId: e.id,
        eventTitle: e.title,
        eventStartAt: e.startAt,
        venueName: e.venueName,
        tierId: tier.id,
        tierName: tier.name,
        quantity: quantity,
        pricingType: type,
        unitPrice: unit,
        total: unit * quantity,
        channel: BookingChannel.walkIn,
        paymentMethod: unit == 0 ? PaymentMethod.free : pay.method,
        paymentMode: PaymentMode.offline,
        status: BookingStatus.confirmed,
        issuedBy: staff.uid,
        createdAt: now,
      );
      tx.set(bookingRef, {
        ...booking.toCreateMap(),
        'eventStartAt': raw['startAt'],
        'confirmedAt': FieldValue.serverTimestamp(),
      });
      final tickets = [
        for (var seat = 1; seat <= quantity; seat++)
          TicketModel(
            ticketId: BookingLogic.ticketId(booking.orderId, seat),
            bookingId: id,
            bookingCode: booking.bookingCode,
            eventId: e.id,
            eventTitle: e.title,
            eventStartAt: e.startAt,
            venueName: e.venueName,
            userId: holder.uid,
            organizerId: e.organizerId,
            holderName: holder.name,
            tierId: tier.id,
            tierName: tier.name,
            price: unit,
            seat: seat,
            isGuest: !holder.registered,
            walkIn: true,
            createdAt: now,
          ),
      ];
      for (final t in tickets) {
        tx.set(_ref(FirestorePaths.ticket(t.ticketId)), t.toCreateMap());
      }
      tx.update(invRef, {
        'sold': inv.sold + quantity,
        'walkInSold': inv.walkInSold + quantity,
        'opId': id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.update(eventRef, {
        'counters.bookings': FieldValue.increment(quantity),
        'lastBookingId': id,
      });
      if (liveSnap.exists) {
        tx.update(liveRef, {
          'walkIns': FieldValue.increment(quantity),
          if (booking.total > 0)
            'revenueCash': FieldValue.increment(booking.total),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      _stats.incrementInTransaction(
        tx,
        bookings: quantity,
        revenueCash: booking.total,
        at: now,
      );
      return (booking, tickets);
    });
    final uid = holder.uid;
    if (uid != null) {
      final d = NotificationFactory.bookingConfirmed(
        eventTitle: event.title,
        ticketId: done.$2.first.ticketId,
      );
      await _send(uid, d, staff.uid);
    }
    return done;
  });

  // ───────────────────────── Refund / cancel ─────────────────────────

  /// Gives [amount] back and cancels every unused ticket. [amount] 0 =
  /// cancel without money back (free tickets, no-shows, fraud). On a
  /// cancelled event (M22) the student gets the cancellation notice and
  /// no waitlist offer is made.
  Future<BookingStatus> close({
    required String bookingId,
    required UserModel staff,
    required int amount,
    required String reason,
    String? note,
  }) => safeCall(() async {
    final cleanNote = (note ?? '').trim();
    final done = await db.runTransaction((tx) async {
      final now = _clock();
      final bookingRef = _ref(FirestorePaths.booking(bookingId));
      final bSnap = await tx.get(bookingRef);
      final bData = bSnap.data();
      if (bData == null) throw _fail('Booking not found.');
      final b = BookingModel.fromMap(bData, bSnap.id);
      final eventRef = _ref(FirestorePaths.event(b.eventId));
      final eSnap = await tx.get(eventRef);
      final invRef = _ref(FirestorePaths.inventoryTier(b.eventId, b.tierId));
      final invSnap = await tx.get(invRef);
      final liveRef = _ref(FirestorePaths.eventLiveStats(b.eventId));
      final liveSnap = await tx.get(liveRef);
      final tSnaps = [
        for (var seat = 1; seat <= b.quantity; seat++)
          await tx.get(
            _ref(FirestorePaths.ticket(BookingLogic.ticketId(b.orderId, seat))),
          ),
      ];
      final tickets = [
        for (final s in tSnaps)
          if (s.data() case final d?) TicketModel.fromMap(d, s.id),
      ];
      final eData = eSnap.data();
      final e = eData == null ? null : EventModel.fromMap(eData, eSnap.id);
      final (ok, why) = InventoryLogic.canRefund(b, e, tickets, now);
      if (!ok) throw _fail(why ?? 'This booking cannot be changed.');
      final max = InventoryLogic.maxRefund(b);
      if (amount < 0 || amount > max) {
        throw _fail('Max refundable is Rs. $max.');
      }
      final to = amount > 0 ? BookingStatus.refunded : BookingStatus.cancelled;
      final seats = b.activeSeats;
      final inv = InventoryModel.fromMap(invSnap.data() ?? const {}, b.tierId);
      final walkIn = b.channel == BookingChannel.walkIn;

      tx.update(bookingRef, {
        'status': to.value,
        'refund': {
          'amount': b.refundedAmount + amount,
          'reason': reason,
          'note': cleanNote.isEmpty ? null : cleanNote,
          'processedBy': staff.uid,
          'processedAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
      for (final t in tickets.where((t) => t.isActive)) {
        tx.update(_ref(FirestorePaths.ticket(t.ticketId)), {
          'status':
              (to == BookingStatus.refunded
                      ? TicketStatus.refunded
                      : TicketStatus.cancelled)
                  .value,
        });
      }
      tx.update(invRef, {
        'sold': inv.sold - seats,
        if (walkIn)
          'walkInSold': inv.walkInSold - seats
        else
          'onlineSold': inv.onlineSold - seats,
        'opId': b.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.update(eventRef, {
        'counters.bookings': FieldValue.increment(-seats),
        'lastBookingId': b.id,
      });
      if (amount > 0) {
        if (liveSnap.exists) {
          tx.update(liveRef, {
            'refundsTotal': FieldValue.increment(amount),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        _stats.incrementInTransaction(tx, refunds: amount, at: now);
      }
      _audit.addToTransaction(
        tx,
        actor: AuditActor(uid: staff.uid, name: staff.name, role: staff.role),
        action: amount > 0
            ? AuditAction.refundProcessed
            : AuditAction.bookingCancelled,
        targetType: 'booking',
        targetId: b.id,
        targetName: '${b.holderName} · ${b.eventTitle}',
        oldValue: b.status.value,
        newValue: to.value,
        reason: reason,
        meta: {'amount': amount, 'seats': seats, 'eventId': b.eventId},
      );
      return (b, to, e?.status == EventStatus.cancelled);
    });
    final (b, to, eventCancelled) = done;
    final uid = b.userId;
    if (uid != null) {
      final d = eventCancelled
          ? NotificationFactory.eventCancelled(
              eventTitle: b.eventTitle,
              eventId: b.eventId,
              bookingId: b.id,
              amount: amount,
            )
          : to == BookingStatus.refunded
          ? NotificationFactory.refundProcessed(
              eventTitle: b.eventTitle,
              bookingId: b.id,
              amount: amount,
            )
          : NotificationFactory.bookingCancelled(
              eventTitle: b.eventTitle,
              bookingId: b.id,
            );
      await _send(uid, d, staff.uid);
    }
    if (!eventCancelled) {
      await _waitlist.offerNext(b.eventId, b.tierId, by: staff.uid);
    }
    return to;
  });

  /// Sends the ticket notice again (students with an app account).
  Future<void> resendTicket(BookingModel b, UserModel staff) async {
    final uid = b.userId;
    if (uid == null) throw _fail('This student has no app account.');
    final d = NotificationFactory.bookingConfirmed(
      eventTitle: b.eventTitle,
      ticketId: BookingLogic.ticketId(b.orderId, 1),
    );
    await _notifications.create(
      userId: uid,
      title: d.title,
      body: d.body,
      type: d.type,
      category: d.category,
      createdBy: staff.uid,
      route: d.route,
    );
  }

  /// Notifications are a bonus: never fail the sale / refund.
  Future<void> _send(String to, NotificationDraft d, String by) async {
    try {
      await _notifications.create(
        userId: to,
        title: d.title,
        body: d.body,
        type: d.type,
        category: d.category,
        createdBy: by,
        route: d.route,
        data: d.data,
      );
    } catch (_) {}
  }
}
