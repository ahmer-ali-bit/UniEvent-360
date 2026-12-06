import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/event_model.dart';
import '../../events/logic/event_form_logic.dart';

/// Progress of the bulk refund after a cancellation.
class RefundRun {
  const RefundRun({required this.total, this.done = 0, this.failed = 0});

  /// Open bookings when the run started.
  final int total;
  final int done;
  final int failed;

  int get handled => done + failed;
  double get progress => total == 0 ? 1 : (handled / total).clamp(0, 1);

  RefundRun next({required bool ok}) => RefundRun(
    total: total < handled + 1 ? handled + 1 : total,
    done: done + (ok ? 1 : 0),
    failed: failed + (ok ? 0 : 1),
  );
}

/// Money and seats affected by a cancellation.
class CancelImpact {
  const CancelImpact({
    required this.bookings,
    required this.amount,
    required this.pending,
  });

  /// Confirmed bookings (refunded automatically).
  final int bookings;

  /// Sum paid on those bookings (upper bound of the refunds).
  final int amount;

  /// Live-mode payments still being verified (rejected → paid back).
  final int pending;
}

/// M22 — pure rules of Postpone / Cancel / Complete (unit tested).
abstract final class LifecycleLogic {
  static const int reasonMin = 10;
  static const int reasonMax = 250;
  static const int notesMax = 250;
  static const String confirmWord = 'CANCEL';
  static const String otherReason = 'Other';

  /// Same list as `firestore.rules`.
  static const List<String> cancelReasons = [
    'Low Registrations',
    'Speaker Unavailable',
    'Venue Issue',
    'Weather / Security',
    otherReason,
  ];

  /// Ended events are completed by themselves this long after the end
  /// (when the organizer opens the dashboard).
  static const Duration autoCompleteAfter = Duration(hours: 6);
  static const int autoCompleteBatch = 5;

  /// Bookings read per page while refunding / notifying.
  static const int pageSize = 100;

  static const String refundReason = 'Event cancelled';
  static const String paymentReason =
      'The event was cancelled — the organizer will return your payment.';

  static bool _open(EventModel e) =>
      e.status == EventStatus.approved || e.status == EventStatus.postponed;

  /// Why a Postpone / Cancel request is not possible (null = it is).
  static String? requestBlock(EventModel e, DateTime now) {
    if (!_open(e)) {
      return switch (e.status) {
        EventStatus.cancelled => 'This event is already cancelled.',
        EventStatus.completed => 'This event is already completed.',
        _ => 'Only live events can be postponed or cancelled.',
      };
    }
    if (!e.startAt.isAfter(now)) return 'The event has already started.';
    if (e.pendingChange != null) {
      return 'A request is already waiting for admin approval.';
    }
    return null;
  }

  static bool canRequest(EventModel e, DateTime now) =>
      requestBlock(e, now) == null;

  static bool canComplete(EventModel e, DateTime now) =>
      _open(e) && !e.endAt.isAfter(now);

  /// Postponed and still inside the full-refund window.
  static bool isOptOutOpen(EventModel e, DateTime now) =>
      e.status == EventStatus.postponed &&
      (e.refundOptOutUntil?.isAfter(now) ?? false);

  static DateTime optOutUntil(DateTime now, int hours) =>
      now.add(Duration(hours: hours));

  // ───────────────────────── Postpone ─────────────────────────

  /// Minutes after PKT midnight.
  static int minutesOf(DateTime instant) {
    final p = DateUtilsX.toPkt(instant);
    return p.hour * 60 + p.minute;
  }

  /// PKT calendar days between the start and end day (multi-day events).
  static int daySpan(DateTime start, DateTime end) {
    final s = DateUtilsX.toPkt(start);
    final e = DateUtilsX.toPkt(end);
    return DateTime.utc(
      e.year,
      e.month,
      e.day,
    ).difference(DateTime.utc(s.year, s.month, s.day)).inDays;
  }

  /// Start / end from a PKT [day] + minutes. An end not after the start
  /// moves to the next day (overnight).
  static (DateTime, DateTime) slot(
    DateTime day,
    int startMinutes,
    int endMinutes, {
    int extraDays = 0,
  }) {
    final start = DateUtilsX.fromPkt(
      day.year,
      day.month,
      day.day,
    ).add(Duration(minutes: startMinutes));
    var end = DateUtilsX.fromPkt(
      day.year,
      day.month,
      day.day + extraDays,
    ).add(Duration(minutes: endMinutes));
    if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
    return (start, end);
  }

  /// `10:00 AM – 4:00 PM` (+ `(+1 day)` when it ends on a later day).
  static String slotLabel(DateTime start, DateTime end) {
    final days = daySpan(start, end);
    final range = Formatters.timeRange(start, end);
    return days == 0 ? range : '$range (+$days day${days == 1 ? '' : 's'})';
  }

  /// Date, time and venue all match the current schedule.
  static bool isSame({
    required EventModel event,
    required DateTime start,
    required DateTime end,
    required String venueId,
  }) =>
      start.isAtSameMomentAs(event.startAt) &&
      end.isAtSameMomentAs(event.endAt) &&
      venueId == event.venueId;

  static String? scheduleError({
    required EventModel event,
    required DateTime start,
    required DateTime end,
    required String venueId,
    required DateTime now,
  }) {
    if (isSame(event: event, start: start, end: end, venueId: venueId)) {
      return 'Pick a new date, time or venue';
    }
    return EventFormLogic.startError(start, now) ??
        EventFormLogic.endError(start, end);
  }

  /// The new venue must fit every seat of the event.
  static String? capacityError({
    required int capacity,
    required String venueName,
    required int seats,
  }) => capacity > 0 && capacity < seats
      ? '$venueName holds ${Formatters.number(capacity)} — this event has '
            '${Formatters.number(seats)} seats'
      : null;

  static String? reasonError(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Please give a reason';
    if (t.length < reasonMin) return 'At least $reasonMin characters';
    if (t.length > reasonMax) return 'At most $reasonMax characters';
    return null;
  }

  // ───────────────────────── Cancel ─────────────────────────

  static String? cancelReasonError(String? reason, String notes) {
    if (reason == null || !cancelReasons.contains(reason)) {
      return 'Choose a reason';
    }
    final n = notes.trim();
    if (n.length > notesMax) return 'Notes can be at most $notesMax characters';
    if (reason == otherReason && n.length < reasonMin) {
      return 'Tell the admin more in the notes (at least $reasonMin '
          'characters)';
    }
    return null;
  }

  static bool confirmed(String typed) => typed.trim() == confirmWord;

  static String impactText(CancelImpact i) {
    if (i.bookings == 0 && i.pending == 0) {
      return 'No tickets sold yet — nobody needs a refund.';
    }
    final parts = [
      if (i.bookings > 0)
        '${Formatters.number(i.bookings)} booking${i.bookings == 1 ? '' : 's'}'
            ' refunded${i.amount > 0 ? ' (up to ${Formatters.currency(i.amount)})' : ''}',
      if (i.pending > 0)
        '${Formatters.number(i.pending)} payment${i.pending == 1 ? '' : 's'}'
            ' under verification returned',
    ];
    return '${parts.join(' · ')}.';
  }
}
