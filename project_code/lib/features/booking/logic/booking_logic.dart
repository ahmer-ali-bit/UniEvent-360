import 'dart:math' as math;

import '../../../core/constants/enums.dart';
import '../../../core/router/route_names.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/pricing_calculator.dart';
import '../../../core/utils/roll_number_parser.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../notifications/logic/notification_logic.dart';

/// Who the ticket belongs to (null parts = walk-in guest without a roll).
typedef HolderFacts = ({
  String name,
  String? roll,
  String? department,
  String? batch,
  String? email,
});

/// Price of the current selection (unit × quantity, no discounts).
class BookingQuote {
  const BookingQuote({
    required this.type,
    required this.unitPrice,
    required this.quantity,
  });

  final PricingType type;
  final int unitPrice;
  final int quantity;

  int get total =>
      PricingCalculator.total(unitPrice: unitPrice, quantity: quantity);
  bool get isFree => total == 0;
}

/// Where a booking is in the payment flow (drives every M07 screen).
enum PaymentStage {
  /// Reserved and the hold is still running → pay now.
  holding,

  /// Live proof sent → the organizer is checking it.
  verifying,
  confirmed,
  rejected,

  /// Hold ran out (or was released).
  expired,
  cancelled,
}

/// Pure booking rules (no Firestore). Same numbers as `firestore.rules`.
abstract final class BookingLogic {
  /// One online ticket per student per event (also enforced by the rules).
  static const int perStudent = 1;
  static const int minHoldMinutes = 5;
  static const int maxHoldMinutes = 30;

  /// Payment methods of the sandbox (test) checkout.
  static const List<PaymentMethod> sandboxMethods = [
    PaymentMethod.jazzcash,
    PaymentMethod.easypaisa,
    PaymentMethod.card,
  ];

  /// One order per student per event.
  static String bookingId(String eventId, String uid) => '${eventId}_$uid';

  static String ticketId(String orderId, int seat) => '${orderId}_$seat';

  /// `{method}_{TID}` — the uniqueness lock of a live payment.
  static String paymentRefKey(PaymentMethod m, String reference) =>
      '${m.value}_$reference';

  static int holdMinutes(int setting) =>
      setting.clamp(minHoldMinutes, maxHoldMinutes);

  /// Seats this student may book now (0 = sold out).
  static int maxQuantity(int left) => math.max(0, math.min(left, perStudent));

  /// `(true, null)` when this user may reserve online.
  static (bool, String?) canReserve(
    UserModel? user,
    EventModel event, {
    DateTime? now,
  }) {
    if (user != null && user.role != UserRole.student) {
      return (false, 'Only student accounts can book tickets.');
    }
    return PricingCalculator.canBook(user, event, now: now);
  }

  static BookingQuote quote(
    UserModel? user,
    EventModel event,
    TicketTier tier,
    int quantity,
  ) {
    final type = PricingCalculator.resolvePricingType(user, event);
    return BookingQuote(
      type: type,
      unitPrice: PricingCalculator.unitPrice(
        tier,
        type,
        eventIsFree: event.isFree,
      ),
      quantity: quantity,
    );
  }

  static PaymentStage stage(BookingModel b, DateTime now) => switch (b.status) {
    BookingStatus.reserved =>
      b.isReservationExpiredAt(now)
          ? PaymentStage.expired
          : PaymentStage.holding,
    BookingStatus.pending => PaymentStage.verifying,
    BookingStatus.confirmed => PaymentStage.confirmed,
    BookingStatus.rejected => PaymentStage.rejected,
    BookingStatus.expired => PaymentStage.expired,
    BookingStatus.cancelled || BookingStatus.refunded => PaymentStage.cancelled,
  };

  /// "Ticket 1 of 2".
  static String ticketLabel(int index, int count) =>
      'Ticket ${index + 1} of $count';

  /// Attendee facts printed on the ticket (all read from the roll number).
  static HolderFacts holder(BookingModel b) {
    final info = RollNumberParser.parse(b.holderRoll ?? '');
    return (
      name: b.holderName,
      roll: info?.normalized ?? b.holderRoll,
      department: info?.program?.department.name,
      batch: info?.sessionLabel,
      email: info == null
          ? null
          : '${info.normalized.toLowerCase()}@${RollNumberParser.iubDomain}',
    );
  }

  /// How the student paid, for receipts.
  static String paidWith(BookingModel b) => switch (b.paymentMode) {
    PaymentMode.offline => 'Free ticket',
    PaymentMode.sandbox => '${b.paymentMethod.label} (sandbox test)',
    PaymentMode.live => '${b.paymentMethod.label} (verified by organizer)',
  };

