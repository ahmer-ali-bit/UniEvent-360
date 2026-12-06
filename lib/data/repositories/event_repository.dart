import 'package:cloud_firestore/cloud_firestore.dart' hide count;
import 'package:flutter/foundation.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/router/route_names.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/logger.dart';
import '../../features/events/logic/event_form_logic.dart';
import '../../features/users/logic/scope_logic.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import '../models/venue_model.dart';
import '../models/venue_slot.dart';
import 'base_repository.dart';
import 'notification_repository.dart';

typedef OrganizerCounts = ({
  int total,
  int live,
  int pending,
  int completed,
  int drafts,
  int rejected,
  int postponed,
});

/// One anti-clash lock doc touched by a submit.
typedef _ScheduleDoc = ({
  DocumentReference<Map<String, dynamic>> ref,
  String venueId,
  String dayKey,
});

/// M18 — the organizer's events: drafts, the dashboard lists / counters,
/// the live anti-clash check, and Submit for Approval (ONE transaction that
/// locks the venue time slot, so two organizers can never book it twice).
class EventRepository extends BaseRepository {
  EventRepository({super.firestore, NotificationRepository? notifications})
    : _notifications =
          notifications ?? NotificationRepository(firestore: firestore);

  final NotificationRepository _notifications;

  /// Bumped after every save / submit / delete → open lists reload.
  final ValueNotifier<int> revision = ValueNotifier(0);

  CollectionReference<Map<String, dynamic>> get _col =>
      db.collection(FirestorePaths.events);

  static const List<String> _nonDraft = [
    'pending',
    'approved',
    'rejected',
    'postponed',
    'cancelled',
    'completed',
  ];

  void _changed() => revision.value++;

  /// A fresh event id (taken up front so uploads use its folder).
  String newId() => _col.doc().id;

  Future<EventModel?> fetch(String id) => safeCall(() async {
    final snap = await _col.doc(id).get();
    final data = snap.data();
    return data == null ? null : EventModel.fromMap(data, snap.id);
  });

