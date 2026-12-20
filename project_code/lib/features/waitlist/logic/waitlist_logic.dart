import 'dart:math' as math;

import '../../../core/constants/enums.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/models/user_model.dart';
import '../../booking/logic/booking_logic.dart';
import '../../event_details/logic/event_details_logic.dart';

/// How a waitlist card looks right now.
enum WaitlistView { waiting, offered, expired }

/// M09 — pure waitlist rules (no Firestore, fully unit-tested).
abstract final class WaitlistLogic {
  /// Seats one student may wait for: one ticket per student (rules too).
  static const int maxQuantity = 1;

  /// Waiting entries looked at when one seat frees up.
  static const int headSize = 5;

  /// Offer window from settings, kept inside the rules' limits.
  static int offerMinutes(int setting) => setting.clamp(2, 60);

  static bool isOpen(WaitlistEntry? e) =>
      e != null &&
      (e.status == WaitlistStatus.waiting ||
          e.status == WaitlistStatus.offered);

  /// Booking that already gives (or is about to give) this user seats.
  static bool hasSeats(BookingModel? b, DateTime now) =>
      b != null &&
      (b.isConfirmed ||
          b.isPending ||
          (b.status == BookingStatus.reserved &&
              !b.isReservationExpiredAt(now)));

  /// `(true, null)` when this user may join the queue.
  static (bool, String?) canJoin({
    required UserModel? user,
    required EventModel event,
    required BookingModel? booking,
    required WaitlistEntry? entry,
    required DateTime now,
  }) {
    final (ok, why) = BookingLogic.canReserve(user, event, now: now);
    if (!ok) return (false, why);
    if (hasSeats(booking, now)) {
      return (false, 'You already have tickets for this event.');
    }
    if (isOpen(entry)) return (false, "You're already on the waitlist.");
    return (true, null);
  }

  /// Tiers a student can wait for: the sold-out ones.
  static List<TierStock> joinable(List<TierStock> stocks) =>
      stocks.where((s) => s.soldOut).toList(growable: false);

  /// First waiting entry (oldest first) whose seats fit in [free].
  static WaitlistEntry? pickNext(List<WaitlistEntry> head, int free) {
    for (final e in head) {
      if (e.isWaiting && e.quantity <= free) return e;
    }
    return null;
  }

  static WaitlistView view(WaitlistEntry e, DateTime now) {
    if (e.isOfferActiveAt(now)) return WaitlistView.offered;
    if (e.status == WaitlistStatus.waiting) return WaitlistView.waiting;
    return WaitlistView.expired;
  }

  static Duration offerLeft(WaitlistEntry e, DateTime now) {
    final end = e.offerExpiresAt;
    if (end == null || !end.isAfter(now)) return Duration.zero;
    return end.difference(now);
  }

  /// ("10", "00") for the MIN : SEC boxes.
  static (String, String) minSec(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    final m = math.min(s ~/ 60, 99);
    return (m.toString().padLeft(2, '0'), (s % 60).toString().padLeft(2, '0'));
  }

  /// "10:00 min" — the full offer window (falls back to what is left).
  static String windowText(WaitlistEntry e, DateTime now) {
    final from = e.offeredAt, to = e.offerExpiresAt;
    final d = from != null && to != null && to.isAfter(from)
        ? to.difference(from)
        : offerLeft(e, now);
    final (m, s) = minSec(d);
    return '$m:$s min';
  }

  /// Cards worth showing: the event is still open and not started.
  static bool visible(WaitlistEntry e, EventModel? event, DateTime now) =>
      event != null &&
      (event.status == EventStatus.approved ||
          event.status == EventStatus.postponed) &&
      event.startAt.isAfter(now) &&
      (isOpen(e) || e.status == WaitlistStatus.expired);

  /// Free seats of a tier (capacity − sold − held), never negative.
  static int free(InventoryModel? inv) => inv?.available ?? 0;
}
