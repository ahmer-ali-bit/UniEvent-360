import '../../../core/constants/enums.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';

/// Why a student can't rate an event right now.
enum FeedbackBlock { cancelled, notEnded, notAttended, closed }

/// M11 — pure Feedback & Ratings rules (same checks as firestore.rules).
abstract final class FeedbackLogic {
  static const reviewMax = 500;

  /// Index 0 = 1 star … index 4 = 5 stars.
  static const labels = ['Terrible', 'Bad', 'Okay', 'Good', 'Excellent'];
  static const emojis = ['😡', '😞', '😐', '😊', '😍'];

  static const quickTags = [
    'Great Speaker',
    'Well Organized',
    'Good Venue',
    'On Time',
    'Networking',
    'Learning',
  ];

  static String label(int rating) =>
      rating < 1 || rating > 5 ? 'Tap a star to rate' : labels[rating - 1];

  /// Last moment a rating can be given / edited.
  static DateTime windowEnd(EventModel e, int days) =>
      e.endAt.add(Duration(days: days));

  /// Ended, not cancelled and still inside the feedback window.
  static bool inWindow(EventModel e, DateTime now, int days) =>
      e.status != EventStatus.cancelled &&
      !e.endAt.isAfter(now) &&
      now.isBefore(windowEnd(e, days));

  /// Null = the student may rate (or edit) now.
  static FeedbackBlock? block({
    required EventModel event,
    required bool attended,
    required DateTime now,
    required int days,
  }) {
    if (event.status == EventStatus.cancelled) return FeedbackBlock.cancelled;
    if (event.endAt.isAfter(now)) return FeedbackBlock.notEnded;
    if (!attended) return FeedbackBlock.notAttended;
    if (!now.isBefore(windowEnd(event, days))) return FeedbackBlock.closed;
    return null;
  }

  static String title(FeedbackBlock b) => switch (b) {
    FeedbackBlock.cancelled => 'Event cancelled',
    FeedbackBlock.notEnded => 'Not ended yet',
    FeedbackBlock.notAttended => 'Attendees only',
    FeedbackBlock.closed => 'Feedback closed',
  };

  static String message(FeedbackBlock b, EventModel e, int days) => switch (b) {
    FeedbackBlock.cancelled =>
      "This event was cancelled, so it can't be rated.",
    FeedbackBlock.notEnded =>
      'You can rate this event after it ends on '
          '${Formatters.date(e.endAt)} · ${Formatters.time(e.endAt)}.',
    FeedbackBlock.notAttended =>
      'Only students whose ticket was scanned at the gate can rate '
          'this event.',
    FeedbackBlock.closed =>
      'Feedback closed on ${Formatters.date(windowEnd(e, days))}. '
          'Events can be rated for $days '
          '${days == 1 ? 'day' : 'days'} after they end.',
  };

  /// My Tickets "Rate" button: a used seat of an event still open for
  /// ratings.
  static bool canOffer(
    Iterable<TicketModel> tickets,
    EventModel? event,
    DateTime now,
    int days,
  ) =>
      event != null &&
      tickets.any((t) => t.isUsed) &&
      inWindow(event, now, days);

  /// Trimmed review, null when empty.
  static String? cleanReview(String text) {
    final t = text.trim();
    return t.isEmpty ? null : t;
  }

  static String? reviewError(String text) => text.trim().length > reviewMax
      ? 'Keep your review under $reviewMax characters'
      : null;

  /// Only known chips, in the fixed order.
  static List<String> cleanTags(Iterable<String> tags) {
    final set = tags.toSet();
    return [
      for (final t in quickTags)
        if (set.contains(t)) t,
    ];
  }

  static String? ratingError(int rating) =>
      rating < 1 || rating > 5 ? 'Tap a star to rate the event' : null;

  /// `(sum change, count change)` on the event / organizer counters.
  static (int, int) delta(int? old, int rating) =>
      old == null ? (rating, 1) : (rating - old, 0);
}