  /// M19 — live event doc (1 read per change). Null = deleted.
  Stream<EventModel?> watch(String id) => safeStream(
    _col.doc(id).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : EventModel.fromMap(data, s.id);
    }),
  );

  /// Index: organizerId, status, startAt | endAt.
  Future<PageResult<EventModel>> fetchMine({
    required String uid,
    required OrganizerTab tab,
    required DateTime now,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    var q = _col
        .where('organizerId', isEqualTo: uid)
        .where('status', whereIn: tab.statuses);
    final ended = tab.ended;
    if (ended != null) {
      final ts = Timestamp.fromDate(now);
      q = ended
          ? q.where('endAt', isLessThanOrEqualTo: ts)
          : q.where('endAt', isGreaterThan: ts);
    }
    return fetchPage(
      query: q.orderBy(tab.orderField, descending: tab.descending),
      fromMap: EventModel.fromMap,
      startAfter: startAfter,
    );
  }

  /// Index: organizerId, status, updatedAt DESC.
  Future<PageResult<EventModel>> fetchDrafts(
    String uid, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: _col
        .where('organizerId', isEqualTo: uid)
        .where('status', isEqualTo: EventStatus.draft.value)
        .orderBy('updatedAt', descending: true),
    fromMap: EventModel.fromMap,
    startAfter: startAfter,
  );

  /// Dashboard overview + tab badges: 7 `count()` aggregations (1 read
  /// each).
  Future<OrganizerCounts> counts(String uid, DateTime now) async {
    final mine = _col.where('organizerId', isEqualTo: uid);
    final ts = Timestamp.fromDate(now);
    const published = ['approved', 'postponed'];
    final r = await Future.wait([
      count(mine.where('status', whereIn: _nonDraft)),
      count(
        mine
            .where('status', whereIn: published)
            .where('endAt', isGreaterThan: ts),
      ),
      count(mine.where('status', isEqualTo: 'pending')),
      count(
        mine
            .where('status', whereIn: [...published, 'completed'])
            .where('endAt', isLessThanOrEqualTo: ts),
      ),
      count(mine.where('status', isEqualTo: 'draft')),
      count(mine.where('status', isEqualTo: 'rejected')),
      count(
        mine
            .where('status', isEqualTo: 'postponed')
            .where('endAt', isGreaterThan: ts),
      ),
    ]);
    return (
      total: r[0],
      live: r[1],
      pending: r[2],
      completed: r[3],
      drafts: r[4],
      rejected: r[5],
      postponed: r[6],
    );
  }

  static List<VenueSlot> _slots(Map<String, dynamic>? data) => [
    for (final m in Fx.mapList(data?['slots'])) VenueSlot.fromMap(m),
  ];

  /// Live check while the organizer picks a venue + time (1 read per day).
  Future<VenueSlot?> findClash({
    required String venueId,
    required DateTime start,
    required DateTime end,
    required String eventId,
  }) => safeCall(() async {
    final snaps = await Future.wait([
      for (final k in DateUtilsX.dayKeys(start, end))
        db.doc(FirestorePaths.venueSchedule(venueId, k)).get(),
    ]);
    return EventFormLogic.findClash(
      [for (final s in snaps) ..._slots(s.data())],
      eventId: eventId,
      start: start,
      end: end,
    );
  });

  /// Draft auto-save. New → create; else update (createdAt, counters and
  /// owner never change).
  Future<void> saveDraft(EventModel e, {required bool isNew}) =>
      safeCall(() async {
        final ref = _col.doc(e.id);
        if (isNew) {
          await ref.set(e.toCreateMap());
        } else {
          final m = e.toMap()
            ..remove('createdAt')
            ..remove('counters')
            ..remove('organizerId');
          await ref.update({...m, 'updatedAt': FieldValue.serverTimestamp()});
        }
        _changed();
      });

  /// Approved / postponed event: only the "minor" fields change.
  Future<EventModel> saveMinor(EventModel e) => safeCall(() async {
    final keys = EventFormLogic.keywords(e);
    await _col.doc(e.id).update({
      'description': e.description,
      'coverUrl': e.coverUrl,
      'galleryUrls': e.galleryUrls,
      'speakers': [for (final s in e.speakers) s.toMap()],
      'interestTags': e.interestTags,
      'searchKeywords': keys,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _changed();
    return e.copyWith(searchKeywords: keys);
  });

  /// Only drafts can be deleted (they hold no slot, inventory or stats).
  Future<void> deleteDraft(EventModel e) => safeCall(() async {
    await _col.doc(e.id).delete();
    _changed();
  });

  /// Submit for Approval — ONE transaction:
  /// 1. re-read the event (still editable?) and the venue (still bookable,
  ///    big enough?) — "Other place" events skip the venue + slots;
  /// 2. read every `venueSchedules/{venueId}_{day}` doc of the new (and old)
  ///    time → abort on a clash with another event;
  /// 3. rewrite the slots, save the event as `pending` (level + codes +
  ///    approver forced from the organizer's scope), create the inventory
  ///    docs (sold 0) and `stats/live` (zeros).
  /// Then the approver gets an in-app notification (best effort).
  Future<EventModel> submit({
    required UserModel actor,
    required EventModel event,
    required DateTime now,
  }) => safeCall(() async {
    final ref = _col.doc(event.id);
    final saved = await db.runTransaction<EventModel>((tx) async {
      final snap = await tx.get(ref);
      final raw = snap.data();
      final current = raw == null ? null : EventModel.fromMap(raw, snap.id);
      if (current != null) {
        if (current.organizerId != actor.uid) throw AppException.permission();
        if (EventFormLogic.editMode(current, now) != EventEditMode.full) {
          throw AppException.validation(
            'This event is already approved. Use Postpone to change its '
            'date or venue.',
          );
        }
      }

      // "Other place" → no venue doc, no slots (nothing to clash with).
      final custom = event.venueId.isEmpty;
      final total = EventFormLogic.totalCapacity(event.tiers.values);
      VenueModel? venue;
      if (custom) {
        if (EventFormLogic.placeNameError(event.venueName) != null ||
            (event.venueLat == 0 && event.venueLng == 0)) {
          throw AppException.validation(
            'Add the venue name and pick its location on the map.',
          );
        }
      } else {
        final venueSnap = await tx.get(
          db.doc(FirestorePaths.venue(event.venueId)),
        );
        final venueData = venueSnap.data();
        venue = venueData == null
            ? null
            : VenueModel.fromMap(venueData, venueSnap.id);
        if (venue == null || !venue.isBookable) {
          throw AppException.validation(
            'This venue is no longer available. Please pick another venue.',
          );
        }
        if (total > venue.capacity) {
          throw AppException.validation(
            'Total seats ($total) are more than the venue capacity '
            '(${venue.capacity}).',
          );
        }
      }

      _ScheduleDoc doc(String venueId, String day) => (
        ref: db.doc(FirestorePaths.venueSchedule(venueId, day)),
        venueId: venueId,
        dayKey: day,
      );
      // Keyed by doc path (the same day can be in the old and new time).
      final fresh = {
        if (venue != null)
          for (final d in DateUtilsX.dayKeys(event.startAt, event.endAt))
            FirestorePaths.venueSchedule(venue.id, d): doc(venue.id, d),
      };
      // Pending / rejected before → its old slots are released.
      final previous =
          current != null &&
              current.status != EventStatus.draft &&
              current.venueId.isNotEmpty
          ? current
          : null;
      final all = {
        if (previous != null)
          for (final d in DateUtilsX.dayKeys(previous.startAt, previous.endAt))
            FirestorePaths.venueSchedule(previous.venueId, d): doc(
              previous.venueId,
              d,
            ),
        ...fresh,
      };
      final slots = <String, List<VenueSlot>>{};
      for (final e in all.entries) {
        slots[e.key] = _slots((await tx.get(e.value.ref)).data());
      }

      final clash = EventFormLogic.findClash(
        [for (final path in fresh.keys) ...?slots[path]],
        eventId: event.id,
        start: event.startAt,
        end: event.endAt,
      );
      if (clash != null) {
        throw AppException.validation(
          EventFormLogic.clashMessage(clash, event.startAt),
        );
      }

      final slot = VenueSlot(
        eventId: event.id,
        title: event.title,
        startAt: event.startAt,
        endAt: event.endAt,
      );
      for (final MapEntry(key: path, value: d) in all.entries) {
        tx.set(d.ref, {
          'venueId': d.venueId,
          'dayKey': d.dayKey,
          'slots': [
            for (final s in EventFormLogic.mergeSlots(
              slots[path] ?? const [],
              event.id,
              fresh.containsKey(path) ? slot : null,
            ))
              s.toMap(),
          ],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      final next = ScopeLogic.stamp(event, actor).copyWith(
        organizerId: actor.uid,
        organizerName: actor.name,
        venueName: venue?.name ?? event.venueName.trim(),
        venueAddress: venue?.address ?? event.venueAddress.trim(),
        venueLat: venue?.lat ?? event.venueLat,
        venueLng: venue?.lng ?? event.venueLng,
        status: EventStatus.pending,
        statusHistory: [
          ...?current?.statusHistory,
          StatusHistoryEntry(
            status: EventStatus.pending,
            at: now,
            byUid: actor.uid,
            byName: actor.name,
            note: current?.status == EventStatus.rejected
                ? 'Resubmitted after changes'
                : null,
          ),
        ],
        totalCapacity: total,
        draftStep: EventFormLogic.stepCount,
      );
      final result = next.copyWith(
        searchKeywords: EventFormLogic.keywords(next),
      );
      tx.set(ref, {
        ...result.toMap(),
        'createdAt': raw?['createdAt'] ?? FieldValue.serverTimestamp(),
        'counters': raw?['counters'] ?? const EventCounters().toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      for (final t in result.tiers.values) {
        tx.set(
          db.doc(FirestorePaths.inventoryTier(event.id, t.id)),
          InventoryModel(
            tierId: t.id,
            name: t.name,
            capacity: t.capacity,
          ).toMap(),
        );
      }
      if (previous != null) {
        for (final id in previous.tiers.keys) {
          if (!result.tiers.containsKey(id)) {
            tx.delete(db.doc(FirestorePaths.inventoryTier(event.id, id)));
          }
        }
      }
      tx.set(
        db.doc(FirestorePaths.eventLiveStats(event.id)),
        LiveStatsModel.empty.toMap(),
      );
      return result;
    });
    _changed();
    await _notifyApprover(actor, saved);
    return saved;
  });

  /// "New event awaiting approval" for the organizer's admin, or every
  /// active Super Admin when it has none. Never undoes the submit.
  Future<void> _notifyApprover(UserModel actor, EventModel e) async {
    try {
      final manager = actor.managerId ?? '';
      final List<String> ids;
      if (manager.isNotEmpty) {
        ids = [manager];
      } else {
        final s = await db
            .collection(FirestorePaths.users)
            .where('role', isEqualTo: UserRole.superAdmin.value)
            .limit(20)
            .get();
        ids = [
          for (final d in s.docs)
            if (d.data()['isActive'] != false && d.id != actor.uid) d.id,
        ];
      }
      if (ids.isEmpty) return;
      await _notifications.createForUsers(
        ids,
        title: 'New event awaiting approval',
        body:
            '${actor.name} submitted "${e.title}" for '
            '${Formatters.date(e.startAt)}.',
        type: 'eventSubmitted',
        category: NotificationCategory.events,
        createdBy: actor.uid,
        route: RouteNames.adminReview(e.id),
        data: {'eventId': e.id},
      );
    } catch (e) {
      AppLogger.w('Approver notify failed: $e', tag: 'EventRepository');
    }
  }
}