  /// Opens Google Calendar with the event filled in (web + fallback).
  static Uri googleCalendarUrl({
    required String title,
    required DateTime start,
    required DateTime end,
    required String location,
    required String details,
  }) {
    String utc(DateTime d) {
      final u = d.toUtc();
      String two(int v) => v.toString().padLeft(2, '0');
      return '${u.year}${two(u.month)}${two(u.day)}T'
          '${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
    }

    return Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': title,
      'dates': '${utc(start)}/${utc(end)}',
      'location': location,
      'details': details,
    });
  }

  /// Reject reason as the rules accept it (5–200 chars).
  static String clampReason(String v) {
    final t = v.trim();
    return t.length > 200 ? t.substring(0, 200) : t;
  }

  static String shareText(BookingModel b) =>
      "I'm going to ${b.eventTitle} on "
      '${Formatters.dateWithDay(b.eventStartAt)} at '
      '${Formatters.time(b.eventStartAt)}'
      '${b.venueName.isEmpty ? '' : ' · ${b.venueName}'} '
      '(${b.quantity} × ${b.tierName}). Booked on UniEvent 360 🎟️';
}

/// Form checks for the checkout (client side; the rules check again).
abstract final class PaymentValidators {
  static final RegExp _wallet = RegExp(r'^03[0-9]{9}$');
  static final RegExp _iban = RegExp(r'^PK[0-9]{2}[A-Z]{4}[0-9A-Z]{16}$');
  static final RegExp _reference = RegExp(r'^[A-Z0-9]{6,24}$');

  static String digits(String v) => v.replaceAll(RegExp('[^0-9]'), '');

  /// JazzCash / EasyPaisa mobile account: 03XXXXXXXXX.
  static String? wallet(String? v) =>
      _wallet.hasMatch(digits(v ?? '')) ? null : 'Enter a valid 03XX number';

  static String? name(String? v) {
    final t = (v ?? '').trim();
    if (t.length < 3) return 'Enter the full account name';
    if (t.length > 60) return 'Max 60 characters';
    return null;
  }

  /// Luhn checksum (card numbers).
  static bool luhn(String number) {
    final d = digits(number);
    if (d.length < 13 || d.length > 19) return false;
    var sum = 0;
    for (var i = 0; i < d.length; i++) {
      var n = d.codeUnitAt(d.length - 1 - i) - 48;
      if (i.isOdd) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
    }
    return sum % 10 == 0;
  }

  static String? card(String? v) =>
      luhn(v ?? '') ? null : 'Enter a valid card number';

  /// MM/YY, not in the past.
  static String? expiry(String? v, {DateTime? now}) {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch((v ?? '').trim());
    if (m == null) return 'MM/YY';
    final month = int.parse(m.group(1)!);
    final year = 2000 + int.parse(m.group(2)!);
    if (month < 1 || month > 12) return 'Invalid month';
    // Valid until the last day of that month.
    final at = now ?? DateTime.now();
    return at.isBefore(DateTime(year, month + 1)) ? null : 'Card expired';
  }

  static String? cvv(String? v) =>
      RegExp(r'^\d{3,4}$').hasMatch((v ?? '').trim()) ? null : 'CVV';

  /// Sender account: wallet number, IBAN or account number.
  static String? account(String? v) {
    final t = (v ?? '').replaceAll(' ', '');
    if (t.length < 4) return 'Enter the account you paid from';
    if (t.length > 34) return 'Max 34 characters';
    return null;
  }

  /// TID as stored: UPPERCASE letters/digits only.
  static String normalizeReference(String v) =>
      v.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  static String? reference(String? v) =>
      _reference.hasMatch(normalizeReference(v ?? ''))
      ? null
      : 'Enter the 6–24 character transaction ID';

  static String normalizeIban(String v) =>
      v.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  static String? iban(String? v) => _iban.hasMatch(normalizeIban(v ?? ''))
      ? null
      : 'Enter a valid 24-character PK IBAN';

  /// Sandbox MPIN (4 digits) / OTP (6 digits).
  static String? pin(String? v, int length) =>
      RegExp('^\\d{$length}\$').hasMatch(v ?? '')
      ? null
      : 'Enter $length digits';
}

/// Notifications of the live (manual verify) flow.
abstract final class PaymentNotices {
  static const String submittedType = 'paymentSubmitted';
  static const String rejectedType = 'paymentRejected';

  /// To the organizer: a payment is waiting in the verification queue.
  static NotificationDraft submitted({
    required String eventTitle,
    required String holderName,
    required int amount,
  }) => NotificationDraft(
    type: submittedType,
    category: NotificationCategory.bookings,
    title: 'Payment to Verify',
    body: NotificationLogic.clip(
      '$holderName sent ${Formatters.currency(amount)} for '
      "'$eventTitle'. Check your account and approve it.",
      NotificationLogic.bodyMax,
    ),
    route: RouteNames.organizerPayments,
  );

  /// To the student: the organizer could not find the payment.
  static NotificationDraft rejected({
    required String eventTitle,
    required String bookingId,
    required String reason,
  }) => NotificationDraft(
    type: rejectedType,
    category: NotificationCategory.bookings,
    title: 'Payment Not Verified',
    body: NotificationLogic.clip(
      "Your payment for '$eventTitle' was not verified: $reason",
      NotificationLogic.bodyMax,
    ),
    route: RouteNames.paymentResult(bookingId),
  );
}
