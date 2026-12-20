import '../../features/reports/logic/report_logic.dart';
import 'event_model.dart';
import 'event_sub_models.dart';
import 'volunteer_models.dart';

/// Bookings aggregate: count, `Σ total`, `Σ refund.amount`.
class Money {
  const Money({this.count = 0, this.total = 0, this.refunds = 0});

  final int count;
  final int total;
  final int refunds;

  /// Kept money (same rule as the M20 bookings summary).
  int get net => total - refunds;
}

/// Reports tab: revenue per bucket + the period's events.
class OverviewData {
  const OverviewData({
    required this.period,
    required this.buckets,
    required this.money,
    required this.previous,
    required this.events,
    required this.revenue,
    required this.at,
    required this.reads,
  });

  final ReportPeriod period;
  final List<ReportBucket> buckets;

  /// Confirmed bookings created in each bucket.
  final List<Money> money;
  final Money previous;

  /// Events starting in the period, newest first.
  final List<EventModel> events;

  /// Net revenue per event id (loaded for the visible rows).
  final Map<String, int> revenue;
  final DateTime at;
  final int reads;

  int get totalRevenue => money.fold(0, (s, m) => s + m.net);
  int get totalBookings => money.fold(0, (s, m) => s + m.count);
  double? get revenueTrend => ReportLogic.trend(totalRevenue, previous.net);
  double? get attendance => ReportLogic.attendance(events, at);
  (double?, int) get rating => ReportLogic.ratings(events);
  List<double> get series => [for (final m in money) m.net.toDouble()];
  bool get hasRevenue => money.any((m) => m.net != 0);

  OverviewData withRevenue(Map<String, int> more) => OverviewData(
    period: period,
    buckets: buckets,
    money: money,
    previous: previous,
    events: events,
    revenue: {...revenue, ...more},
    at: at,
    reads: reads,
  );
}

/// One ticket tier of the event report.
class TierReport {
  const TierReport({
    required this.name,
    required this.capacity,
    required this.sold,
    required this.money,
  });

  final String name;
  final int capacity;
  final int sold;
  final Money money;
}

/// Everything on `/o/event/:id/report`.
class EventReport {
  const EventReport({
    required this.event,
    required this.live,
    required this.tiers,
    required this.online,
    required this.walkIn,
    required this.refunded,
    required this.cancelled,
    required this.liveMode,
    required this.stars,
    required this.reviews,
    required this.waitJoined,
    required this.waitConverted,
    required this.team,
    required this.at,
    required this.reads,
  });

  final EventModel event;
  final LiveStatsModel live;
  final List<TierReport> tiers;

  /// Confirmed bookings per channel.
  final Money online;
  final Money walkIn;
  final Money refunded;
  final Money cancelled;

  /// Confirmed online bookings paid in live mode.
  final Money liveMode;

  /// Feedback count per rating: index 0 = 1★ … 4 = 5★.
  final List<int> stars;
  final List<FeedbackModel> reviews;
  final int waitJoined;
  final int waitConverted;

  /// Every assignment (removed ones too: their scans still count).
  final List<VolunteerAssignment> team;
  final DateTime at;
  final int reads;

  int get closedCount => refunded.count + cancelled.count;
  int get bookingsTotal => online.count + walkIn.count + closedCount;
  int get revenue => online.net + walkIn.net;
  int get liveRevenue => liveMode.net;
  int get sandboxRevenue {
    final v = online.net - liveMode.net;
    return v < 0 ? 0 : v;
  }

  int get cashRevenue => walkIn.net;
  int get refundCount => refunded.count;
  int get refundAmount =>
      refunded.refunds + cancelled.refunds + online.refunds + walkIn.refunds;

  int get seats => event.counters.bookings;
  int get scanned => live.valid;
  double? get attendance => ReportLogic.ratio(scanned, seats);
  List<(String, int)> get gates => ReportLogic.gates(live.gateCounts);
  List<int> get hours => ReportLogic.hours(live.hourly);
  int? get peakHour => ReportLogic.peak(hours);

  int get ratingCount => stars.fold(0, (s, v) => s + v);
  double? get rating {
    if (ratingCount == 0) return null;
    var sum = 0;
    for (var i = 0; i < stars.length; i++) {
      sum += stars[i] * (i + 1);
    }
    return sum / ratingCount;
  }

  /// Up to 3 written reviews, best rated first.
  List<FeedbackModel> get topReviews =>
      reviews.where((f) => (f.review ?? '').trim().isNotEmpty).take(3).toList();

  double? get waitRate => ReportLogic.ratio(waitConverted, waitJoined);

  /// Volunteers with scans, most first.
  List<VolunteerAssignment> get scanners {
    final list = team.where((a) => a.scanCount > 0).toList()
      ..sort((a, b) {
        final c = b.scanCount.compareTo(a.scanCount);
        return c != 0 ? c : a.volunteerName.compareTo(b.volunteerName);
      });
    return list;
  }

  int get volunteerScans => team.fold(0, (s, a) => s + a.scanCount);
}
