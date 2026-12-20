import 'dart:math' as math;

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/utils/pricing_calculator.dart';
import '../../../core/utils/roll_number_parser.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/models/user_model.dart';

/// M20 — chips of All Bookings.
enum BookingFilter {
  all('All'),
  online('Online'),
  walkIn('Walk-in'),
  cancelled('Cancelled'),
  refunded('Refunded');

  const BookingFilter(this.label);
  final String label;

  /// Statuses shown (reserved / expired / rejected holds are noise).
  List<BookingStatus> get statuses => switch (this) {
    cancelled => const [BookingStatus.cancelled],
    refunded => const [BookingStatus.refunded],
    _ => const [
      BookingStatus.confirmed,
      BookingStatus.pending,
      BookingStatus.cancelled,
      BookingStatus.refunded,
    ],
  };

  BookingChannel? get channel => switch (this) {
    online => BookingChannel.online,
    walkIn => BookingChannel.walkIn,
    _ => null,
  };

  /// Money line: "collected" (confirmed) or "refunded".
  bool get showsRefunds => this == cancelled || this == refunded;
}

/// M20 — how the counter is paid for a walk-in ticket.
enum WalkInPay {
  cash('Pay via Cash', PaymentMethod.cash),
  account('Pay via Account', PaymentMethod.bank),
  free('Free (complimentary)', PaymentMethod.free);

  const WalkInPay(this.label, this.method);
  final String label;
  final PaymentMethod method;
}

/// M20 — why the organizer gives money back.
enum RefundReason {
  changeOfPlans('Change of Plans'),
  duplicate('Duplicate Booking'),
  eventIssue('Event Issue'),
  other('Other');

  const RefundReason(this.label);
  final String label;
}

/// Bookings count + money of the current filter (server aggregations).
class BookingSummary {
  const BookingSummary({required this.count, required this.amount});
  final int count;
  final int amount;
}

/// The person a walk-in ticket is issued to: an IUB roll number, with
/// the app account linked when the student has one.
class WalkInHolder {
  const WalkInHolder({
    required this.roll,
    required this.name,
    this.uid,
    this.departmentCode,
    this.facultyCode,
    this.departmentName,
  });

  /// From the student's app profile (name is locked).
  factory WalkInHolder.fromUser(UserModel u) => WalkInHolder(
    roll: u.rollNumber ?? '',
    name: u.name,
    uid: u.uid,
    departmentCode: u.departmentCode,
    facultyCode: u.facultyCode,
    departmentName:
        IubDirectory.department(u.departmentCode)?.name ?? u.departmentCode,
  );

  /// No app account: department comes from the roll number.
  factory WalkInHolder.fromRoll(RollNumberInfo info, String name) {
    final d = info.program?.department;
    return WalkInHolder(
      roll: info.normalized,
      name: name.trim(),
      departmentCode: d?.code,
      facultyCode: d?.facultyCode,
      departmentName: d?.name,
    );
  }

  final String roll;
  final String name;
  final String? uid;
  final String? departmentCode;
  final String? facultyCode;
  final String? departmentName;

  bool get registered => uid != null;
}

abstract final class InventoryLogic {
  static const int noteMax = 200;
  static const int nameMin = 3;
  static const int nameMax = 60;

  /// Linked student → their normal booking doc (one per event);
  /// no account → keyed by the roll number.
  static String walkInBookingId(String eventId, WalkInHolder h) =>
      h.uid != null ? '${eventId}_${h.uid}' : '${eventId}_r${h.roll}';

  /// Walk-in sales: approved / postponed, sold at the venue, not ended.
  static (bool, String?) canIssue(EventModel e, DateTime now) {
    if (!e.bookingMode.allowsWalkIn) {
      return (false, 'This event sells tickets online only.');
    }
    if (e.status != EventStatus.approved && e.status != EventStatus.postponed) {
      return (false, 'Walk-in tickets open once the event is approved.');
    }
    if (!e.endAt.isAfter(now)) return (false, 'This event has ended.');
    return (true, null);
  }

  /// Same rule as [PricingCalculator.resolvePricingType], from codes.
  static PricingType pricingFor(EventModel e, WalkInHolder h) =>
      switch (e.level) {
        EventLevel.university => PricingType.student,
        EventLevel.faculty =>
          h.facultyCode != null && h.facultyCode == e.facultyCode
              ? PricingType.student
              : PricingType.outsider,
        EventLevel.department =>
          h.departmentCode != null && h.departmentCode == e.departmentCode
              ? PricingType.student
              : PricingType.outsider,
      };

