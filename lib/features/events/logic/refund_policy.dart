import '../../../core/utils/formatters.dart';
import '../../../data/models/event_model.dart';

/// Refund cutoff + note an organizer sets (Create Event → Settings) and
/// the text students see on Event Details, Booking and My Tickets.
abstract final class RefundPolicy {
  /// Hours before the start when refunds close.
  static const List<int> cutoffOptions = [1, 2, 3, 6, 12, 24, 48, 72, 168];
  static const int noteMax = 200;

  /// 3 → "3 hours", 24 → "1 day", 72 → "3 days".
  static String window(int hours) {
    if (hours >= 24 && hours % 24 == 0) {
      final d = hours ~/ 24;
      return d == 1 ? '1 day' : '$d days';
    }
    return hours == 1 ? '1 hour' : '$hours hours';
  }

  /// When self-cancel (and the refund) closes.
  static DateTime closesAt(EventModel e) => e.startAt.subtract(e.cancelWindow);

  /// Student-facing line; null for free events.
  static String? summary(EventModel e) {
    if (e.isFree) return null;
    if (!e.refundAllowed) return 'Tickets for this event are non-refundable.';
    return 'Full refund if you cancel from My Tickets until '
        '${window(e.refundCutoffHours)} before the event '
        '(${Formatters.dateTime(closesAt(e))}).';
  }

  /// Organizer's own note (null = none or refunds off).
  static String? note(EventModel e) {
    final n = e.refundNote.trim();
    return e.isFree || !e.refundAllowed || n.isEmpty ? null : n;
  }
}
