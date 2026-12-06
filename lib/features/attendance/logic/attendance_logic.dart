import 'package:intl/intl.dart';

import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/models/volunteer_models.dart';
import '../../scanner/logic/scan_logic.dart';
import '../../volunteers/logic/volunteer_logic.dart';

/// Where the selected event stands for the gates.
enum AttendancePhase {
  live('LIVE'),
  upcoming('UPCOMING'),
  ended('ENDED');

  const AttendancePhase(this.label);
  final String label;
}

/// Result chip of a feed row.
enum FeedKind {
  valid('Valid'),
  walkIn('Walk-in'),
  rejected('Rejected');

  const FeedKind(this.label);
  final String label;
}

/// Ring + stat grid figures.
class AttendanceSummary {
  const AttendanceSummary({
    required this.entered,
    required this.total,
    required this.rejected,
    required this.walkIns,
  });

  /// Valid entries (each ticket once).
  final int entered;

  /// Tickets sold (sum of inventory `sold`).
  final int total;
  final int rejected;

  /// Walk-in tickets sold at the venue.
  final int walkIns;

  /// Ticket holders not inside yet.
  int get pending => total > entered ? total - entered : 0;

  /// 0..1 for the ring.
  double get ratio => total == 0 ? 0 : (entered / total).clamp(0, 1).toDouble();

  int get percent => (ratio * 100).round();
}

/// One "Gate-wise Breakdown" row.
class GateRow {
  const GateRow({
    required this.gate,
    required this.scans,
    required this.mine,
    required this.open,
  });

  final String gate;

  /// Valid entries through this gate.
  final int scans;
  final bool mine;

  /// A volunteer is assigned here (closed = scans but nobody now).
  final bool open;
}

/// M17 — pure live-attendance rules (figures, gates, feed).
abstract final class AttendanceLogic {
  /// Recent Scans page (live head + every "Load more").
  static const int pageSize = 15;

  /// Teammates read once per event to know the open gates.
  static const int teamLimit = 100;

  /// Gates open (and the badge says LIVE) from start − 2 h until the end.
  static AttendancePhase phase(VolunteerAssignment a, DateTime now) {
    if (!now.isBefore(a.eventEndAt)) return AttendancePhase.ended;
    if (now.isBefore(a.eventStartAt.subtract(ScanLogic.leadTime))) {
      return AttendancePhase.upcoming;
    }
    return AttendancePhase.live;
  }

  /// Banner under the header (null while the gates are open).
  static String? note(VolunteerAssignment a, DateTime now) => switch (phase(
    a,
    now,
  )) {
    AttendancePhase.live => null,
    AttendancePhase.upcoming =>
      'Gates open at '
          '${Formatters.time(a.eventStartAt.subtract(ScanLogic.leadTime))}, '
          '${Formatters.date(a.eventStartAt)}. Figures update live from '
          'the first scan.',
    AttendancePhase.ended =>
      'This event has ended. These are the final figures.',
  };

  static int totalSold(Iterable<InventoryModel> tiers) =>
      tiers.fold(0, (sum, t) => sum + t.sold);

  static AttendanceSummary summary(LiveStatsModel s, int sold) =>
      AttendanceSummary(
        entered: s.valid,
        total: sold,
        rejected: s.rejected,
        walkIns: s.walkIns,
      );

  /// My gate + every gate with scans + every staffed gate, by number.
  /// [staffed] null = unknown (no gate is shown as closed).
  static List<GateRow> gates(
    Map<String, int> counts,
    String myGate,
    Set<String>? staffed,
  ) {
    final names = {
      myGate,
      ...counts.keys,
      ...?staffed,
    }.where((g) => g.isNotEmpty);
    final rows = [
      for (final g in names)
        GateRow(
          gate: g,
          scans: counts[g] ?? 0,
          mine: g == myGate,
          open: g == myGate || staffed == null || staffed.contains(g),
        ),
    ];
    rows.sort((a, b) {
      final c = VolunteerLogic.gateNumber(
        a.gate,
      ).compareTo(VolunteerLogic.gateNumber(b.gate));
      return c != 0 ? c : a.gate.compareTo(b.gate);
    });
    return rows;
  }

  /// Bar length: share of the busiest gate.
  static double barRatio(GateRow r, List<GateRow> all) {
    final top = all.fold(0, (m, g) => g.scans > m ? g.scans : m);
    return top == 0 ? 0 : r.scans / top;
  }

  /// Newest first; ties by id (scans never change, so ids are kept once).
  static List<ScanModel> merge(
    Iterable<ScanModel> current,
    Iterable<ScanModel> incoming,
  ) {
    final byId = {for (final s in current) s.id: s};
    for (final s in incoming) {
      byId[s.id] = s;
    }
    final list = byId.values.toList()
      ..sort((a, b) {
        final c = b.at.compareTo(a.at);
        return c != 0 ? c : b.id.compareTo(a.id);
      });
    return list;
  }

  static FeedKind kind(ScanModel s) {
    if (!s.result.isValid) return FeedKind.rejected;
    return s.walkIn ? FeedKind.walkIn : FeedKind.valid;
  }

  /// Holder name, or what the scan was ("Fake ticket").
  static String title(ScanModel s) {
    final n = s.holderName?.trim() ?? '';
    return n.isEmpty ? s.result.label : n;
  }

  /// `9:41:12 AM` (PKT).
  static String clock(DateTime at) =>
      DateFormat('h:mm:ss a').format(DateUtilsX.toPkt(at));
}