  static (bool, String?) canAttend(EventModel e, WalkInHolder h) {
    if (e.allowOutsiders || pricingFor(e, h) == PricingType.student) {
      return (true, null);
    }
    final who = e.level == EventLevel.faculty ? 'faculty' : 'department';
    return (false, 'Only students of this $who can attend.');
  }

  /// "Free" = complimentary ticket (0 per seat).
  static int unitPrice(
    EventModel e,
    TicketTier tier,
    PricingType type, {
    required bool free,
  }) =>
      free ? 0 : PricingCalculator.unitPrice(tier, type, eventIsFree: e.isFree);

  static int maxQuantity(InventoryModel? inv, int settingMax) =>
      math.max(0, math.min(inv?.available ?? 0, math.min(settingMax, 10)));

  static String? holderName(String? v) {
    final n = (v ?? '').trim();
    if (n.length < nameMin) return 'Enter the full name';
    if (n.length > nameMax) return 'Name is too long';
    return null;
  }

  // ───────────────────────── Refund / cancel ─────────────────────────

  /// Paid money that is still with the organizer.
  static int maxRefund(BookingModel b) =>
      math.max(0, b.total - b.refundedAmount);

  static (bool, String?) canRefund(
    BookingModel b,
    EventModel? e,
    List<TicketModel> tickets,
    DateTime now,
  ) {
    if (b.status != BookingStatus.confirmed) {
      return (false, 'Only confirmed bookings can be changed.');
    }
    if (e == null) return (false, 'Event details are still loading.');
    if (e.status != EventStatus.cancelled &&
        e.effectiveStatusAt(now) == EventStatus.completed) {
      return (false, 'Refunds are closed — the event has ended.');
    }
    if (tickets.any((t) => t.isUsed)) {
      return (false, 'A ticket of this booking was already scanned.');
    }
    if (b.activeSeats <= 0) return (false, 'No active tickets left.');
    return (true, null);
  }

  static String? refundAmount(String? raw, int max) {
    final v = int.tryParse((raw ?? '').replaceAll(RegExp('[^0-9]'), ''));
    if (v == null || v <= 0) return 'Enter the amount';
    if (v > max) return 'Max refundable is Rs. $max';
    return null;
  }

  /// Honest line on how the money goes back.
  static String refundNotice(BookingModel b) => switch (b.paymentMode) {
    PaymentMode.offline =>
      'Hand the cash back at the counter — the app records the refund '
          'and cancels the tickets at once.',
    PaymentMode.live =>
      'Send the money back to the student\'s ${b.paymentMethod.label} '
          'account — the app records it and cancels the tickets.',
    PaymentMode.sandbox =>
      'Sandbox (test) payment — no real money moves. The tickets are '
          'cancelled at once.',
  };

  static String channelLabel(BookingModel b) =>
      b.channel == BookingChannel.walkIn
      ? switch (b.paymentMethod) {
          PaymentMethod.cash => 'Cash',
          PaymentMethod.bank => 'Account',
          _ => 'Walk-in',
        }
      : 'Online';

  /// Local search over loaded rows (name, roll or booking code).
  static bool matches(BookingModel b, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return b.holderName.toLowerCase().contains(q) ||
        (b.holderRoll ?? '').toLowerCase().contains(q) ||
        b.bookingCode.toLowerCase().contains(q);
  }

  // ───────────────────────── Inventory totals ─────────────────────────

  static int capacity(List<InventoryModel> inv) =>
      inv.fold(0, (s, i) => s + i.capacity);
  static int sold(List<InventoryModel> inv) =>
      inv.fold(0, (s, i) => s + i.sold);
  static int available(List<InventoryModel> inv) =>
      inv.fold(0, (s, i) => s + i.available);
  static int held(List<InventoryModel> inv) =>
      inv.fold(0, (s, i) => s + i.heldForWaitlist);

  static double ratio(List<InventoryModel> inv) {
    final c = capacity(inv);
    return c == 0 ? 0 : (sold(inv) / c).clamp(0, 1).toDouble();
  }

  static int percent(int part, int whole) =>
      whole == 0 ? 0 : (part * 100 / whole).round();
}
