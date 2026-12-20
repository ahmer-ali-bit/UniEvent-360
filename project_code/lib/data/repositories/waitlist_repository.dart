import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../../features/waitlist/logic/waitlist_logic.dart';
import '../models/app_settings.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/user_model.dart';
import 'base_repository.dart';
import 'notification_repository.dart';

/// M09 — first-come waitlist without a server. A freed seat is moved to
/// `inventory.heldForWaitlist` and offered to the oldest waiting student
/// for a few minutes; time-outs are passed on lazily by whoever opens the
/// event next. Every step is one transaction checked by `firestore.rules`.
class WaitlistRepository extends BaseRepository {
  WaitlistRepository({
    super.firestore,
    NotificationRepository? notifications,
    DateTime Function()? clock,
  }) : _notifications =
           notifications ?? NotificationRepository(firestore: firestore),
       _clock = clock ?? DateTime.now;

  final NotificationRepository _notifications;
  final DateTime Function() _clock;

  static const String _group = 'waitlist';
  static const List<String> _mine = ['waiting', 'offered', 'expired'];

  static AppException _fail(String message) =>
      AppException('validation', message);

  DocumentReference<Map<String, dynamic>> _entry(String eventId, String uid) =>
      db.doc(FirestorePaths.waitlistEntry(eventId, uid));

  // ───────────────────────── Read ─────────────────────────

