import 'package:cloud_firestore/cloud_firestore.dart' hide count;
import 'package:flutter/foundation.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/router/route_names.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/logger.dart';
import '../../features/approvals/logic/approval_logic.dart';
import '../../features/events/logic/event_form_logic.dart';
import '../../features/lifecycle/logic/lifecycle_logic.dart';
import '../models/app_settings.dart';
import '../models/audit_log_model.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import '../models/venue_model.dart';
import '../models/venue_slot.dart';
import 'audit_repository.dart';
import 'base_repository.dart';
import 'lifecycle_repository.dart';
import 'notification_repository.dart';
import 'stats_repository.dart';

/// A live event + its gate counters (dashboard "Active Events").
typedef LiveEvent = ({EventModel event, LiveStatsModel stats});

/// One `venueSchedules` day doc read inside a transaction.
typedef _Day = ({
  DocumentReference<Map<String, dynamic>> ref,
  String venueId,
  String dayKey,
  List<VenueSlot> slots,
});

/// M25 — Admin Approval Queue. Every decision is ONE transaction:
/// re-check the status (another admin may have acted) → update the event
/// + venue slots + audit log + stats together. The organizer's
/// notification is sent right after (best effort).
class ApprovalRepository extends BaseRepository {
  ApprovalRepository({
    super.firestore,
    AuditRepository? audit,
    NotificationRepository? notifications,
    StatsRepository? stats,
    LifecycleRepository? lifecycle,
  }) : _audit = audit ?? AuditRepository(firestore: firestore),
       _notifications =
           notifications ?? NotificationRepository(firestore: firestore),
       _stats = stats ?? StatsRepository(firestore: firestore),
       _lifecycle =
           lifecycle ??
           LifecycleRepository(
             firestore: firestore,
             notifications: notifications,
             audit: audit,
           );

  final AuditRepository _audit;
  final NotificationRepository _notifications;
  final StatsRepository _stats;
  final LifecycleRepository _lifecycle;

  /// Bumped after every decision → open lists / dashboard reload.
  final ValueNotifier<int> revision = ValueNotifier(0);

  CollectionReference<Map<String, dynamic>> get _col =>
      db.collection(FirestorePaths.events);

  static const List<String> _published = ['approved', 'postponed'];

  Query<Map<String, dynamic>> get _pending =>
      _col.where('status', isEqualTo: EventStatus.pending.value);

  /// Events with a Postpone / Cancel request (M22 creates them).
  Query<Map<String, dynamic>> get _changes => _col.where(
    'pendingChange.requestedAt',
    isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(0),
  );

  static AuditActor _actor(UserModel u) =>
      AuditActor(uid: u.uid, name: u.name, role: u.role);

  /// [approver] = only events that admin must decide (null = every event,
  /// Super Admin "All university").
  static Query<Map<String, dynamic>> _for(
    Query<Map<String, dynamic>> q,
    String? approver,
  ) => approver == null ? q : q.where('approverId', isEqualTo: approver);

  // ───────────────────────── Lists ─────────────────────────

  /// Oldest submission first.
  /// Index: status, updatedAt (+ approverId, status, updatedAt).
  Future<PageResult<EventModel>> fetchQueue({
    String? approver,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int limit = 20,
  }) => fetchPage(
    query: _for(_pending, approver).orderBy('updatedAt'),
    fromMap: EventModel.fromMap,
    startAfter: startAfter,
    limit: limit,
  );

  Future<int> pendingCount({String? approver}) =>
      count(_for(_pending, approver));

