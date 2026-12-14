import 'package:cloud_firestore/cloud_firestore.dart' hide count, sum;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/logger.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/reports/logic/report_logic.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/model_utils.dart';
import '../models/report_models.dart';
import '../models/volunteer_models.dart';
import 'base_repository.dart';

/// M24 — organizer reports from Firestore `count()` and the bookings' money
/// fields, totalled in Dart (Spark friendly). Cached for 10 minutes.
class ReportRepository extends BaseRepository {
  ReportRepository({super.firestore, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, (DateTime, Object)> _cache = {};

  static const ttl = Duration(minutes: 10);
  static const eventsLimit = 20;
  static const firstRows = 5;
  static const reviewsLimit = 6;
  static const teamLimit = 30;

  DateTime now() => _clock();

  T? _cached<T>(String key) {
    final hit = _cache[key];
    if (hit == null || _clock().difference(hit.$1) >= ttl) return null;
    return hit.$2 as T;
  }

  T _keep<T extends Object>(String key, T value) {
    _cache[key] = (_clock(), value);
    return value;
  }

  Query<Map<String, dynamic>> _bookings(String uid) => db
      .collection(FirestorePaths.bookings)
      .where('organizerId', isEqualTo: uid);

  Query<Map<String, dynamic>> _confirmed(Query<Map<String, dynamic>> q) =>
      q.where('status', isEqualTo: BookingStatus.confirmed.value);

  /// Totals the money fields in Dart.
  ///
  /// `sum('total')` implies an index on `total`, so the two aggregates needed a
  /// composite index (`organizerId, status, total, __name__`); without it
  /// Firestore answered `failed-precondition`, which the app showed as
  /// "unknown". Picking the two fields and adding them here uses only the
  /// `organizerId, status` index the code already documents, and it also counts
  /// bookings with no refund (the old `.getSum` skipped those docs).
  Future<Money> _money(Query<Map<String, dynamic>> q) async {
    final s = await q
        .limit(AnalyticsLogic.scanCap)
        .get();
    var total = 0;
    var refunds = 0;
    for (final d in s.docs) {
      final m = d.data();
      total += Fx.integer(m['total']);
      final refund = m['refund'];
      if (refund is Map) refunds += Fx.integer(refund['amount']);
    }
    return Money(count: s.docs.length, total: total, refunds: refunds);
  }

  /// Index: `organizerId, status, createdAt`.
  Query<Map<String, dynamic>> _created(String uid, DateTime a, DateTime b) =>
      _confirmed(_bookings(uid))
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(a))
          .where('createdAt', isLessThan: Timestamp.fromDate(b));

  /// KPIs + daily revenue + the period's events (first rows with revenue).
  /// Reads: 2 × (buckets (≤31) + 1) + events (≤20) + 2 × 5.
  Future<OverviewData> overview(
    String uid,
    ReportPeriod period, {
    bool force = false,
  }) => safeCall(() async {
    final key = 'o_${uid}_${period.key}';
    if (!force) {
      if (_cached<OverviewData>(key) case final hit?) return hit;
    }
    final buckets = period.buckets();
    final prev = period.previous;
    final eventsQuery = db
        .collection(FirestorePaths.events)
        .where('organizerId', isEqualTo: uid)
        .where(
          'startAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(period.start),
        )
        .where('startAt', isLessThan: Timestamp.fromDate(period.end))
        .orderBy('startAt', descending: true)
        .limit(eventsLimit);
    final all = await Future.wait<Object>([
      Future.wait([
        for (final b in buckets) _money(_created(uid, b.start, b.end)),
      ]),
      _money(_created(uid, prev.start, prev.end)),
      eventsQuery.get(),
    ]);
    final money = all[0] as List<Money>;
    final previous = all[1] as Money;
    final snap = all[2] as QuerySnapshot<Map<String, dynamic>>;
    final events = [
      for (final d in snap.docs)
        if (EventModel.fromMap(d.data(), d.id) case final e
            when _reportable(e.status))
          e,
    ];
    final revenue = await _revenue(uid, events.take(firstRows));
    final reads =
        (buckets.length + 1) * 2 +
        (snap.docs.isEmpty ? 1 : snap.docs.length) +
        revenue.$2 * 2;
    AppLogger.d('Reports overview: $reads reads', tag: 'M24');
    return _keep(
      key,
      OverviewData(
        period: period,
        buckets: buckets,
        money: money,
        previous: previous,
        events: events,
        revenue: revenue.$1,
        at: _clock(),
        reads: reads,
      ),
    );
  });

  static bool _reportable(EventStatus s) =>
      s == EventStatus.approved ||
      s == EventStatus.postponed ||
      s == EventStatus.completed ||
      s == EventStatus.cancelled;

  /// Net revenue per event (cached) → (map, reads used).
  Future<(Map<String, int>, int)> _revenue(
    String uid,
    Iterable<EventModel> events,
  ) async {
    final out = <String, int>{};
    final todo = <EventModel>[];
    for (final e in events) {
      if (_cached<int>('r_${e.id}') case final v?) {
        out[e.id] = v;
      } else {
        todo.add(e);
      }
    }
    final money = await Future.wait([
      for (final e in todo)
        _money(_confirmed(_bookings(uid).where('eventId', isEqualTo: e.id))),
    ]);
    for (final (i, e) in todo.indexed) {
      out[e.id] = _keep('r_${e.id}', money[i].net);
    }
    return (out, todo.length);
  }

  /// "View All" rows.
  Future<Map<String, int>> eventRevenue(
    String uid,
    Iterable<EventModel> events,
  ) => safeCall(() async => (await _revenue(uid, events)).$1);

  /// Full report of one event; only its organizer may open it.
  /// Reads ≈ 20 + 2 × tiers + reviews (≤6) + team (≤30).
  Future<EventReport> eventReport(
    String uid,
    String eventId, {
    bool force = false,
  }) => safeCall(() async {
    final key = 'e_${uid}_$eventId';
    if (!force) {
      if (_cached<EventReport>(key) case final hit?) return hit;
    }
    final snap = await db.doc(FirestorePaths.event(eventId)).get();
    final data = snap.data();
    if (data == null) throw AppException.notFound('Event');
    final event = EventModel.fromMap(data, snap.id);
    if (event.organizerId != uid) throw AppException.permission();

    final base = _bookings(uid).where('eventId', isEqualTo: eventId);
    final feedback = db.collection(FirestorePaths.eventFeedback(eventId));
    final waitlist = db.collection(FirestorePaths.eventWaitlist(eventId));
    final tiers = event.sortedTiers;
    final all = await Future.wait<Object>([
      db.doc(FirestorePaths.eventLiveStats(eventId)).get(),
      db.collection(FirestorePaths.eventInventory(eventId)).get(),
      Future.wait([
        _money(
          _confirmed(
            base.where('channel', isEqualTo: BookingChannel.online.value),
          ),
        ),
        _money(
          _confirmed(
            base.where('channel', isEqualTo: BookingChannel.walkIn.value),
          ),
        ),
        _money(base.where('status', isEqualTo: BookingStatus.refunded.value)),
        _money(base.where('status', isEqualTo: BookingStatus.cancelled.value)),
        _money(
          _confirmed(
            base.where('paymentMode', isEqualTo: PaymentMode.live.value),
          ),
        ),
      ]),
      Future.wait([
        for (final t in tiers)
          _money(_confirmed(base.where('tierId', isEqualTo: t.id))),
      ]),
      Future.wait([
        for (var r = 1; r <= 5; r++)
          count(feedback.where('rating', isEqualTo: r)),
      ]),
      feedback.orderBy('rating', descending: true).limit(reviewsLimit).get(),
      Future.wait([
        count(waitlist),
        count(
          waitlist.where('status', isEqualTo: WaitlistStatus.converted.value),
        ),
      ]),
      db
          .collection(FirestorePaths.volunteerAssignments)
          .where('eventId', isEqualTo: eventId)
          .limit(teamLimit)
          .get(),
    ]);
    final live = all[0] as DocumentSnapshot<Map<String, dynamic>>;
    final inventory = all[1] as QuerySnapshot<Map<String, dynamic>>;
    final money = all[2] as List<Money>;
    final tierMoney = all[3] as List<Money>;
    final stars = all[4] as List<int>;
    final reviews = all[5] as QuerySnapshot<Map<String, dynamic>>;
    final wait = all[6] as List<int>;
    final team = all[7] as QuerySnapshot<Map<String, dynamic>>;

    final sold = {
      for (final d in inventory.docs)
        d.id: InventoryModel.fromMap(d.data(), d.id),
    };
    final liveData = live.data();
    int docs(int n) => n == 0 ? 1 : n;
    final reads =
        1 +
        1 +
        docs(inventory.docs.length) +
        money.length * 2 +
        tierMoney.length * 2 +
        stars.length +
        docs(reviews.docs.length) +
        wait.length +
        docs(team.docs.length);
    AppLogger.d('Event report $eventId: $reads reads', tag: 'M24');
    return _keep(
      key,
      EventReport(
        event: event,
        live: liveData == null
            ? LiveStatsModel.empty
            : LiveStatsModel.fromMap(liveData),
        tiers: [
          for (final (i, t) in tiers.indexed)
            TierReport(
              name: t.name,
              capacity: sold[t.id]?.capacity ?? t.capacity,
              sold: sold[t.id]?.sold ?? 0,
              money: tierMoney[i],
            ),
        ],
        online: money[0],
        walkIn: money[1],
        refunded: money[2],
        cancelled: money[3],
        liveMode: money[4],
        stars: stars,
        reviews: [
          for (final d in reviews.docs) FeedbackModel.fromMap(d.data(), d.id),
        ],
        waitJoined: wait[0],
        waitConverted: wait[1],
        team: [
          for (final d in team.docs)
            VolunteerAssignment.fromMap(d.data(), d.id),
        ],
        at: _clock(),
        reads: reads,
      ),
    );
  });
}
