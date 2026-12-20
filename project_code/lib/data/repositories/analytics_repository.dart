import 'package:cloud_firestore/cloud_firestore.dart' hide count, sum;

import '../../core/constants/enums.dart';
import '../../core/constants/event_categories.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/logger.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/reports/logic/report_logic.dart';
import '../models/analytics_models.dart';
import '../models/event_sub_models.dart';
import '../models/model_utils.dart';
import '../models/stats_models.dart';
import 'base_repository.dart';
import 'organizer_scope.dart';

/// M28 — university-wide admin analytics from server-side `count()`
/// aggregates, the events' `counters.*` and `stats/daily_*` docs.
/// Results are cached for 10 minutes.
class AnalyticsRepository extends BaseRepository {
  AnalyticsRepository({super.firestore, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, (DateTime, Object)> _cache = {};

  static const ttl = Duration(minutes: 10);

  /// A question with this many reports needs an admin.
  static const reportFlag = 3;
  static const reportedLimit = 10;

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

  // ───────────────────────── Queries ─────────────────────────

  /// Held events that started in `[a, b)` (never after now).
  /// Index: (status|departmentCode…|level…|category…, startAt).
  Query<Map<String, dynamic>>? _held(
    DateTime a,
    DateTime b, {
    String? department,
    EventLevel? level,
    String? category,
  }) {
    final now = _clock();
    final stop = b.isAfter(now) ? now : b;
    if (!a.isBefore(stop)) return null;
    Query<Map<String, dynamic>> q = db.collection(FirestorePaths.events);
    if (department != null) {
      q = q.where('departmentCode', isEqualTo: department);
    }
    if (level != null) q = q.where('level', isEqualTo: level.value);
    if (category != null) q = q.where('category', isEqualTo: category);
    return q
        .where('status', whereIn: AnalyticsLogic.held)
        .where('startAt', isGreaterThanOrEqualTo: Timestamp.fromDate(a))
        .where('startAt', isLessThan: Timestamp.fromDate(stop));
  }

  /// Fetches the held events and totals their counters here.
  ///
  /// This used to be four `sum()` aggregates. A sum() implies an index on the
  /// summed field, so it needed one composite index per counter
  /// (`status, startAt, counters.X, __name__`); without them Firestore answered
  /// `failed-precondition — The query requires an index`, which the app showed
  /// as the "unknown" KPI error. This needs only the `status, startAt` index the
  /// project already has, and it is bounded by [AnalyticsLogic.scanCap] docs.
  Future<EventAgg> _events(DateTime a, DateTime b) async {
    final q = _held(a, b);
    if (q == null) return EventAgg.zero;
    final s = await q.limit(AnalyticsLogic.scanCap).get();
    var bookings = 0;
    var scanned = 0;
    var ratingSum = 0;
    var ratingCount = 0;
    for (final d in s.docs) {
      final c = d.data()['counters'];
      if (c is! Map) continue;
      bookings += Fx.integer(c['bookings']);
      scanned += Fx.integer(c['scanned']);
      ratingSum += Fx.integer(c['ratingSum']);
      ratingCount += Fx.integer(c['ratingCount']);
    }
    return EventAgg(
      count: s.docs.length,
      bookings: bookings,
      scanned: scanned,
      ratingSum: ratingSum,
      ratingCount: ratingCount,
    );
  }

  Future<int> _heldCount(Query<Map<String, dynamic>>? q) async =>
      q == null ? 0 : count(q);

  /// M31 — held events in `[a, b)` of one [category] or [level].
  Future<int> heldCount(
    DateTime a,
    DateTime b, {
    String? category,
    EventLevel? level,
  }) =>
      safeCall(() => _heldCount(_held(a, b, category: category, level: level)));

  CollectionReference<Map<String, dynamic>> get _users =>
      db.collection(FirestorePaths.users);

  Future<int> _usersBefore(DateTime t) =>
      count(_users.where('createdAt', isLessThan: Timestamp.fromDate(t)));

  Future<int> _usersIn(DateTime a, DateTime b) => count(
    _users
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(a))
        .where('createdAt', isLessThan: Timestamp.fromDate(b)),
  );

  /// `stats/daily_*` of the PKT days in `[a, b)` (missing days = nothing).
  Future<List<DailyStats>> _daily(DateTime a, DateTime b) async {
    final s = await db
        .collection(FirestorePaths.stats)
        .where('date', isGreaterThanOrEqualTo: DateUtilsX.dayKey(a))
        .where(
          'date',
          isLessThanOrEqualTo: DateUtilsX.dayKey(
            b.subtract(const Duration(days: 1)),
          ),
        )
        .get();
    return [for (final d in s.docs) DailyStats.fromMap(d.data(), d.id)];
  }

  static RevenueAgg _within(List<DailyStats> days, DateTime a, DateTime b) {
    final from = DateUtilsX.dayKey(a);
    final to = DateUtilsX.dayKey(b.subtract(const Duration(days: 1)));
    return RevenueAgg.of(
      days.where(
        (d) => d.date.compareTo(from) >= 0 && d.date.compareTo(to) <= 0,
      ),
    );
  }

  // ───────────────────────── Analytics screen ─────────────────────────

  /// KPIs, user growth and events by department.
  /// Reads: 7 + 4 + daily docs (≤62) + 15.
  Future<AnalyticsOverview> overview(
    ReportPeriod period, {
    bool force = false,
  }) => safeCall(() async {
    final key = 'o_${period.key}';
    if (!force) {
      if (_cached<AnalyticsOverview>(key) case final hit?) return hit;
    }
    final prev = period.previous;
    final ends = AnalyticsLogic.growthEnds(period);
    final rows = AnalyticsLogic.departmentQueries();
    // Future.wait rethrows the first error as is (permission, network…).
    final r = await Future.wait<Object>([
      Future.wait([for (final (t, _) in ends) _usersBefore(t)]),
      _usersBefore(prev.end),
      _events(period.start, period.end),
      _events(prev.start, prev.end),
      _daily(prev.start, period.end),
      Future.wait([
        for (final (code, level) in rows)
          _heldCount(
            _held(
              period.start,
              period.end,
              department: level == EventLevel.department ? code : null,
              level: level == EventLevel.department ? null : level,
            ),
          ),
      ]),
    ]);
    final growth = r[0] as List<int>;
    final days = r[4] as List<DailyStats>;
    final depts = r[5] as List<int>;
    final reads =
        ends.length + 3 + (days.isEmpty ? 1 : days.length) + rows.length;
    AppLogger.d('Analytics overview: $reads reads', tag: 'M28');
    return _keep(
      key,
      AnalyticsOverview(
        period: period,
        growth: [
          for (final (i, (_, label)) in ends.indexed) (label, growth[i]),
        ],
        usersPrev: r[1] as int,
        events: r[2] as EventAgg,
        eventsPrev: r[3] as EventAgg,
        revenue: _within(days, period.start, period.end),
        revenuePrev: _within(days, prev.start, prev.end),
        departments: AnalyticsLogic.topRows({
          for (final (i, (code, _)) in rows.indexed) code: depts[i],
        }),
        at: _clock(),
        reads: reads,
      ),
    );
  });

  /// Refunds processed today (PKT) on the bookings of the organizers
  /// [viewer] manages (private data, #11). Not cached.
  /// Index: organizerId, status, refund.processedAt.
  Future<int> refundsToday(String viewer) => safeCall(() async {
    final since = Timestamp.fromDate(DateUtilsX.startOfDayPkt(_clock()));
    final n = await Future.wait([
      for (final id in await managedOrganizerIds(db, viewer))
        count(
          db
              .collection(FirestorePaths.bookings)
              .where('organizerId', isEqualTo: id)
              .where(
                'status',
                whereIn: [
                  BookingStatus.refunded.value,
                  BookingStatus.confirmed.value,
                ],
              )
              .where('refund.processedAt', isGreaterThanOrEqualTo: since),
        ),
    ]);
    return n.fold<int>(0, (a, b) => a + b);
  });

  Query<Map<String, dynamic>> get _reported => db
      .collectionGroup('questions')
      .where('reportCount', isGreaterThanOrEqualTo: reportFlag);

  /// Q&A questions with 3+ reports (any event). Not cached.
  Future<int> reportedCount() => count(_reported);

  /// Most reported first, with their event titles (2 reads).
  Future<List<ReportedQuestion>> reportedQuestions() => safeCall(() async {
    final s = await _reported
        .orderBy('reportCount', descending: true)
        .limit(reportedLimit)
        .get();
    final ids = {for (final d in s.docs) d.reference.parent.parent!.id};
    final titles = <String, String>{};
    if (ids.isNotEmpty) {
      final e = await db
          .collection(FirestorePaths.events)
          .where(FieldPath.documentId, whereIn: ids.toList())
          .get();
      for (final d in e.docs) {
        titles[d.id] = '${d.data()['title'] ?? ''}';
      }
    }
    return [
      for (final d in s.docs)
        ReportedQuestion(
          eventId: d.reference.parent.parent!.id,
          eventTitle: titles[d.reference.parent.parent!.id] ?? 'Event',
          question: QuestionModel.fromMap(d.data(), d.id),
        ),
    ];
  });

  // ───────────────────────── Report Detail ─────────────────────────

  /// Every metric per bucket + category growth.
  /// Reads: buckets × 2 + 1 + daily docs + categories × 2.
  Future<AnalyticsReport> report(
    AnalyticsWindow window,
    Granularity granularity, {
    bool force = false,
  }) => safeCall(() async {
    final key = 'r_${window.key}_${granularity.name}';
    if (!force) {
      if (_cached<AnalyticsReport>(key) case final hit?) return hit;
    }
    final buckets = window.buckets(granularity);
    final prev = window.previous;
    final cats = EventCategories.all;
    final r = await Future.wait<Object>([
      Future.wait([for (final b in buckets) _events(b.start, b.end)]),
      Future.wait([for (final b in buckets) _usersIn(b.start, b.end)]),
      _usersBefore(window.start),
      _daily(window.start, window.end),
      Future.wait([
        for (final c in cats)
          _heldCount(_held(window.start, window.end, category: c.id)),
      ]),
      Future.wait([
        for (final c in cats)
          _heldCount(_held(prev.start, prev.end, category: c.id)),
      ]),
    ]);
    final days = r[3] as List<DailyStats>;
    final current = r[4] as List<int>;
    final before = r[5] as List<int>;
    final reads =
        buckets.length * 2 +
        1 +
        (days.isEmpty ? 1 : days.length) +
        cats.length * 2;
    AppLogger.d('Analytics report: $reads reads', tag: 'M28');
    return _keep(
      key,
      AnalyticsReport(
        window: window,
        granularity: granularity,
        buckets: buckets,
        events: r[0] as List<EventAgg>,
        money: [for (final b in buckets) _within(days, b.start, b.end)],
        newUsers: r[1] as List<int>,
        usersBase: r[2] as int,
        categories: [
          for (final (i, c) in cats.indexed) (c.label, current[i], before[i]),
        ],
        at: _clock(),
        reads: reads,
      ),
    );
  });
}
