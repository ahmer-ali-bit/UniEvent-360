import 'package:equatable/equatable.dart';

import '../../features/analytics/logic/system_analytics_logic.dart';
import 'event_model.dart';
import 'model_utils.dart';
import 'stats_models.dart';
import 'user_model.dart';

/// `stats/monthly_{yyyyMM}` — a finished PKT month summed from its
/// `stats/daily_*` docs once, so the 12-month charts read 1 doc per month
/// instead of up to 31. The running month is always summed live.
class MonthStats extends Equatable {
  const MonthStats({
    required this.key,
    this.live = 0,
    this.sandbox = 0,
    this.cash = 0,
    this.refunds = 0,
    this.bookings = 0,
    this.newUsers = 0,
    this.scans = 0,
  });

  factory MonthStats.of(String key, Iterable<DailyStats> days) {
    var live = 0, sandbox = 0, cash = 0, refunds = 0;
    var bookings = 0, newUsers = 0, scans = 0;
    for (final d in days) {
      live += d.revenueLive;
      sandbox += d.revenueSandbox;
      cash += d.revenueCash;
      refunds += d.refunds;
      bookings += d.bookings;
      newUsers += d.newUsers;
      scans += d.scans;
    }
    return MonthStats(
      key: key,
      live: live,
      sandbox: sandbox,
      cash: cash,
      refunds: refunds,
      bookings: bookings,
      newUsers: newUsers,
      scans: scans,
    );
  }

  factory MonthStats.fromMap(Map<String, dynamic> m) => MonthStats(
    key: Fx.str(m['month']),
    live: Fx.integer(m['revenueLive']),
    sandbox: Fx.integer(m['revenueSandbox']),
    cash: Fx.integer(m['revenueCash']),
    refunds: Fx.integer(m['refunds']),
    bookings: Fx.integer(m['bookings']),
    newUsers: Fx.integer(m['newUsers']),
    scans: Fx.integer(m['scans']),
  );

  /// `yyyyMM` (PKT).
  final String key;
  final int live;
  final int sandbox;
  final int cash;
  final int refunds;
  final int bookings;
  final int newUsers;
  final int scans;

  /// Real money (online + cash). Sandbox is test money.
  int get total => live + cash;
  String get label => SystemLogic.monthLabel(key);

  /// Saved fields (allowed keys of the `stats` rules).
  Map<String, Object> toMap() => {
    'month': key,
    'revenueLive': live,
    'revenueSandbox': sandbox,
    'revenueCash': cash,
    'refunds': refunds,
    'bookings': bookings,
    'newUsers': newUsers,
    'scans': scans,
  };

  @override
  List<Object?> get props => [
    key,
    live,
    sandbox,
    cash,
    refunds,
    bookings,
    newUsers,
    scans,
  ];
}

/// One best-selling event with its money from `events/{id}/stats/live`.
class TopEvent {
  const TopEvent({
    required this.event,
    required this.revenue,
    required this.sandbox,
  });

  final EventModel event;

  /// Live + cash.
  final int revenue;
  final int sandbox;
}

/// One organizer with confirmed booking money (all time).
class TopOrganizer {
  const TopOrganizer({
    required this.uid,
    required this.name,
    required this.revenue,
    required this.sandbox,
    this.user,
  });

  final String uid;
  final String name;
  final UserModel? user;

  /// Live + cash.
  final int revenue;
  final int sandbox;
}

/// The three leaderboards of the Overview.
class TopPerformers {
  const TopPerformers({
    this.organizers = const [],
    this.events = const [],
    this.attendees = const [],
  });

  static const empty = TopPerformers();

  final List<TopOrganizer> organizers;
  final List<TopEvent> events;
  final List<UserModel> attendees;
}

/// Firebase tab data: document counts + the last 14 `stats/daily_*` docs.
class QuotaSnapshot {
  const QuotaSnapshot({
    required this.counts,
    required this.days,
    required this.at,
  });

  final Map<TrackedCollection, int> counts;

  /// Oldest first, missing days as zeros; the last one is today (PKT).
  final List<DailyStats> days;
  final DateTime at;

  int get users => counts[TrackedCollection.users] ?? 0;
  int get documents => counts.values.fold(0, (s, v) => s + v);
  DailyStats get today => days.last;
  int get writesToday => QuotaLogic.writes(today);
  double get storageMb => QuotaLogic.totalMb(counts);

  double get writesRatio => writesToday / QuotaLogic.writesPerDay;
  double get storageRatio => storageMb / QuotaLogic.storageMb;

  /// Registered users = the most monthly active users there can be.
  double get authRatio => users / QuotaLogic.authMau;

  QuotaLevel get level =>
      QuotaLogic.overall([writesRatio, storageRatio, authRatio]);

  List<int> get writesTrend => [for (final d in days) QuotaLogic.writes(d)];
}
