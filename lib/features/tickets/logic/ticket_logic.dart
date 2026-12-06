import '../../../core/constants/enums.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../events/logic/refund_policy.dart';
import '../../lifecycle/logic/lifecycle_logic.dart';

/// Wallet tabs. Upcoming + Past split active / used tickets by start time.
enum TicketTab {
  upcoming('Upcoming'),
  past('Past'),
  cancelled('Cancelled');

  const TicketTab(this.label);
  final String label;
}

/// What the chip on a ticket says.
enum TicketBadge {
  confirmed('Confirmed'),
  live('Live now'),
  postponed('Postponed'),
  eventCancelled('Event cancelled'),
  used('Used'),
  missed('Missed'),
  cancelled('Cancelled'),
  refunded('Refunded');

  const TicketBadge(this.label);
  final String label;
}

/// One wallet card = the tickets of one booking inside a tab.
class TicketGroup {
  const TicketGroup(this.tickets);

  final List<TicketModel> tickets;

  TicketModel get first => tickets.first;
  String get bookingId => first.bookingId;
  int get count => tickets.length;
}

/// M08 — pure wallet rules (shared by provider, screens and tests).
abstract final class TicketLogic {
  /// Events that started less than this ago stay in Upcoming.
  static const pastAfter = Duration(hours: 12);

  static DateTime pastCutoff(DateTime now) => now.subtract(pastAfter);

  /// Keeps the query order; seats sorted inside each booking.
  static List<TicketGroup> group(Iterable<TicketModel> tickets) {
    final map = <String, List<TicketModel>>{};
    for (final t in tickets) {
      (map[t.bookingId] ??= []).add(t);
    }
    return [
      for (final list in map.values)
        TicketGroup(list..sort((a, b) => a.seat.compareTo(b.seat))),
    ];
  }

  static bool matches(TicketGroup g, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final t = g.first;
    return [
      t.eventTitle,
      t.venueName,
      t.tierName,
      t.bookingCode,
    ].any((s) => s.toLowerCase().contains(q));
  }

  static TicketBadge badge(TicketModel t, EventModel? e, DateTime now) {
    switch (t.status) {
      case TicketStatus.refunded:
        return TicketBadge.refunded;
      case TicketStatus.cancelled:
        return TicketBadge.cancelled;
      case TicketStatus.used:
        return TicketBadge.used;
      case TicketStatus.active:
        break;
    }
    if (e?.status == EventStatus.cancelled) return TicketBadge.eventCancelled;
    final start = e?.startAt ?? t.eventStartAt;
    final end = e?.endAt ?? start.add(const Duration(hours: 2));
    if (end.isBefore(now)) return TicketBadge.missed;
    if (!start.isAfter(now)) return TicketBadge.live;
    if (e?.status == EventStatus.postponed) return TicketBadge.postponed;
    return TicketBadge.confirmed;
  }

  /// The first still-active ticket decides, otherwise the first one.
  static TicketBadge groupBadge(TicketGroup g, EventModel? e, DateTime now) =>
      badge(
        g.tickets.firstWhere((t) => t.isActive, orElse: () => g.first),
        e,
        now,
      );

  /// `#UE2510254789` (one seat) or `#UE2510254789-2`.
  static String displayId(TicketModel t, int seats) =>
      seats > 1 ? '#${t.bookingCode}-${t.seat}' : '#${t.bookingCode}';

  static bool showCancel(TicketModel t) => t.isActive && !t.isGuest;

  /// Owner self-cancel — the same checks as the Firestore rules.
  static (bool, String?) canCancel(
    TicketModel t,
    BookingModel b,
    EventModel? e,
    DateTime now,
  ) {
    if (!showCancel(t)) {
      return (false, 'This ticket can no longer be cancelled.');
    }
    if (b.paymentMode == PaymentMode.live) {
      return (
        false,
        'You paid the organizer directly — ask them for the refund.',
      );
    }
    if (b.channel == BookingChannel.walkIn) {
      return (false, 'Walk-in tickets are refunded at the venue counter.');
    }
    if (e == null) return (false, 'Event details are still loading.');
    if (e.status == EventStatus.cancelled) {
      return (false, 'The event was cancelled — the organizer refunds you.');
    }
    if (e.status != EventStatus.approved && e.status != EventStatus.postponed) {
      return (false, 'This event is closed.');
    }
    // M22 — after a postponement everyone may opt out for a full refund.
    if (t.price > 0 &&
        !e.refundAllowed &&
        !LifecycleLogic.isOptOutOpen(e, now)) {
      return (false, 'Refunds are not allowed for this event.');
    }
    if (e.startAt.isBefore(now.add(e.cancelWindow))) {
      return (
        false,
        'Cancellation closed ${RefundPolicy.window(e.cancelWindow.inHours)} '
            'before the event.',
      );
    }
    return (true, null);
  }
}
