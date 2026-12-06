import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/pricing_calculator.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/models/user_model.dart';
import '../../events/logic/event_form_logic.dart';
import '../../feedback/logic/feedback_logic.dart';

/// `extra` of `/event/:id`: the card's copy (shows at once) + its Hero tag.
class EventDetailsArgs {
  const EventDetailsArgs({required this.event, this.heroTag});
  final EventModel event;
  final String? heroTag;
}

/// What the bottom button of Event Details does.
enum CtaKind {
  book,
  free,
  waitlist,
  waitlisted,
  claimOffer,
  viewTicket,
  completePayment,
  rate,
  started,
  venueOnly,
  notOpen,
  studentsOnly,
  suspended,
  cancelled,
  ended,
}

/// Bottom-bar state: button text + an optional helper line.
class DetailsCta {
  const DetailsCta(this.kind, this.label, {this.note});

  final CtaKind kind;
  final String label;
  final String? note;

  bool get enabled => switch (kind) {
    CtaKind.book ||
    CtaKind.free ||
    CtaKind.waitlist ||
    CtaKind.waitlisted ||
    CtaKind.claimOffer ||
    CtaKind.viewTicket ||
    CtaKind.completePayment ||
    CtaKind.rate => true,
    _ => false,
  };
}

/// Live seats of one tier + the price THIS student pays for it.
class TierStock {
  const TierStock({
    required this.tier,
    required this.left,
    required this.capacity,
    required this.price,
  });

  final TicketTier tier;
  final int left;
  final int capacity;
  final int price;

  bool get soldOut => left <= 0;

  /// Last 10 seats or last 10 %.
  bool get fewLeft => !soldOut && (left <= 10 || left * 10 <= capacity);

  double get soldRatio =>
      capacity <= 0 ? 0 : ((capacity - left) / capacity).clamp(0, 1).toDouble();

  String get label => soldOut ? 'Sold out' : '${Formatters.number(left)} left';
}

/// Price row: "Starting from Rs. 500" + group chips + "You pay".
class PriceSummary {
  const PriceSummary({
    required this.isFree,
    required this.from,
    required this.single,
    required this.insiderLabel,
    required this.insiderPrice,
    this.outsiderLabel,
    this.outsiderPrice,
    this.youPay,
  });

  final bool isFree;

  /// Cheapest seat for this student.
  final int from;

  /// Only one tier → "Rs. 500" instead of "Starting from".
  final bool single;
  final String insiderLabel;
  final int insiderPrice;
  final String? outsiderLabel;
  final int? outsiderPrice;

  /// "Student rate (IT)" / "Outsider rate" (null for non-students).
  final String? youPay;

  String get headline => isFree
      ? 'Free entry'
      : single
      ? Formatters.currency(from, freeLabel: true)
      : 'Starting from ${Formatters.currency(from, freeLabel: true)}';
}

/// M06 — pure Event Details rules (no Firestore, fully unit-tested).
abstract final class EventDetailsLogic {
  /// Students can open published events only.
  static bool isPublic(EventModel e) =>
      e.status == EventStatus.approved ||
      e.status == EventStatus.postponed ||
      e.status == EventStatus.completed ||
      e.status == EventStatus.cancelled;

  static bool _allFree(EventModel e) =>
      e.isFree || e.tiers.isEmpty || e.tiers.values.every((t) => t.isFree);

  // ───────────────────────── Pricing ─────────────────────────

  static String _groupCode(EventModel e) => switch (e.level) {
    EventLevel.university => '',
    EventLevel.faculty => IubDirectory.faculty(e.facultyCode)?.code ?? '',
    EventLevel.department =>
      IubDirectory.department(e.departmentCode)?.code ?? '',
  };

