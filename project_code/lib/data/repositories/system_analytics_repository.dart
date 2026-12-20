import 'package:cloud_firestore/cloud_firestore.dart' hide count, sum;

import '../../core/constants/departments.dart';
import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/utils/logger.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/analytics/logic/system_analytics_logic.dart';
import '../models/event_model.dart';
import '../models/model_utils.dart';
import '../models/stats_models.dart';
import '../models/system_analytics_models.dart';
import '../models/user_model.dart';
import 'base_repository.dart';
import 'organizer_scope.dart';

/// M31 — Super Admin System Analytics. Aggregates + counters only (no
/// full scans); every result is cached for 10 minutes.
class SystemAnalyticsRepository extends BaseRepository {
  SystemAnalyticsRepository({super.firestore, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, (DateTime, Object)> _cache = {};

  static const ttl = Duration(minutes: 10);

  /// Best-selling events checked for the revenue leaderboards.
  static const candidates = 10;

  DateTime now() => _clock();

  Future<T> _cached<T extends Object>(
    String key,
    bool force,
    Future<T> Function() load,
  ) => safeCall(() async {
    final hit = _cache[key];
    if (!force && hit != null && _clock().difference(hit.$1) < ttl) {
      return hit.$2 as T;
    }
    final value = await load();
    _cache[key] = (_clock(), value);
    return value;
  });

  CollectionReference<Map<String, dynamic>> get _stats =>
      db.collection(FirestorePaths.stats);

  Future<List<DailyStats>> _daily(String from, String to) async {
    final s = await _stats
        .where('date', isGreaterThanOrEqualTo: from)
        .where('date', isLessThanOrEqualTo: to)
        .get();
    return [for (final d in s.docs) DailyStats.fromMap(d.data(), d.id)];
  }

  /// Every event's `counters.scanned`, totalled here.
  ///
  /// A `sum()` aggregate implies an index on the summed field, so the quota
  /// block answered `failed-precondition` on a project without one. Reading the
  /// events uses Firestore's automatic single-field indexes, and the event
  /// collection is small (tens of docs).
  Future<int> _scannedTotal() async {
    final s = await db.collection(FirestorePaths.events).get();
    var total = 0;
    for (final d in s.docs) {
      final c = d.data()['counters'];
      if (c is Map) total += Fx.integer(c['scanned']);
    }
    return total;
  }

  Future<MonthStats> _sumMonth(String key) async =>
      MonthStats.of(key, await _daily('${key}01', '${key}31'));

  // ───────────────────────── Months ─────────────────────────

  /// The last 12 PKT months, oldest first.
  /// Finished months: `stats/monthly_*` (1 query). A finished month with
  /// no rollup yet is summed from its daily docs and saved ONCE. The
  /// running month is summed from its daily docs.
  Future<List<MonthStats>> months({bool force = false}) {
    final keys = SystemLogic.lastMonths(_clock());
    return _cached('months_${keys.last}', force, () async {
      final done = keys.sublist(0, keys.length - 1);
      final saved = await _stats
          .where('month', isGreaterThanOrEqualTo: done.first)
          .where('month', isLessThanOrEqualTo: done.last)
          .get();
      final byKey = <String, MonthStats>{
        for (final d in saved.docs)
          '${d.data()['month']}': MonthStats.fromMap(d.data()),
      };
      final missing = [
        for (final k in done)
          if (!byKey.containsKey(k)) k,
      ];
      final sums = await Future.wait([
        for (final k in [...missing, keys.last]) _sumMonth(k),
      ]);
      final rolled = sums.sublist(0, missing.length);
      for (final m in rolled) {
        byKey[m.key] = m;
      }
      if (rolled.isNotEmpty) await _saveRollups(rolled);
      AppLogger.d(
        'Months: ${saved.docs.length} rollups read, '
        '${missing.length} months summed + saved',
        tag: 'M31',
      );
      return [for (final k in done) byKey[k] ?? MonthStats(key: k), sums.last];
    });
  }

  /// A failed save only means the month is summed again next time.
  Future<void> _saveRollups(List<MonthStats> months) async {
    try {
      final batch = db.batch();
      for (final m in months) {
        batch.set(db.doc(FirestorePaths.statsMonthly(m.key)), {
          ...m.toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    } catch (e) {
      AppLogger.d('Monthly rollup not saved: $e', tag: 'M31');
    }
  }

  // ───────────────────────── Counts ─────────────────────────

  /// Users per department code (1 `count()` each).
  Future<Map<String, int>> departments({bool force = false}) =>
      _cached('departments', force, () async {
        final users = db.collection(FirestorePaths.users);
        final list = IubDirectory.departments;
        final n = await Future.wait([
          for (final d in list)
            count(users.where('departmentCode', isEqualTo: d.code)),
        ]);
        return {for (final (i, d) in list.indexed) d.code: n[i]};
      });

  /// Events per status, all time (drafts excluded).
  Future<Map<EventStatus, int>> statuses({bool force = false}) => _cached(
    'statuses',
    force,
    () async {
      final events = db.collection(FirestorePaths.events);
      final list = [
        for (final s in EventStatus.values)
          if (s != EventStatus.draft) s,
      ];
      final n = await Future.wait([
        for (final s in list) count(events.where('status', isEqualTo: s.value)),
      ]);
      return {for (final (i, s) in list.indexed) s: n[i]};
    },
  );

  // ───────────────────────── Top performers ─────────────────────────

  /// Top 3 events + organizers by money and the 3 most active attendees.
  /// Money is private (#11): only events of organizers [viewer] manages.
  /// Reads: 10 events + managed organizers + their live stats + 2 sums
  /// per organizer + users.
  /// Index: events (status, counters.bookings DESC);
  /// bookings (organizerId, status, paymentMode).
  Future<TopPerformers> top({required String viewer, bool force = false}) =>
      _cached('top_$viewer', force, () async {
        final r0 = await Future.wait<Object>([
          db
              .collection(FirestorePaths.events)
              .where('status', whereIn: AnalyticsLogic.held)
              .orderBy('counters.bookings', descending: true)
              .limit(candidates)
              .get(),
          managedOrganizerIds(db, viewer),
        ]);
        final mine = (r0[1] as List<String>).toSet();
        final events = [
          for (final d in (r0[0] as QuerySnapshot<Map<String, dynamic>>).docs)
            if (EventModel.fromMap(d.data(), d.id) case final e
                when mine.contains(e.organizerId))
              e,
        ];
        final live = await Future.wait([
          for (final e in events)
            db.doc(FirestorePaths.eventLiveStats(e.id)).get(),
        ]);
        final names = <String, String>{
          for (final e in events)
            if (e.organizerId.isNotEmpty) e.organizerId: e.organizerName,
        };
        final ids = names.keys.toList();
        final r = await Future.wait<Object>([
          Future.wait([for (final id in ids) _organizerMoney(id)]),
          _usersById(ids),
          _attendees(),
        ]);
        final money = r[0] as List<(int, int)>;
        final users = r[1] as Map<String, UserModel>;
        return TopPerformers(
          events: SystemLogic.rankEvents([
            for (final (i, e) in events.indexed)
              TopEvent(
                event: e,
                revenue:
                    _int(live[i].data()?['revenueLive']) +
                    _int(live[i].data()?['revenueCash']),
                sandbox: _int(live[i].data()?['revenueSandbox']),
              ),
          ]),
          organizers: SystemLogic.rankOrganizers([
            for (final (i, id) in ids.indexed)
              TopOrganizer(
                uid: id,
                name: users[id]?.name ?? names[id] ?? 'Organizer',
                user: users[id],
                revenue: money[i].$1,
                sandbox: money[i].$2,
              ),
          ]),
          attendees: r[2] as List<UserModel>,
        );
      });

  static int _int(Object? v) => v is num ? v.round() : 0;

  /// (live + cash, sandbox) of an organizer's confirmed bookings.
  ///
  /// One query over the existing `organizerId, status, paymentMode` index,
  /// split in Dart. sum() would have implied two more composite indexes
  /// (`…, total, __name__`) and failed with failed-precondition without them.
  Future<(int, int)> _organizerMoney(String uid) async {
    final s = await db
        .collection(FirestorePaths.bookings)
        .where('organizerId', isEqualTo: uid)
        .where('status', isEqualTo: BookingStatus.confirmed.value)
        .where(
          'paymentMode',
          whereIn: [PaymentMode.live.value, PaymentMode.offline.value, PaymentMode.sandbox.value],
        )
        .limit(AnalyticsLogic.scanCap)
        .get();
    var live = 0;
    var sandbox = 0;
    for (final d in s.docs) {
      final m = d.data();
      if (m['paymentMode'] == PaymentMode.sandbox.value) {
        sandbox += Fx.integer(m['total']);
      } else {
        live += Fx.integer(m['total']);
      }
    }
    return (live, sandbox);
  }

  Future<Map<String, UserModel>> _usersById(List<String> ids) async {
    if (ids.isEmpty) return const {};
    final s = await db
        .collection(FirestorePaths.users)
        .where(FieldPath.documentId, whereIn: ids)
        .get();
    return {for (final d in s.docs) d.id: UserModel.fromMap(d.data(), d.id)};
  }

  /// Active students / volunteers with the most attended events.
  /// Index: role, isActive, eventsAttended DESC (M26).
  Future<List<UserModel>> _attendees() async {
    final s = await db
        .collection(FirestorePaths.users)
        .where(
          'role',
          whereIn: [UserRole.student.value, UserRole.volunteer.value],
        )
        .where('isActive', isEqualTo: true)
        .orderBy('eventsAttended', descending: true)
        .limit(SystemLogic.topCount)
        .get();
    return [
      for (final d in s.docs)
        if (UserModel.fromMap(d.data(), d.id) case final u
            when u.eventsAttended > 0)
          u,
    ];
  }

  // ───────────────────────── Firebase ─────────────────────────

  /// Document counts + the last 14 daily docs. Bookings and scan logs
  /// are private to their organizer's admin (#11), so they are never
  /// counted directly: bookings come from `stats/global`, scan logs from
  /// the events' `counters.scanned`.
  /// Reads: 7 counts + 1 doc + 1 sum + up to 14 daily docs.
  Future<QuotaSnapshot> quota({
    bool force = false,
  }) => _cached('quota', force, () async {
    final keys = SystemLogic.lastDays(_clock());
    final cols = [
      for (final c in TrackedCollection.values)
        if (c != TrackedCollection.bookings && c != TrackedCollection.scans) c,
    ];
    final r = await Future.wait<Object>([
      Future.wait([for (final c in cols) count(db.collection(c.path))]),
      _daily(keys.first, keys.last),
      db.doc(FirestorePaths.statsGlobal).get(),
      // Totalled in Dart: sum() would need an index on counters.scanned.
      _scannedTotal(),
    ]);
    final n = r[0] as List<int>;
    final byDay = {for (final d in r[1] as List<DailyStats>) d.date: d};
    final global = GlobalStats.fromMap(
      (r[2] as DocumentSnapshot<Map<String, dynamic>>).data() ?? const {},
    );
    final scans = r[3] as int;
    return QuotaSnapshot(
      counts: {
        for (final (i, c) in cols.indexed) c: n[i],
        TrackedCollection.bookings: global.totalBookings,
        TrackedCollection.scans: scans,
      },
      days: [for (final k in keys) byDay[k] ?? DailyStats(date: k)],
      at: _clock(),
    );
  });
}
