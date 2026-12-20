import '../../data/models/event_model.dart';
import '../../data/models/user_model.dart';
import '../constants/enums.dart';

/// Pure pricing rules (Context Section 8 — "Pricing"). No Firestore, fully tested.
///
/// Only IUB students book. "Outsider" = an IUB student from outside the
/// event's own group:
/// - University-level event → no outsiders, everyone pays the one price.
/// - Faculty-level → students of other faculties are outsiders.
/// - Department-level → students of other departments are outsiders.
/// - Outsider + `allowOutsiders == false` → booking blocked.
abstract final class PricingCalculator {
  static PricingType resolvePricingType(UserModel? user, EventModel event) =>
      switch (event.level) {
        EventLevel.university => PricingType.student,
        EventLevel.faculty =>
          user?.facultyCode != null && user?.facultyCode == event.facultyCode
              ? PricingType.student
              : PricingType.outsider,
        EventLevel.department =>
          user?.departmentCode != null &&
                  user?.departmentCode == event.departmentCode
              ? PricingType.student
              : PricingType.outsider,
      };

  /// `(true, null)` when the user may book online, otherwise `(false, reason)`.
  static (bool, String?) canBook(
    UserModel? user,
    EventModel event, {
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    if (!(event.status == EventStatus.approved ||
        event.status == EventStatus.postponed)) {
      return (false, 'Bookings are not open for this event.');
    }
    if (!event.startAt.isAfter(at)) {
      return (false, 'This event has already started.');
    }
    if (!event.bookingMode.allowsOnline || !event.onlineBookingEnabled) {
      return (false, 'Tickets for this event are available at the venue only.');
    }
    if (user != null && !user.isActive) {
      return (false, 'Your account is suspended. Please contact support.');
    }
    if (user == null || !user.isIubStudent) {
      return (false, 'Only IUB students can book tickets.');
    }
    if (!event.allowOutsiders &&
        resolvePricingType(user, event) == PricingType.outsider) {
      final who = event.level == EventLevel.faculty ? 'faculty' : 'department';
      return (false, 'This event is only open to students of this $who.');
    }
    return (true, null);
  }

  /// Price of one seat for this pricing type (0 for free events).
  static int unitPrice(
    TicketTier tier,
    PricingType type, {
    bool eventIsFree = false,
  }) {
    if (eventIsFree) return 0;
    return type == PricingType.student ? tier.studentPrice : tier.outsiderPrice;
  }

  /// Booking total = unit price × quantity (never negative).
  static int total({required int unitPrice, required int quantity}) {
    final t = unitPrice * quantity;
    return t < 0 ? 0 : t;
  }
}