  static PriceSummary price(UserModel? user, EventModel e) {
    final tiers = e.sortedTiers;
    final free = _allFree(e);
    final type = PricingCalculator.resolvePricingType(user, e);
    int min(int Function(TicketTier) f) =>
        tiers.isEmpty ? 0 : tiers.map(f).reduce((a, b) => a < b ? a : b);
    final code = _groupCode(e);
    final insider = e.level == EventLevel.university || code.isEmpty
        ? 'Students'
        : '$code students';
    final outsiders = EventFormLogic.outsidersOn(e);
    String? youPay;
    if (user != null && user.isIubStudent && !free) {
      youPay = type == PricingType.student
          ? (code.isEmpty || e.level == EventLevel.university
                ? 'Student rate'
                : 'Student rate ($code)')
          : 'Outsider rate';
    }
    return PriceSummary(
      isFree: free,
      from: free ? 0 : min((t) => PricingCalculator.unitPrice(t, type)),
      single: tiers.length <= 1,
      insiderLabel: insider,
      insiderPrice: free ? 0 : min((t) => t.studentPrice),
      outsiderLabel: outsiders && !free ? 'Outsiders' : null,
      outsiderPrice: outsiders && !free ? min((t) => t.outsiderPrice) : null,
      youPay: youPay,
    );
  }

  // ───────────────────────── Seats ─────────────────────────

  /// Every tier with its live seats. A tier without an inventory doc yet
  /// shows its full capacity.
  static List<TierStock> stocks(
    EventModel e,
    Map<String, InventoryModel> inventory,
    UserModel? user,
  ) {
    final type = PricingCalculator.resolvePricingType(user, e);
    final free = _allFree(e);
    return [
      for (final t in e.sortedTiers)
        TierStock(
          tier: t,
          left: inventory[t.id]?.available ?? t.capacity,
          capacity: inventory[t.id]?.capacity ?? t.capacity,
          price: PricingCalculator.unitPrice(t, type, eventIsFree: free),
        ),
    ];
  }

  static bool allSoldOut(List<TierStock> s) =>
      s.isNotEmpty && s.every((t) => t.soldOut);

  // ───────────────────────── Audience ─────────────────────────

  /// (open to outsiders, label) for the audience pill.
  static (bool, String) audience(EventModel e) {
    final group = EventFormLogic.outsiderGroup(e.level);
    if (group == null) return (true, 'Open to all IUB students');
    if (e.allowOutsiders) {
      return (true, 'Open to outsiders · ${group.toLowerCase()} welcome');
    }
    return (false, 'IUB ${EventFormLogic.audienceName(e)} students only');
  }

  // ───────────────────────── Bottom button ─────────────────────────

  static DetailsCta cta({
    required EventModel event,
    required UserModel? user,
    required BookingModel? booking,
    required List<TierStock> stocks,
    required DateTime now,
    WaitlistEntry? waitlist,
    int? position,
    int? feedbackDays,
  }) {
    final e = event;
    if (e.status == EventStatus.cancelled) {
      return const DetailsCta(
        CtaKind.cancelled,
        'Event cancelled',
        note: 'Paid bookings are refunded automatically.',
      );
    }
    if (!e.endAt.isAfter(now) || e.status == EventStatus.completed) {
      final days = feedbackDays;
      if (days != null &&
          (booking?.isConfirmed ?? false) &&
          FeedbackLogic.inWindow(e, now, days)) {
        return DetailsCta(
          CtaKind.rate,
          'Rate this Event',
          note:
              'Ratings are open until '
              '${Formatters.date(FeedbackLogic.windowEnd(e, days))}.',
        );
      }
      return const DetailsCta(CtaKind.ended, 'Event ended');
    }
    if (booking != null) {
      if (booking.isConfirmed) {
        return const DetailsCta(CtaKind.viewTicket, 'View My Ticket');
      }
      if (booking.isPending) {
        return const DetailsCta(
          CtaKind.completePayment,
          'Payment Under Review',
          note: 'The organizer is checking your payment.',
        );
      }
      if (booking.status == BookingStatus.reserved &&
          !booking.isReservationExpiredAt(now)) {
        return const DetailsCta(
          CtaKind.completePayment,
          'Complete Payment',
          note: 'Your seat is held for a few minutes.',
        );
      }
    }
    if (!e.startAt.isAfter(now)) {
      return const DetailsCta(
        CtaKind.started,
        'Booking closed',
        note: 'This event has already started.',
      );
    }
    if (!e.bookingMode.allowsOnline || !e.onlineBookingEnabled) {
      return const DetailsCta(
        CtaKind.venueOnly,
        'Tickets available at venue',
        note: 'Online booking is off for this event.',
      );
    }
    if (user != null && !user.isActive) {
      return const DetailsCta(
        CtaKind.suspended,
        'Account suspended',
        note: 'Please contact support.',
      );
    }
    if (user == null || !user.isIubStudent) {
      return const DetailsCta(
        CtaKind.studentsOnly,
        'Students only',
        note: 'Only IUB students can book tickets.',
      );
    }
    if (!e.allowOutsiders &&
        PricingCalculator.resolvePricingType(user, e) == PricingType.outsider) {
      return DetailsCta(
        CtaKind.notOpen,
        'Not open to outsiders',
        note: audience(e).$2,
      );
    }
    final w = waitlist;
    if (w != null && w.isOfferActiveAt(now)) {
      return DetailsCta(
        CtaKind.claimOffer,
        'Book Now',
        note:
            'A ticket is held for you until '
            '${Formatters.time(w.offerExpiresAt ?? now)}.',
      );
    }
    if (w != null && w.isWaiting) {
      return DetailsCta(
        CtaKind.waitlisted,
        position == null
            ? "You're on the waitlist"
            : "You're #$position in queue",
        note: "We'll notify you when a ticket opens up.",
      );
    }
    if (allSoldOut(stocks)) {
      return const DetailsCta(
        CtaKind.waitlist,
        'Join Waitlist',
        note: 'All tickets are sold out.',
      );
    }
    final open = stocks.where((s) => !s.soldOut).map((s) => s.price);
    final cheapest = open.isEmpty ? 0 : open.reduce((a, b) => a < b ? a : b);
    if (_allFree(e) || cheapest == 0) {
      return const DetailsCta(CtaKind.free, 'Free — Get Ticket');
    }
    return DetailsCta(
      CtaKind.book,
      'Book Now - ${Formatters.currency(cheapest)}',
    );
  }

