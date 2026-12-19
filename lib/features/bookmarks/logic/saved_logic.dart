import 'package:intl/intl.dart';

import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/pricing_calculator.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_extras.dart';
import '../../../data/models/user_model.dart';
import '../../discovery/logic/discovery_logic.dart';
import '../../notifications/logic/notification_logic.dart';

enum SavedFilter {
  all('All'),
  today('Today'),
  week('This Week'),
  upcoming('Upcoming');

  const SavedFilter(this.label);
  final String label;
}

enum SavedSort {
  soonest('Soonest first'),
  recent('Recently saved');

  const SavedSort(this.label);
  final String label;
}

/// The main button of a saved card.
enum SavedAction {
  book('Book Now'),
  booked('Booked'),
  review('In Review'),
  pay('Pay Now'),
  soldOut('Sold Out'),
  atVenue('At Venue'),
  live('View'),
  ended('Ended'),
  cancelled('Cancelled'),
  restricted('Not for you'),
  unavailable('Remove');

  const SavedAction(this.label);
  final String label;

  /// Grey, not tappable.
  bool get disabled =>
      this == ended || this == cancelled || this == restricted;
}

/// Small pill on a card: reminder, live, starting soon, or countdown.
enum PillTone { reminder, live, soon, neutral }

/// One saved event: the bookmark + the live event (null = no longer
/// available) + my order for it.
class SavedItem {
  const SavedItem({required this.bookmark, this.event, this.booking});

  final BookmarkModel bookmark;
  final EventModel? event;
  final BookingModel? booking;

  String get id => bookmark.eventId;
  DateTime get startAt => event?.startAt ?? bookmark.startAt;
}

/// M10 — pure rules of the Saved Events screen (unit tested).
abstract final class SavedLogic {
  /// Only published events that have not ended can be saved.
  static bool canSave(EventModel e, DateTime now) =>
      (e.status == EventStatus.approved || e.status == EventStatus.postponed) &&
      e.endAt.isAfter(now);

  /// Ended, cancelled or no longer available → the "Past" section.
  static bool isPast(SavedItem i, DateTime now) {
    final e = i.event;
    return e == null ||
        e.status == EventStatus.cancelled ||
        e.status == EventStatus.completed ||
        !e.endAt.isAfter(now);
  }

  /// Ended events no longer need a saved bookmark. Keep cancelled future
  /// events visible until their scheduled end; remove them once they end.
  static bool shouldRemoveEndedBookmark(SavedItem i, DateTime now) {
    final e = i.event;
    return e != null &&
        (e.status == EventStatus.completed || !e.endAt.isAfter(now));
  }

  static bool matches(SavedFilter f, EventModel e, DateTime now) => switch (f) {
    SavedFilter.all => true,
    SavedFilter.today => DiscoveryLogic.isToday(e, now),
    SavedFilter.week => DiscoveryLogic.isThisWeek(e, now),
    SavedFilter.upcoming => DiscoveryLogic.isComingSoon(e, now),
  };

  static List<SavedItem> sorted(Iterable<SavedItem> items, SavedSort s) =>
      [...items]..sort((a, b) {
        final c = switch (s) {
          SavedSort.soonest => a.startAt.compareTo(b.startAt),
          SavedSort.recent => b.bookmark.createdAt.compareTo(
            a.bookmark.createdAt,
          ),
        };
        return c != 0 ? c : a.id.compareTo(b.id);
      });

  /// Confirmed seats reached the capacity (holds not counted).
  static bool soldOut(EventModel e) =>
      e.totalCapacity > 0 && e.counters.bookings >= e.totalCapacity;

  /// More than one price for this student → "Rs. 300 onwards".
  static bool manyPrices(UserModel? user, EventModel e) {
    if (e.isFree) return false;
    final type = PricingCalculator.resolvePricingType(user, e);
    return {
          for (final t in e.tiers.values) PricingCalculator.unitPrice(t, type),
        }.length >
        1;
  }

  static SavedAction action(SavedItem i, UserModel? user, DateTime now) {
    final e = i.event;
    if (e == null) return SavedAction.unavailable;
    if (e.status == EventStatus.cancelled) return SavedAction.cancelled;
    if (isPast(i, now)) return SavedAction.ended;
    final b = i.booking;
    if (b != null) {
      if (b.isConfirmed) return SavedAction.booked;
      if (b.isPending) return SavedAction.review;
      if (b.status == BookingStatus.reserved &&
          !b.isReservationExpiredAt(now)) {
        return SavedAction.pay;
      }
    }
    if (!e.startAt.isAfter(now)) return SavedAction.live;
    if (!e.bookingMode.allowsOnline || !e.onlineBookingEnabled) {
      return SavedAction.atVenue;
    }
    // A department/faculty event closed to outsider students stays saved,
    // but there is nothing to book (the detail page says the same).
    if (!e.allowOutsiders &&
        PricingCalculator.resolvePricingType(user, e) ==
            PricingType.outsider) {
      return SavedAction.restricted;
    }
    if (soldOut(e)) return SavedAction.soldOut;
    return SavedAction.book;
  }

  static String reminderText(DateTime at) {
    final day = DateFormat('MMM d').format(DateUtilsX.toPkt(at));
    return 'Reminder set for $day, ${Formatters.time(at)}';
  }

  static (String, PillTone) pill(
    EventModel e,
    DateTime now, {
    required bool canRemind,
  }) {
    if (e.isLiveAt(now)) return ('Happening now', PillTone.live);
    final left = e.startAt.difference(now);
    if (left < NotificationLogic.savedReminderBefore) {
      return (
        'Starts ${Formatters.relative(e.startAt, now: now)}',
        PillTone.soon,
      );
    }
    final at = NotificationLogic.savedReminderAt(e.startAt, now);
    if (canRemind && at != null) return (reminderText(at), PillTone.reminder);
    return (
      'Starts ${Formatters.relative(e.startAt, now: now)}',
      PillTone.neutral,
    );
  }

  /// Subline of a "Past" row.
  static String pastLabel(SavedItem i) {
    final e = i.event;
    if (e == null) return 'No longer available';
    if (e.status == EventStatus.cancelled) return 'Cancelled';
    return 'Ended · ${Formatters.date(e.endAt)}';
  }
}
