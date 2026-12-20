import 'package:cloud_firestore/cloud_firestore.dart' hide count, sum;
import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/events/logic/event_form_logic.dart';
import '../../features/inventory/logic/inventory_logic.dart';
import '../../features/lifecycle/logic/lifecycle_logic.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../models/app_settings.dart';
import '../models/audit_log_model.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import 'audit_repository.dart';
import 'base_repository.dart';
import 'booking_repository.dart';
import 'inventory_repository.dart';
import 'notification_repository.dart';

typedef _Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;

/// M22 — Event Lifecycle: Postpone / Cancel requests (the admin decides
/// in M25), Mark as Completed (also lazy, 6 h after the end) and the
/// bulk refund after a cancellation. No server: every booking is refunded
/// by its own M20 transaction, so a stopped run simply continues later
/// (already refunded bookings are no longer "open").
class LifecycleRepository extends BaseRepository {
  LifecycleRepository({
    super.firestore,
    NotificationRepository? notifications,
    AuditRepository? audit,
    InventoryRepository? inventory,
    BookingRepository? bookings,
    DateTime Function()? clock,
  }) : _notifications =
           notifications ?? NotificationRepository(firestore: firestore),
       _audit = audit ?? AuditRepository(firestore: firestore),
       _inventory =
           inventory ??
           InventoryRepository(
             firestore: firestore,
             notifications: notifications,
             audit: audit,
             clock: clock,
           ),
       _bookings =
           bookings ??
           BookingRepository(
             firestore: firestore,
             notifications: notifications,
             clock: clock,
           ),
       _clock = clock ?? DateTime.now;

  final NotificationRepository _notifications;
  final AuditRepository _audit;
  final InventoryRepository _inventory;
  final BookingRepository _bookings;
  final DateTime Function() _clock;

  /// Bumped after a request / completion → the dashboard reloads.
  final ValueNotifier<int> revision = ValueNotifier(0);

  static const List<String> _open = ['confirmed', 'pending'];

  CollectionReference<Map<String, dynamic>> get _events =>
      db.collection(FirestorePaths.events);

  /// The event's bookings (organizerId keeps the rules happy).
  Query<Map<String, dynamic>> _bookingsOf(EventModel e) => db
      .collection(FirestorePaths.bookings)
      .where('organizerId', isEqualTo: e.organizerId)
      .where('eventId', isEqualTo: e.id);

  Query<Map<String, dynamic>> _openOf(EventModel e) => _bookingsOf(
    e,
  ).where('status', whereIn: _open).orderBy('createdAt', descending: true);

  void _changed() => revision.value++;

  static AuditActor _actor(UserModel u) =>
      AuditActor(uid: u.uid, name: u.name, role: u.role);