  /// Next moment the button can change by itself (start, end, the end
  /// of a seat hold or of a waitlist offer). Null = nothing ahead.
  static DateTime? nextChange(
    EventModel e,
    BookingModel? booking,
    DateTime now, {
    WaitlistEntry? waitlist,
  }) {
    final times = [
      e.startAt,
      e.endAt,
      ?booking?.reservedUntil,
      ?waitlist?.offerExpiresAt,
    ].where((t) => t.isAfter(now)).toList()..sort();
    return times.isEmpty ? null : times.first;
  }

  // ───────────────────────── Misc ─────────────────────────

  /// ("4.8", "(124 reviews)") or null without ratings.
  static (String, String)? rating(EventModel e) {
    final c = e.counters;
    if (c.ratingCount <= 0) return null;
    final reviews = c.ratingCount == 1 ? 'review' : 'reviews';
    return (
      e.averageRating.toStringAsFixed(1),
      '(${Formatters.number(c.ratingCount)} $reviews)',
    );
  }

  static String shareText(EventModel e) {
    final venue = e.venueName.trim().isEmpty ? 'IUB' : e.venueName.trim();
    return 'Check out ${e.title} on UniEvent 360 — '
        '${Formatters.dateWithDay(e.startAt)}, '
        '${Formatters.time(e.startAt)} at $venue';
  }

  /// Gallery page index from `?index=` (clamped).
  static int galleryIndex(String? raw, int count) {
    final i = int.tryParse(raw ?? '') ?? 0;
    if (count <= 0) return 0;
    return i.clamp(0, count - 1);
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Upcoming events with a speaker of the same name (cached list).
  static List<EventModel> otherEventsBy(
    String speakerName,
    Iterable<EventModel> events, {
    required String excludeId,
    int max = 6,
  }) {
    final name = _norm(speakerName);
    if (name.isEmpty) return const [];
    return events
        .where(
          (e) =>
              e.id != excludeId && e.speakers.any((s) => _norm(s.name) == name),
        )
        .take(max)
        .toList(growable: false);
  }

  /// Chips under the speaker name.
  static List<String> speakerChips(SpeakerModel s) => [
    for (final v in [s.designation, s.organization])
      if (v.trim().isNotEmpty) v.trim(),
  ];
}
