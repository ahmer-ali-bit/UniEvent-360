import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/utils/date_utils.dart';
import '../models/stats_models.dart';
import 'base_repository.dart';

/// App-side counters for dashboards (free plan: no Cloud Monitoring).
/// Always add these increments to the SAME batch/transaction as the main write.
class StatsRepository extends BaseRepository {
  StatsRepository({super.firestore});

  /// Builds the two update maps (global + daily). Zero values are skipped.
  static (Map<String, Object>, Map<String, Object>) buildIncrements({
    required String dayKey,
    int totalUsers = 0,
    int events = 0,
    int bookings = 0,
    int revenueLive = 0,
    int revenueSandbox = 0,
    int revenueCash = 0,
    int refunds = 0,
    int scans = 0,
  }) {
    final global = <String, Object>{};
    final daily = <String, Object>{'date': dayKey};
    void add(Map<String, Object> m, String key, int v) {
      if (v != 0) m[key] = FieldValue.increment(v);
    }

    add(global, 'totalUsers', totalUsers);
    add(global, 'totalEvents', events);
    add(global, 'totalBookings', bookings);
    add(global, 'revenueLive', revenueLive);
    add(global, 'revenueSandbox', revenueSandbox);
    add(global, 'revenueCash', revenueCash);
    add(global, 'refundsTotal', refunds);
    global['updatedAt'] = FieldValue.serverTimestamp();

    add(daily, 'newUsers', totalUsers);
    add(daily, 'bookings', bookings);
    add(daily, 'revenueLive', revenueLive);
    add(daily, 'revenueSandbox', revenueSandbox);
    add(daily, 'revenueCash', revenueCash);
    add(daily, 'refunds', refunds);
    add(daily, 'scans', scans);
    return (global, daily);
  }

  void incrementInBatch(
    WriteBatch batch, {
    int totalUsers = 0,
    int events = 0,
    int bookings = 0,
    int revenueLive = 0,
    int revenueSandbox = 0,
    int revenueCash = 0,
    int refunds = 0,
    int scans = 0,
    DateTime? at,
  }) {
    final dayKey = DateUtilsX.dayKey(at ?? DateTime.now());
    final (global, daily) = buildIncrements(
      dayKey: dayKey,
      totalUsers: totalUsers,
      events: events,
      bookings: bookings,
      revenueLive: revenueLive,
      revenueSandbox: revenueSandbox,
      revenueCash: revenueCash,
      refunds: refunds,
      scans: scans,
    );
    batch.set(
      db.doc(FirestorePaths.statsGlobal),
      global,
      SetOptions(merge: true),
    );
    batch.set(
      db.doc(FirestorePaths.statsDaily(dayKey)),
      daily,
      SetOptions(merge: true),
    );
  }

  void incrementInTransaction(
    Transaction tx, {
    int totalUsers = 0,
    int events = 0,
    int bookings = 0,
    int revenueLive = 0,
    int revenueSandbox = 0,
    int revenueCash = 0,
    int refunds = 0,
    int scans = 0,
    DateTime? at,
  }) {
    final dayKey = DateUtilsX.dayKey(at ?? DateTime.now());
    final (global, daily) = buildIncrements(
      dayKey: dayKey,
      totalUsers: totalUsers,
      events: events,
      bookings: bookings,
      revenueLive: revenueLive,
      revenueSandbox: revenueSandbox,
      revenueCash: revenueCash,
      refunds: refunds,
      scans: scans,
    );
    tx.set(db.doc(FirestorePaths.statsGlobal), global, SetOptions(merge: true));
    tx.set(
      db.doc(FirestorePaths.statsDaily(dayKey)),
      daily,
      SetOptions(merge: true),
    );
  }

  /// Real money (online + cash) of [now]'s PKT month, from the
  /// `stats/daily_*` docs (max 31 reads).
  Future<int> monthRevenue(DateTime now) => safeCall(() async {
    final month = DateUtilsX.monthKey(now);
    final s = await db
        .collection(FirestorePaths.stats)
        .where('date', isGreaterThanOrEqualTo: '${month}01')
        .where('date', isLessThanOrEqualTo: '${month}31')
        .get();
    var total = 0;
    for (final d in s.docs) {
      final day = DailyStats.fromMap(d.data(), d.id);
      total += day.revenueLive + day.revenueCash;
    }
    return total;
  });

  /// `stats/daily_*` of [at]'s PKT day (zeros when nothing happened).
  Future<DailyStats> fetchDay(DateTime at) => safeCall(() async {
    final key = DateUtilsX.dayKey(at);
    final s = await db.doc(FirestorePaths.statsDaily(key)).get();
    return DailyStats.fromMap(s.data() ?? {'date': key}, s.id);
  });

  Future<GlobalStats> fetchGlobal() => safeCall(() async {
    final s = await db.doc(FirestorePaths.statsGlobal).get();
    return s.exists
        ? GlobalStats.fromMap(s.data() ?? const {})
        : GlobalStats.empty;
  });
}