  Future<PageResult<EventModel>> fetchReapprovals({
    String? approver,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: _for(_changes, approver).orderBy('pendingChange.requestedAt'),
    fromMap: EventModel.fromMap,
    startAfter: startAfter,
  );

  Future<int> reapprovalCount({String? approver}) =>
      count(_for(_changes, approver));

  /// Decisions newest first (from the audit trail, so it keeps who
  /// decided and why); only [actorId]'s when given.
  /// Index: action, createdAt DESC (+ actorId, action, createdAt DESC).
  Future<PageResult<AuditLogModel>> fetchHistory({
    String? actorId,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    Query<Map<String, dynamic>> q = db.collection(FirestorePaths.auditLogs);
    if (actorId != null) q = q.where('actorId', isEqualTo: actorId);
    return fetchPage(
      query: q
          .where(
            'action',
            whereIn: [
              AuditAction.eventApproved.value,
              AuditAction.eventRejected.value,
              AuditAction.postponeApproved.value,
              AuditAction.cancelApproved.value,
              AuditAction.changeDeclined.value,
            ],
          )
          .orderBy('createdAt', descending: true),
      fromMap: AuditLogModel.fromMap,
      startAfter: startAfter,
    );
  }

  Future<EventModel?> fetch(String id) => safeCall(() async {
    final s = await _col.doc(id).get();
    final data = s.data();
    return data == null ? null : EventModel.fromMap(data, s.id);
  });

  // ───────────────────────── Dashboard ─────────────────────────

  /// Approved / postponed and not ended.
  /// Index: status, endAt (+ approverId, status, endAt).
  Future<int> activeCount(DateTime now, {String? approver}) => count(
    _for(_col, approver)
        .where('status', whereIn: _published)
        .where('endAt', isGreaterThan: Timestamp.fromDate(now)),
  );

  /// Events happening right now (+ gate counters), soonest to end first.
  Future<List<LiveEvent>> liveEvents(
    DateTime now, {
    String? approver,
    int limit = 3,
  }) => safeCall(() async {
    final s = await _for(_col, approver)
        .where('status', whereIn: _published)
        .where('endAt', isGreaterThan: Timestamp.fromDate(now))
        .orderBy('endAt')
        .limit(10)
        .get();
    final live = [
      for (final d in s.docs)
        if (EventModel.fromMap(d.data(), d.id) case final e
            when e.isLiveAt(now))
          e,
    ].take(limit).toList();
    // Gate counters are private (#11): other admins' events show zeros.
    final stats = await Future.wait([
      for (final e in live)
        db
            .doc(FirestorePaths.eventLiveStats(e.id))
            .get()
            .then<Map<String, dynamic>?>((s) => s.data(), onError: (_) => null),
    ]);
    return [
      for (var i = 0; i < live.length; i++)
        (event: live[i], stats: LiveStatsModel.fromMap(stats[i] ?? const {})),
    ];
  });

  // ───────────────────────── Review ─────────────────────────

  static List<VenueSlot> _slots(Map<String, dynamic>? data) => [
    for (final m in Fx.mapList(data?['slots'])) VenueSlot.fromMap(m),
  ];

  /// Fresh data for the Validation Checks: venue, anti-clash re-check,
  /// organizer and the category's average price (max 20 events).
  Future<ReviewContext> loadContext(EventModel e) => safeCall(() async {
    final campus = e.venueId.isNotEmpty;
    final r = await Future.wait<Object?>([
      campus ? db.doc(FirestorePaths.venue(e.venueId)).get() : Future.value(),
      db.doc(FirestorePaths.user(e.organizerId)).get(),
      _col
          .where('category', isEqualTo: e.category)
          .where('isFree', isEqualTo: false)
          .where('status', whereIn: [..._published, 'completed'])
          .limit(20)
          .get(),
      Future.wait([
        if (campus)
          for (final k in DateUtilsX.dayKeys(e.startAt, e.endAt))
            db.doc(FirestorePaths.venueSchedule(e.venueId, k)).get(),
      ]),
    ]);
    final venueSnap = r[0] as DocumentSnapshot<Map<String, dynamic>>?;
    final venueData = venueSnap?.data();
    final orgSnap = r[1] as DocumentSnapshot<Map<String, dynamic>>;
    final orgData = orgSnap.data();
    final same = r[2] as QuerySnapshot<Map<String, dynamic>>;
    final days = r[3] as List<DocumentSnapshot<Map<String, dynamic>>>;
    final (avg, n) = ApprovalLogic.averagePrice([
      for (final d in same.docs) EventModel.fromMap(d.data(), d.id),
    ], e.id);
    return ReviewContext(
      venue: venueData == null || venueSnap == null
          ? null
          : VenueModel.fromMap(venueData, venueSnap.id),
      organizer: orgData == null
          ? null
          : UserModel.fromMap(orgData, orgSnap.id),
      clash: EventFormLogic.findClash(
        [for (final d in days) ..._slots(d.data())],
        eventId: e.id,
        start: e.startAt,
        end: e.endAt,
      ),
      categoryAverage: avg,
      categorySamples: n,
    );
  });

  // ───────────────────────── Decisions ─────────────────────────

  Future<EventModel> _read(
    Transaction tx,
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final snap = await tx.get(ref);
    final data = snap.data();
    if (data == null) throw AppException.notFound('Event');
    return EventModel.fromMap(data, snap.id);
  }

  Future<EventModel> _readPending(
    Transaction tx,
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final e = await _read(tx, ref);
    if (e.status != EventStatus.pending) {
      throw AppException.validation(
        'Already reviewed by another admin (now ${e.status.label}).',
      );
    }
    return e;
  }

  Future<List<_Day>> _readDays(
    Transaction tx,
    String venueId,
    DateTime start,
    DateTime end,
  ) async {
    if (venueId.isEmpty) return const [];
    return [
      for (final k in DateUtilsX.dayKeys(start, end))
        if (db.doc(FirestorePaths.venueSchedule(venueId, k)) case final ref)
          (
            ref: ref,
            venueId: venueId,
            dayKey: k,
            slots: _slots((await tx.get(ref)).data()),
          ),
    ];
  }

  void _writeDay(Transaction tx, _Day d, List<VenueSlot> slots) =>
      tx.set(d.ref, {
        'venueId': d.venueId,
        'dayKey': d.dayKey,
        'slots': [for (final s in slots) s.toMap()],
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// Frees the event's slots (only days that still hold one are written).
  void _freeDays(Transaction tx, List<_Day> days, String eventId) {
    for (final d in days) {
      if (d.slots.any((s) => s.eventId == eventId)) {
        _writeDay(tx, d, EventFormLogic.mergeSlots(d.slots, eventId));
      }
    }
  }

  Map<String, dynamic> _meta(EventModel e) => {
    'organizerId': e.organizerId,
    'organizerName': e.organizerName,
    'venueName': e.venueName,
    'startAt': Fx.ts(e.startAt),
  };

  /// [e] with some stored fields replaced (copyWith can't clear values).
  static EventModel _with(EventModel e, Map<String, dynamic> changes) =>
      EventModel.fromMap({...e.toMap(), ...changes}, e.id);

  StatusHistoryEntry _entry(
    EventStatus s,
    UserModel actor,
    DateTime now, [
    String? note,
  ]) => StatusHistoryEntry(
    status: s,
    at: now,
    byUid: actor.uid,
    byName: actor.name,
    note: note,
  );

  /// Approve & Publish. Blocked when the start time has passed or another
  /// event now holds the venue. A missing own slot is written back.
  Future<EventModel> approve({
    required UserModel actor,
    required EventModel event,
    required DateTime now,
  }) => safeCall(() async {
    final ref = _col.doc(event.id);
    final saved = await db.runTransaction<EventModel>((tx) async {
      final e = await _readPending(tx, ref);
      if (!e.startAt.isAfter(now)) {
        throw AppException.validation(
          'This event has already started. Reject it so the organizer can '
          'pick a new date.',
        );
      }
      final orgRef = db.doc(FirestorePaths.user(e.organizerId));
      final org = await tx.get(orgRef);
      final days = await _readDays(tx, e.venueId, e.startAt, e.endAt);
      final clash = EventFormLogic.findClash(
        [for (final d in days) ...d.slots],
        eventId: e.id,
        start: e.startAt,
        end: e.endAt,
      );
      if (clash != null) {
        throw AppException.validation(
          EventFormLogic.clashMessage(clash, e.startAt),
        );
      }

      final own = VenueSlot(
        eventId: e.id,
        title: e.title,
        startAt: e.startAt,
        endAt: e.endAt,
      );
      for (final d in days) {
        if (!d.slots.any((s) => s.eventId == e.id)) {
          _writeDay(tx, d, EventFormLogic.mergeSlots(d.slots, e.id, own));
        }
      }
      final history = [
        ...e.statusHistory,
        _entry(EventStatus.approved, actor, now),
      ];
      tx.update(ref, {
        'status': EventStatus.approved.value,
        'publishedAt': FieldValue.serverTimestamp(),
        'statusHistory': [for (final h in history) h.toMap()],
        'rejectionReason': null,
        'adminFeedback': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (org.exists) {
        tx.update(orgRef, {'eventsOrganized': FieldValue.increment(1)});
      }
      _audit.addToTransaction(
        tx,
        actor: _actor(actor),
        action: AuditAction.eventApproved,
        targetType: 'event',
        targetId: e.id,
        targetName: e.title,
        oldValue: EventStatus.pending.value,
        newValue: EventStatus.approved.value,
        meta: _meta(e),
      );
      _stats.incrementInTransaction(tx, events: 1, at: now);
      return _with(e, {
        'status': EventStatus.approved.value,
        'publishedAt': Fx.ts(now),
        'statusHistory': [for (final h in history) h.toMap()],
        'rejectionReason': null,
        'adminFeedback': null,
      });
    });
    _changed();
    await _notify(
      actor,
      saved,
      title: 'Event approved 🎉',
      body: '"${saved.title}" is now published. Students can see it.',
      type: 'eventApproved',
      route: RouteNames.organizerStatus(saved.id),
    );
    return saved;
  });

  /// Reject with a reason → the venue slots are freed right away.
  Future<EventModel> reject({
    required UserModel actor,
    required EventModel event,
    required DateTime now,
    required String reason,
    String? feedback,
  }) => safeCall(() async {
    final why = reason.trim();
    final note = feedback?.trim();
    final error = ApprovalLogic.reasonError(why);
    if (error != null) throw AppException.validation(error);
    final ref = _col.doc(event.id);
    final saved = await db.runTransaction<EventModel>((tx) async {
      final e = await _readPending(tx, ref);
      final days = await _readDays(tx, e.venueId, e.startAt, e.endAt);
      _freeDays(tx, days, e.id);
      final history = [
        ...e.statusHistory,
        _entry(EventStatus.rejected, actor, now, why),
      ];
      final fb = note == null || note.isEmpty ? null : note;
      tx.update(ref, {
        'status': EventStatus.rejected.value,
        'rejectionReason': why,
        'adminFeedback': fb,
        'statusHistory': [for (final h in history) h.toMap()],
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToTransaction(
        tx,
        actor: _actor(actor),
        action: AuditAction.eventRejected,
        targetType: 'event',
        targetId: e.id,
        targetName: e.title,
        oldValue: EventStatus.pending.value,
        newValue: EventStatus.rejected.value,
        reason: why,
        meta: _meta(e),
      );
      return _with(e, {
        'status': EventStatus.rejected.value,
        'rejectionReason': why,
        'adminFeedback': fb,
        'statusHistory': [for (final h in history) h.toMap()],
      });
    });
    _changed();
    await _notify(
      actor,
      saved,
      title: 'Event needs changes',
      body: '"${saved.title}" was not approved: $why',
      type: 'eventRejected',
      route: RouteNames.organizerStatus(saved.id),
    );
    return saved;
  });

  Future<(EventModel, PendingChange)> _readChange(
    Transaction tx,
    DocumentReference<Map<String, dynamic>> ref,
    PendingChangeType type,
  ) async {
    final e = await _read(tx, ref);
    final c = e.pendingChange;
    if (c == null || c.type != type) {
      throw AppException.validation('Already decided by another admin.');
    }
    return (e, c);
  }

  /// Postpone request → new date (and venue, if asked). The new slots are
  /// clash-checked; the old ones are freed. Holders may cancel for a full
  /// refund until `refundOptOutUntil` and are notified (M22).
  Future<EventModel> approvePostpone({
    required UserModel actor,
    required EventModel event,
    required DateTime now,
  }) => safeCall(() async {
    final ref = _col.doc(event.id);
    var hours = const AppSettings().refundOptOutHours;
    final saved = await db.runTransaction<EventModel>((tx) async {
      final (e, c) = await _readChange(tx, ref, PendingChangeType.postpone);
      final settings = await tx.get(db.doc(FirestorePaths.settingsApp));
      hours = AppSettings.fromMap(
        settings.data() ?? const {},
      ).refundOptOutHours;
      final optOut = LifecycleLogic.optOutUntil(now, hours);
      final start = c.newStartAt ?? e.startAt;
      final end = c.newEndAt ?? start.add(e.endAt.difference(e.startAt));
      final venueId = c.newVenueId ?? e.venueId;
      if (!start.isAfter(now) || !end.isAfter(start)) {
        throw AppException.validation('The new date is not valid any more.');
      }
      VenueModel? venue;
      if (venueId.isNotEmpty && venueId != e.venueId) {
        final s = await tx.get(db.doc(FirestorePaths.venue(venueId)));
        final data = s.data();
        venue = data == null ? null : VenueModel.fromMap(data, s.id);
        if (venue == null || !venue.isBookable) {
          throw AppException.validation('The new venue is not available.');
        }
      }
      final old = await _readDays(tx, e.venueId, e.startAt, e.endAt);
      final fresh = await _readDays(tx, venueId, start, end);
      final clash = EventFormLogic.findClash(
        [for (final d in fresh) ...d.slots],
        eventId: e.id,
        start: start,
        end: end,
      );
      if (clash != null) {
        throw AppException.validation(
          EventFormLogic.clashMessage(clash, start),
        );
      }
      final freshPaths = {for (final d in fresh) d.ref.path};
      _freeDays(tx, [
        for (final d in old)
          if (!freshPaths.contains(d.ref.path)) d,
      ], e.id);
      final slot = VenueSlot(
        eventId: e.id,
        title: e.title,
        startAt: start,
        endAt: end,
      );
      for (final d in fresh) {
        _writeDay(tx, d, EventFormLogic.mergeSlots(d.slots, e.id, slot));
      }
      final history = [
        ...e.statusHistory,
        _entry(EventStatus.postponed, actor, now, c.reason),
      ];
      tx.update(ref, {
        'status': EventStatus.postponed.value,
        'startAt': Timestamp.fromDate(start),
        'endAt': Timestamp.fromDate(end),
        if (venue != null) ...{
          'venueId': venue.id,
          'venueName': venue.name,
          'venueAddress': venue.address,
          'venueLat': venue.lat,
          'venueLng': venue.lng,
        },
        'pendingChange': null,
        'refundOptOutUntil': Timestamp.fromDate(optOut),
        'statusHistory': [for (final h in history) h.toMap()],
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToTransaction(
        tx,
        actor: _actor(actor),
        action: AuditAction.postponeApproved,
        targetType: 'event',
        targetId: e.id,
        targetName: e.title,
        oldValue: Fx.ts(e.startAt),
        newValue: Fx.ts(start),
        reason: c.reason,
        meta: _meta(e),
      );
      return _with(e, {
        'status': EventStatus.postponed.value,
        'startAt': Fx.ts(start),
        'endAt': Fx.ts(end),
        if (venue != null) ...{
          'venueId': venue.id,
          'venueName': venue.name,
          'venueAddress': venue.address,
          'venueLat': venue.lat,
          'venueLng': venue.lng,
        },
        'pendingChange': null,
        'refundOptOutUntil': Fx.ts(optOut),
        'statusHistory': [for (final h in history) h.toMap()],
      });
    });
    _changed();
    await _lifecycle.notifyPostponed(saved, actor, hours);
    await _notify(
      actor,
      saved,
      title: 'Postpone approved',
      body:
          '"${saved.title}" now starts ${Formatters.date(saved.startAt)}, '
          '${Formatters.time(saved.startAt)}.',
      type: 'postponeApproved',
      route: RouteNames.organizerStatus(saved.id),
    );
    return saved;
  });

  /// Cancel request → status cancelled + venue freed. The refunds run
  /// right after ([LifecycleRepository.refundAll], with progress).
  Future<EventModel> approveCancel({
    required UserModel actor,
    required EventModel event,
    required DateTime now,
  }) => safeCall(() async {
    final ref = _col.doc(event.id);
    final saved = await db.runTransaction<EventModel>((tx) async {
      final (e, c) = await _readChange(tx, ref, PendingChangeType.cancel);
      final days = await _readDays(tx, e.venueId, e.startAt, e.endAt);
      _freeDays(tx, days, e.id);
      final history = [
        ...e.statusHistory,
        _entry(EventStatus.cancelled, actor, now, c.reason),
      ];
      tx.update(ref, {
        'status': EventStatus.cancelled.value,
        'pendingChange': null,
        'statusHistory': [for (final h in history) h.toMap()],
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToTransaction(
        tx,
        actor: _actor(actor),
        action: AuditAction.cancelApproved,
        targetType: 'event',
        targetId: e.id,
        targetName: e.title,
        oldValue: e.status.value,
        newValue: EventStatus.cancelled.value,
        reason: c.reason,
        meta: _meta(e),
      );
      return _with(e, {
        'status': EventStatus.cancelled.value,
        'pendingChange': null,
        'statusHistory': [for (final h in history) h.toMap()],
      });
    });
    _changed();
    await _notify(
      actor,
      saved,
      title: 'Cancellation approved',
      body: '"${saved.title}" is now cancelled.',
      type: 'cancelApproved',
      route: RouteNames.organizerStatus(saved.id),
    );
    return saved;
  });

  /// Decline a Postpone / Cancel request: the event stays as it is.
  Future<EventModel> declineChange({
    required UserModel actor,
    required EventModel event,
    required String reason,
  }) => safeCall(() async {
    final why = reason.trim();
    final error = ApprovalLogic.reasonError(why);
    if (error != null) throw AppException.validation(error);
    final type = event.pendingChange?.type;
    if (type == null) {
      throw AppException.validation('Already decided by another admin.');
    }
    final ref = _col.doc(event.id);
    final saved = await db.runTransaction<EventModel>((tx) async {
      final (e, c) = await _readChange(tx, ref, type);
      tx.update(ref, {
        'pendingChange': null,
        'adminFeedback': why,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToTransaction(
        tx,
        actor: _actor(actor),
        action: AuditAction.changeDeclined,
        targetType: 'event',
        targetId: e.id,
        targetName: e.title,
        oldValue: c.type.value,
        reason: why,
        meta: _meta(e),
      );
      return _with(e, {'pendingChange': null, 'adminFeedback': why});
    });
    _changed();
    await _notify(
      actor,
      saved,
      title: '${type.label} request declined',
      body: '"${saved.title}": $why',
      type: 'changeDeclined',
      route: RouteNames.organizerStatus(saved.id),
    );
    return saved;
  });

  void _changed() => revision.value++;

  /// In-app notification to the organizer. A failure never undoes the
  /// decision.
  Future<void> _notify(
    UserModel actor,
    EventModel e, {
    required String title,
    required String body,
    required String type,
    required String route,
  }) async {
    if (e.organizerId.isEmpty || e.organizerId == actor.uid) return;
    try {
      await _notifications.create(
        userId: e.organizerId,
        title: title,
        body: body.length > 300 ? '${body.substring(0, 297)}...' : body,
        type: type,
        category: NotificationCategory.events,
        createdBy: actor.uid,
        route: route,
        data: {'eventId': e.id},
      );
    } catch (err) {
      AppLogger.w('Organizer notify failed: $err', tag: 'ApprovalRepository');
    }
  }
}