  Stream<WaitlistEntry?> watchEntry(String eventId, String uid) => safeStream(
    _entry(eventId, uid).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : WaitlistEntry.fromMap(data, s.id);
    }),
  );

  /// The student's places, newest first (max 20).
  /// Index (collection group): `uid ASC, status ASC, joinedAt DESC`.
  Stream<List<WaitlistEntry>> watchMine(String uid) => safeStream(
    db
        .collectionGroup(_group)
        .where('uid', isEqualTo: uid)
        .where('status', whereIn: _mine)
        .orderBy('joinedAt', descending: true)
        .limit(20)
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => WaitlistEntry.fromMap(d.data(), d.id))
              .toList(growable: false),
        ),
  );

  /// Event + live seats of the tier for one card (2 reads).
  Future<(EventModel?, InventoryModel?)> fetchCard(
    String eventId,
    String tierId,
  ) => safeCall(() async {
    final r = await Future.wait([
      db.doc(FirestorePaths.event(eventId)).get(),
      db.doc(FirestorePaths.inventoryTier(eventId, tierId)).get(),
    ]);
    final e = r[0].data(), inv = r[1].data();
    return (
      e == null ? null : EventModel.fromMap(e, r[0].id),
      inv == null ? null : InventoryModel.fromMap(inv, r[1].id),
    );
  });

  /// 1-based place in the queue of the same tier (`count()`, 1 read).
  /// Index: `tierId ASC, status ASC, joinedAt ASC`.
  Future<int> position(WaitlistEntry e) async {
    final ahead = await count(
      db
          .collection(FirestorePaths.eventWaitlist(e.eventId))
          .where('tierId', isEqualTo: e.tierId)
          .where('status', isEqualTo: WaitlistStatus.waiting.value)
          .where('joinedAt', isLessThan: Timestamp.fromDate(e.joinedAt)),
    );
    return ahead + 1;
  }

  // ───────────────────────── Join / leave ─────────────────────────

  /// Joins (or re-joins) the queue of a tier. The server time decides
  /// the order.
  Future<void> join({
    required EventModel event,
    required UserModel user,
    required String tierId,
    required int quantity,
  }) => safeCall(() async {
    await db.runTransaction((tx) async {
      final now = _clock();
      final ref = _entry(event.id, user.uid);
      final eventSnap = await tx.get(db.doc(FirestorePaths.event(event.id)));
      final entrySnap = await tx.get(ref);
      final bookingSnap = await tx.get(
        db.doc(FirestorePaths.booking('${event.id}_${user.uid}')),
      );
      final raw = eventSnap.data();
      if (raw == null) throw _fail('This event is no longer available.');
      final e = EventModel.fromMap(raw, eventSnap.id);
      final entryData = entrySnap.data();
      final bookingData = bookingSnap.data();
      final (ok, why) = WaitlistLogic.canJoin(
        user: user,
        event: e,
        booking: bookingData == null
            ? null
            : BookingModel.fromMap(bookingData, bookingSnap.id),
        entry: entryData == null
            ? null
            : WaitlistEntry.fromMap(entryData, entrySnap.id),
        now: now,
      );
      if (!ok) throw _fail(why ?? 'You cannot join this waitlist.');
      final tier = e.tiers[tierId];
      if (tier == null) throw _fail('This ticket type is not available.');
      if (quantity != WaitlistLogic.maxQuantity) {
        throw _fail('Only one ticket per student.');
      }
      tx.set(
        ref,
        WaitlistEntry(
          uid: user.uid,
          eventId: e.id,
          tierId: tier.id,
          tierName: tier.name,
          quantity: quantity,
          joinedAt: now,
        ).toJoinMap(),
      );
    });
  });

  /// Leaves the queue. A held offer goes straight to the next student.
  Future<void> leave(String eventId, String uid) => safeCall(() async {
    final freed = await db.runTransaction<WaitlistEntry?>((tx) async {
      final ref = _entry(eventId, uid);
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null) return null;
      final e = WaitlistEntry.fromMap(data, snap.id);
      switch (e.status) {
        case WaitlistStatus.waiting || WaitlistStatus.expired:
          tx.update(ref, {'status': WaitlistStatus.left.value});
          return null;
        case WaitlistStatus.offered:
          final invRef = db.doc(
            FirestorePaths.inventoryTier(eventId, e.tierId),
          );
          final inv = InventoryModel.fromMap(
            (await tx.get(invRef)).data() ?? const {},
            e.tierId,
          );
          tx.update(ref, {'status': WaitlistStatus.left.value});
          _release(tx, invRef, inv, e);
          return e;
        case WaitlistStatus.converted || WaitlistStatus.left:
          return null;
      }
    });
    if (freed != null) await offerNext(eventId, freed.tierId, by: uid);
  });

  void _release(
    Transaction tx,
    DocumentReference<Map<String, dynamic>> invRef,
    InventoryModel inv,
    WaitlistEntry e,
  ) => tx.update(invRef, {
    'heldForWaitlist': inv.heldForWaitlist - e.quantity,
    'opId': e.uid,
    'updatedAt': FieldValue.serverTimestamp(),
  });

  // ───────────────────────── Offers ─────────────────────────

  /// Lazy clean-up: time-outs are passed on, then free seats of [tiers]
  /// are offered. Best effort — never throws.
  Future<void> refresh(
    String eventId, {
    Iterable<String> tiers = const [],
    String by = '',
  }) async {
    final all = {...tiers, ...await expireDue(eventId)};
    for (final t in all) {
      await offerNext(eventId, t, by: by);
    }
  }

  /// Marks up to 5 timed-out offers `expired` (their seats leave
  /// `heldForWaitlist`). Returns the tiers that got seats back.
  /// Index: `status ASC, offerExpiresAt ASC`.
  Future<Set<String>> expireDue(String eventId) async {
    final tiers = <String>{};
    try {
      final snap = await db
          .collection(FirestorePaths.eventWaitlist(eventId))
          .where('status', isEqualTo: WaitlistStatus.offered.value)
          .where(
            'offerExpiresAt',
            isLessThanOrEqualTo: Timestamp.fromDate(_clock()),
          )
          .limit(5)
          .get();
      for (final d in snap.docs) {
        try {
          final e = await db.runTransaction<WaitlistEntry?>((tx) async {
            final s = await tx.get(d.reference);
            final data = s.data();
            if (data == null) return null;
            final e = WaitlistEntry.fromMap(data, s.id);
            if (!e.isOfferOverAt(_clock())) return null;
            final invRef = db.doc(
              FirestorePaths.inventoryTier(eventId, e.tierId),
            );
            final inv = InventoryModel.fromMap(
              (await tx.get(invRef)).data() ?? const {},
              e.tierId,
            );
            tx.update(d.reference, {'status': WaitlistStatus.expired.value});
            _release(tx, invRef, inv, e);
            return e;
          });
          if (e != null) tiers.add(e.tierId);
        } catch (_) {}
      }
    } catch (_) {}
    return tiers;
  }

  /// Offers the free seats of a tier to the oldest waiting students
  /// (max 3 offers per call). Returns how many offers were made.
  /// Never throws: a seat release must not fail because of the queue.
  Future<int> offerNext(String eventId, String tierId, {String by = ''}) async {
    var made = 0;
    try {
      final invRef = db.doc(FirestorePaths.inventoryTier(eventId, tierId));
      while (made < 3) {
        final invData = (await invRef.get()).data();
        if (invData == null) break;
        final free = InventoryModel.fromMap(invData, tierId).available;
        if (free <= 0) break;
        final head = await db
            .collection(FirestorePaths.eventWaitlist(eventId))
            .where('tierId', isEqualTo: tierId)
            .where('status', isEqualTo: WaitlistStatus.waiting.value)
            .orderBy('joinedAt')
            .limit(WaitlistLogic.headSize)
            .get();
        final next = WaitlistLogic.pickNext(
          head.docs.map((d) => WaitlistEntry.fromMap(d.data(), d.id)).toList(),
          free,
        );
        if (next == null) break;
        final offer = await _offer(eventId, next);
        if (offer == null) break;
        made++;
        await _notify(offer, by);
      }
    } catch (_) {}
    return made;
  }

  /// waiting → offered + seats into `heldForWaitlist` (one transaction).
  Future<(WaitlistEntry, EventModel, int)?> _offer(
    String eventId,
    WaitlistEntry pick,
  ) => db.runTransaction((tx) async {
    final now = _clock();
    final settingsSnap = await tx.get(db.doc(FirestorePaths.settingsApp));
    final eventSnap = await tx.get(db.doc(FirestorePaths.event(eventId)));
    final invRef = db.doc(FirestorePaths.inventoryTier(eventId, pick.tierId));
    final invSnap = await tx.get(invRef);
    final ref = _entry(eventId, pick.uid);
    final snap = await tx.get(ref);
    final raw = eventSnap.data(), invData = invSnap.data(), data = snap.data();
    if (raw == null || invData == null || data == null) return null;
    final event = EventModel.fromMap(raw, eventSnap.id);
    final e = WaitlistEntry.fromMap(data, snap.id);
    final inv = InventoryModel.fromMap(invData, invSnap.id);
    final open =
        (event.status == EventStatus.approved ||
            event.status == EventStatus.postponed) &&
        event.startAt.isAfter(now);
    if (!open || !e.isWaiting || inv.available < e.quantity) return null;
    final minutes = WaitlistLogic.offerMinutes(
      AppSettings.fromMap(settingsSnap.data() ?? const {}).waitlistOfferMinutes,
    );
    tx.update(ref, {
      'status': WaitlistStatus.offered.value,
      'offeredAt': FieldValue.serverTimestamp(),
      'offerExpiresAt': Timestamp.fromDate(now.add(Duration(minutes: minutes))),
    });
    tx.update(invRef, {
      'heldForWaitlist': inv.heldForWaitlist + e.quantity,
      'opId': e.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return (e, event, minutes);
  });

  /// In-app notice (+ local pop-up via M03). A bonus: never fails.
  Future<void> _notify(
    (WaitlistEntry, EventModel, int) offer,
    String by,
  ) async {
    final (e, event, minutes) = offer;
    if (by.isEmpty) return;
    final d = NotificationFactory.waitlistSlot(
      eventTitle: event.title,
      minutes: minutes,
    );
    try {
      await _notifications.create(
        userId: e.uid,
        title: d.title,
        body: d.body,
        type: d.type,
        category: d.category,
        createdBy: by,
        route: d.route,
      );
    } catch (_) {}
  }
}
