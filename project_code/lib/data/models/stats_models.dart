import 'package:equatable/equatable.dart';

import 'model_utils.dart';

/// `stats/global` — app-wide counters (FieldValue.increment).
class GlobalStats extends Equatable {
  const GlobalStats({
    this.totalUsers = 0,
    this.totalEvents = 0,
    this.totalBookings = 0,
    this.revenueLive = 0,
    this.revenueSandbox = 0,
    this.revenueCash = 0,
    this.refundsTotal = 0,
    this.updatedAt,
  });

  static const GlobalStats empty = GlobalStats();

  final int totalUsers;
  final int totalEvents;
  final int totalBookings;
  final int revenueLive;
  final int revenueSandbox;
  final int revenueCash;
  final int refundsTotal;
  final DateTime? updatedAt;

  factory GlobalStats.fromMap(Map<String, dynamic> m) => GlobalStats(
    totalUsers: Fx.integer(m['totalUsers']),
    totalEvents: Fx.integer(m['totalEvents']),
    totalBookings: Fx.integer(m['totalBookings']),
    revenueLive: Fx.integer(m['revenueLive']),
    revenueSandbox: Fx.integer(m['revenueSandbox']),
    revenueCash: Fx.integer(m['revenueCash']),
    refundsTotal: Fx.integer(m['refundsTotal']),
    updatedAt: Fx.dateOrNull(m['updatedAt']),
  );

  @override
  List<Object?> get props => [
    totalUsers,
    totalEvents,
    totalBookings,
    revenueLive,
    revenueSandbox,
    revenueCash,
    refundsTotal,
    updatedAt,
  ];
}

/// `stats/daily_{yyyyMMdd}` — per-day counters for charts.
class DailyStats extends Equatable {
  const DailyStats({
    required this.date,
    this.newUsers = 0,
    this.bookings = 0,
    this.revenueLive = 0,
    this.revenueSandbox = 0,
    this.revenueCash = 0,
    this.refunds = 0,
    this.scans = 0,
  });

  /// PKT day key `yyyyMMdd`.
  final String date;
  final int newUsers;
  final int bookings;
  final int revenueLive;
  final int revenueSandbox;
  final int revenueCash;
  final int refunds;
  final int scans;

  factory DailyStats.fromMap(Map<String, dynamic> m, String id) => DailyStats(
    date: Fx.str(m['date'], id.replaceFirst('daily_', '')),
    newUsers: Fx.integer(m['newUsers']),
    bookings: Fx.integer(m['bookings']),
    revenueLive: Fx.integer(m['revenueLive']),
    revenueSandbox: Fx.integer(m['revenueSandbox']),
    revenueCash: Fx.integer(m['revenueCash']),
    refunds: Fx.integer(m['refunds']),
    scans: Fx.integer(m['scans']),
  );

  @override
  List<Object?> get props => [
    date,
    newUsers,
    bookings,
    revenueLive,
    revenueSandbox,
    revenueCash,
    refunds,
    scans,
  ];
}