  /// Calls [each] for every page of [q] (cursor = last doc).
  Future<void> _pages(
    Query<Map<String, dynamic>> q,
    Future<void> Function(_Docs docs) each,
  ) async {
    DocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      var page = q.limit(LifecycleLogic.pageSize);
      if (cursor != null) page = page.startAfterDocument(cursor);
      final s = await page.get();
      if (s.docs.isEmpty) return;
      await each(s.docs);
      if (s.docs.length < LifecycleLogic.pageSize) return;
      cursor = s.docs.last;
    }
  }

  // ───────────────────────── Requests ─────────────────────────

  Future<EventModel> requestPostpone({
    required UserModel actor,
    required EventModel event,
    required DateTime start,
    required DateTime end,
    required String venueId,
    required String venueName,
    required String reason,
  }) async {
    final why = reason.trim();
    final error =
        LifecycleLogic.reasonError(why) ??
        EventFormLogic.startError(start, _clock()) ??
        EventFormLogic.endError(start, end);
    if (error != null) throw AppException.validation(error);
    return _request(
      actor,
      event,
      PendingChange(
        type: PendingChangeType.postpone,
        reason: why,
        newStartAt: start,
        newEndAt: end,
        newVenueId: venueId,
        newVenueName: venueName,
        requestedAt: _clock(),
        requestedBy: actor.uid,
      ),
    );
  }

  Future<EventModel> requestCancel({
    required UserModel actor,
    required EventModel event,
    required String reason,
    String? notes,
  }) async {
    final clean = (notes ?? '').trim();
    final error = LifecycleLogic.cancelReasonError(reason, clean);
    if (error != null) throw AppException.validation(error);
    return _request(
      actor,
      event,
      PendingChange(
        type: PendingChangeType.cancel,
        reason: reason,
        notes: clean.isEmpty ? null : clean,
        requestedAt: _clock(),
        requestedBy: actor.uid,
      ),
    );
  }

  /// Writes `pendingChange` only — the event stays live until an admin
  /// decides (the venue is locked on approval).
  Future<EventModel> _request(
    UserModel actor,
    EventModel event,
    PendingChange change,
  ) => safeCall(() async {
    final ref = _events.doc(event.id);
    final saved = await db.runTransaction<EventModel>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null) throw AppException.notFound('Event');
      final e = EventModel.fromMap(data, snap.id);
      if (e.organizerId != actor.uid) throw AppException.permission();
      final block = LifecycleLogic.requestBlock(e, _clock());
      if (block != null) throw AppException.validation(block);
      tx.update(ref, {
        'pendingChange': {
          ...change.toMap(),
          'requestedAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return EventModel.fromMap({
        ...e.toMap(),
        'pendingChange': change.toMap(),
      }, e.id);
    });
    _changed();
    await _notifyApprovers(actor, saved, change.type);
    return saved;
  });

  /// The organizer's admin (approverId), else every active Super Admin.
  /// M32 — a cancellation also alerts every Super Admin when "Critical
  /// alerts" is on.
  Future<void> _notifyApprovers(
    UserModel actor,
    EventModel e,
    PendingChangeType type,
  ) async {
    try {
      final ids = <String>{if (e.approverId.isNotEmpty) e.approverId};
      if (ids.isEmpty ||
          (type == PendingChangeType.cancel && await _criticalAlerts())) {
        ids.addAll(await _superAdmins(except: actor.uid));
      }
      if (ids.isEmpty) return;
      final d = NotificationFactory.changeRequested(
        eventTitle: e.title,
        eventId: e.id,
        organizerName: actor.name,
        cancel: type == PendingChangeType.cancel,
      );
      await _send(ids.toList(), d, actor.uid);
    } catch (err) {
      AppLogger.w('Approver notify failed: $err', tag: 'LifecycleRepository');
    }
  }

  /// Active Super Admins (max 20), without [except].
  Future<List<String>> _superAdmins({required String except}) async {
    final s = await db
        .collection(FirestorePaths.users)
        .where('role', isEqualTo: UserRole.superAdmin.value)
        .limit(20)
        .get();
    return [
      for (final d in s.docs)
        if (d.data()['isActive'] != false && d.id != except) d.id,
    ];
  }

  /// M32 setting (1 read). Unreadable → on (safer).
  Future<bool> _criticalAlerts() async {
    try {
      final s = await db.doc(FirestorePaths.settingsApp).get();
      return AppSettings.fromMap(s.data() ?? const {}).criticalAlerts;
    } catch (_) {
      return true;
    }
  }

  /// M32 — refunds that failed in a run → every Super Admin.
  Future<void> _alertRefundsFailed(
    UserModel staff,
    EventModel e,
    RefundRun run,
  ) async {
    try {
      if (!await _criticalAlerts()) return;
      final ids = await _superAdmins(except: staff.uid);
      if (ids.isEmpty) return;
      await _send(
        ids,
        NotificationFactory.refundsFailed(
          eventTitle: e.title,
          eventId: e.id,
          failed: run.failed,
          total: run.total,
        ),
        staff.uid,
      );
    } catch (err) {
      AppLogger.w('Refund alert failed: $err', tag: 'LifecycleRepository');
    }
  }

  // ───────────────────────── Holders ─────────────────────────

  /// Students with a confirmed / verifying booking (app accounts only).
  Future<List<String>> holderIds(EventModel e) async {
    final ids = <String>{};
    await _pages(_openOf(e), (docs) async {
      for (final d in docs) {
        final uid = d.data()['userId'];
        if (uid is String && uid.isNotEmpty) ids.add(uid);
      }
    });
    return ids.toList(growable: false);
  }

  /// After an approved postpone: every holder learns the new date and
  /// the full-refund window (their devices move reminders themselves).
  Future<void> notifyPostponed(
    EventModel e,
    UserModel actor,
    int refundHours,
  ) async {
    try {
      final ids = await holderIds(e);
      if (ids.isEmpty) return;
      final d = NotificationFactory.eventPostponed(
        eventTitle: e.title,
        eventId: e.id,
        startAt: e.startAt,
        venueName: e.venueName,
        venueLat: e.venueLat,
        venueLng: e.venueLng,
        refundHours: refundHours,
      );
      await _send(ids, d, actor.uid);
    } catch (err) {
      AppLogger.w('Holder notify failed: $err', tag: 'LifecycleRepository');
    }
  }

  Future<void> _send(List<String> ids, NotificationDraft d, String by) =>
      _notifications.createForUsers(
        ids,
        title: d.title,
        body: d.body,
        type: d.type,
        category: d.category,
        createdBy: by,
        route: d.route,
        data: d.data,
      );

  // ───────────────────────── Cancellation ─────────────────────────

  /// Confirmed bookings (+ money) and live payments still verifying.
  Future<CancelImpact> impact(EventModel e) => safeCall(() async {
    final r = await Future.wait([
      // sum() implies an index on `total`; totalling the picked field in Dart
      // needs only the organizerId, eventId, status index. See AnalyticsLogic.
      _bookingsOf(e)
          .where('status', isEqualTo: BookingStatus.confirmed.value)
          .limit(AnalyticsLogic.scanCap)
          .get(),
      _bookingsOf(
        e,
      ).where('status', isEqualTo: BookingStatus.pending.value).count().get(),
    ]);
    final paid = r[0] as QuerySnapshot<Map<String, dynamic>>;
    final pending = r[1] as AggregateQuerySnapshot;
    var amount = 0;
    for (final d in paid.docs) {
      amount += Fx.integer(d.data()['total']);
    }
    return CancelImpact(
      bookings: paid.docs.length,
      amount: amount,
      pending: pending.count ?? 0,
    );
  });

  /// Bookings of a cancelled event still waiting for their refund.
  Future<int> openCount(EventModel e) =>
      count(_bookingsOf(e).where('status', whereIn: _open));

  /// Refunds every open booking of a cancelled event: confirmed → full
  /// refund (M20 transaction: tickets void, seats freed, stats), payment
  /// still verifying → rejected (the organizer returns it). Failed ones
  /// are skipped and stay open for the next run. Then the waitlist closes.
  Future<RefundRun> refundAll({
    required UserModel staff,
    required EventModel event,
    void Function(RefundRun run)? onProgress,
  }) => safeCall(() async {
    if (event.status != EventStatus.cancelled) {
      throw AppException.validation('Only cancelled events are refunded.');
    }
    var run = RefundRun(total: await openCount(event));
    onProgress?.call(run);
    await _pages(_openOf(event), (docs) async {
      for (final d in docs) {
        final b = BookingModel.fromMap(d.data(), d.id);
        try {
          if (b.status == BookingStatus.confirmed) {
            await _inventory.close(
              bookingId: b.id,
              staff: staff,
              amount: InventoryLogic.maxRefund(b),
              reason: LifecycleLogic.refundReason,
            );
          } else {
            await _bookings.reject(
              b.id,
              verifierId: staff.uid,
              reason: LifecycleLogic.paymentReason,
            );
          }
          run = run.next(ok: true);
        } catch (err) {
          AppLogger.w(
            'Refund ${b.id} failed: $err',
            tag: 'LifecycleRepository',
          );
          run = run.next(ok: false);
        }
        onProgress?.call(run);
      }
    });
    await _closeWaitlist(event, staff, notify: true);
    if (run.failed > 0) await _alertRefundsFailed(staff, event, run);
    return run;
  });

  /// Waiting / offered places → expired (rules allow it once the event
  /// is cancelled or completed). Cancelled → the students are told.
  Future<void> _closeWaitlist(
    EventModel e,
    UserModel by, {
    required bool notify,
  }) async {
    try {
      final col = db.collection(FirestorePaths.eventWaitlist(e.id));
      final ids = <String>[];
      while (true) {
        final s = await col
            .where('status', whereIn: ['waiting', 'offered'])
            .limit(LifecycleLogic.pageSize)
            .get();
        if (s.docs.isEmpty) break;
        final batch = db.batch();
        for (final d in s.docs) {
          batch.update(d.reference, {'status': 'expired'});
          final uid = d.data()['uid'];
          if (uid is String && uid.isNotEmpty) ids.add(uid);
        }
        await batch.commit();
        if (s.docs.length < LifecycleLogic.pageSize) break;
      }
      if (notify && ids.isNotEmpty) {
        await _send(
          ids,
          NotificationFactory.waitlistClosed(eventTitle: e.title),
          by.uid,
        );
      }
    } catch (err) {
      AppLogger.w('Waitlist close failed: $err', tag: 'LifecycleRepository');
    }
  }

  // ───────────────────────── Completion ─────────────────────────

  /// Mark as Completed (after the end): status + history + audit in one
  /// transaction, then waitlists close and attendees are thanked.
  Future<EventModel> complete({
    required UserModel actor,
    required EventModel event,
  }) => safeCall(() async {
    final saved = await _complete(actor, event.id, auto: false);
    _changed();
    await _afterComplete(actor, saved);
    return saved;
  });

  /// Lazy: the organizer's events that ended 6 h+ ago (max 5 per call).
  /// Returns how many were completed.
  Future<int> autoComplete(UserModel organizer) async {
    try {
      final cutoff = _clock().subtract(LifecycleLogic.autoCompleteAfter);
      final s = await _events
          .where('organizerId', isEqualTo: organizer.uid)
          .where('status', whereIn: ['approved', 'postponed'])
          .where('endAt', isLessThanOrEqualTo: Timestamp.fromDate(cutoff))
          .orderBy('endAt')
          .limit(LifecycleLogic.autoCompleteBatch)
          .get();
      var done = 0;
      for (final d in s.docs) {
        try {
          final saved = await _complete(organizer, d.id, auto: true);
          done++;
          await _afterComplete(organizer, saved);
        } catch (err) {
          AppLogger.w('Auto-complete failed: $err', tag: 'LifecycleRepository');
        }
      }
      if (done > 0) _changed();
      return done;
    } catch (err) {
      AppLogger.w('Auto-complete failed: $err', tag: 'LifecycleRepository');
      return 0;
    }
  }

  Future<EventModel> _complete(
    UserModel actor,
    String eventId, {
    required bool auto,
  }) => db.runTransaction<EventModel>((tx) async {
    final ref = _events.doc(eventId);
    final snap = await tx.get(ref);
    final data = snap.data();
    if (data == null) throw AppException.notFound('Event');
    final e = EventModel.fromMap(data, snap.id);
    final now = _clock();
    if (!LifecycleLogic.canComplete(e, now)) {
      throw AppException.validation(
        e.status == EventStatus.approved || e.status == EventStatus.postponed
            ? 'You can complete the event after it ends.'
            : 'This event is already ${e.status.label.toLowerCase()}.',
      );
    }
    final history = [
      ...e.statusHistory,
      StatusHistoryEntry(
        status: EventStatus.completed,
        at: now,
        byUid: actor.uid,
        byName: actor.name,
        note: auto ? 'Completed automatically after the event' : null,
      ),
    ];
    final list = [for (final h in history) h.toMap()];
    tx.update(ref, {
      'status': EventStatus.completed.value,
      'completedAt': FieldValue.serverTimestamp(),
      'pendingChange': null,
      'statusHistory': list,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _audit.addToTransaction(
      tx,
      actor: _actor(actor),
      action: AuditAction.eventCompleted,
      targetType: 'event',
      targetId: e.id,
      targetName: e.title,
      oldValue: e.status.value,
      newValue: EventStatus.completed.value,
      meta: {'organizerId': e.organizerId, 'auto': auto},
    );
    return EventModel.fromMap({
      ...e.toMap(),
      'status': EventStatus.completed.value,
      'completedAt': Fx.ts(now),
      'pendingChange': null,
      'statusHistory': list,
    }, e.id);
  });

  /// Attendees get "Rate this Event" + their own "Certificate Ready"
  /// (M14: the link opens the certificate of their first used ticket).
  Future<void> _afterComplete(UserModel by, EventModel e) async {
    await _closeWaitlist(e, by, notify: false);
    try {
      final first = <String, String>{};
      final used = db
          .collection(FirestorePaths.tickets)
          .where('organizerId', isEqualTo: e.organizerId)
          .where('eventId', isEqualTo: e.id)
          .where('status', isEqualTo: TicketStatus.used.value);
      await _pages(used, (docs) async {
        for (final d in docs) {
          final uid = d.data()['userId'];
          if (uid is! String || uid.isEmpty) continue;
          final t = first[uid];
          if (t == null || d.id.compareTo(t) < 0) first[uid] = d.id;
        }
      });
      if (first.isEmpty) return;
      await _send(
        first.keys.toList(),
        NotificationFactory.eventCompleted(eventTitle: e.title, eventId: e.id),
        by.uid,
      );
      await _sendCertificates(first, e, by.uid);
    } catch (err) {
      AppLogger.w('Attendee notify failed: $err', tag: 'LifecycleRepository');
    }
  }

  Future<void> _sendCertificates(
    Map<String, String> first,
    EventModel e,
    String by,
  ) async {
    final entries = first.entries.toList(growable: false);
    for (var i = 0; i < entries.length; i += AppConstants.batchLimit) {
      final batch = db.batch();
      for (final MapEntry(key: uid, value: ticketId)
          in entries.skip(i).take(AppConstants.batchLimit)) {
        final d = NotificationFactory.certificateReady(
          eventTitle: e.title,
          ticketId: ticketId,
        );
        _notifications.addToBatch(
          batch,
          userId: uid,
          title: d.title,
          body: d.body,
          type: d.type,
          category: d.category,
          createdBy: by,
          route: d.route,
          data: d.data,
        );
      }
      await batch.commit();
    }
  }
}
