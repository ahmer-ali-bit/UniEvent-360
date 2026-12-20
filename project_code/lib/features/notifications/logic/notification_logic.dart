import '../../../core/constants/enums.dart';
import '../../../core/router/route_names.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/notification_model.dart';
import '../../../data/models/user_model.dart';

/// Fine-grained notification types (the `type` field).
abstract final class NotificationTypes {
  static const bookingConfirmed = 'bookingConfirmed';
  static const eventReminder = 'eventReminder';
  static const leaveNow = 'leaveNow';
  static const eventApproved = 'eventApproved';
  static const eventRejected = 'eventRejected';
  static const waitlistSlot = 'waitlistSlot';
  static const eventPostponed = 'eventPostponed';
  static const eventCancelled = 'eventCancelled';
  static const refundProcessed = 'refundProcessed';
  static const bookingCancelled = 'bookingCancelled';
  static const certificateReady = 'certificateReady';
  static const roleChanged = 'roleChanged';
  static const volunteerAssigned = 'volunteerAssigned';
  static const volunteerRemoved = 'volunteerRemoved';
  static const organizerMessage = 'organizerMessage';
  static const accountReactivated = 'accountReactivated';
  static const welcomeStaff = 'welcomeStaff';
  static const newQuestion = 'newQuestion';
  static const questionAnswered = 'questionAnswered';
  static const supportReply = 'supportReply';
  static const supportResolved = 'supportResolved';
  static const changeRequested = 'changeRequested';
  static const eventCompleted = 'eventCompleted';
  static const waitlistClosed = 'waitlistClosed';
  static const refundsFailed = 'refundsFailed';
  static const test = 'test';
}

/// Everything a module needs to send one notification.
class NotificationDraft {
  const NotificationDraft({
    required this.type,
    required this.category,
    required this.title,
    required this.body,
    this.route,
    this.data = const {},
  });

  final String type;
  final NotificationCategory category;
  final String title;
  final String body;

  /// Page opened on tap, e.g. `/ticket/abc`.
  final String? route;

  /// Extra values for the app (M22: the moved / cancelled event).
  final Map<String, dynamic> data;
}

/// Ready-made notifications for later modules (same wording everywhere).
/// Titles/bodies are cut to the rule limits (80 / 300).
abstract final class NotificationFactory {
  static NotificationDraft _d(
    String type,
    NotificationCategory category,
    String title,
    String body,
    String? route, {
    Map<String, dynamic> data = const {},
  }) => NotificationDraft(
    type: type,
    category: category,
    title: NotificationLogic.clip(title, NotificationLogic.titleMax),
    body: NotificationLogic.clip(body, NotificationLogic.bodyMax),
    route: route,
    data: data,
  );

  static String _startsIn(Duration d) {
    if (d.inHours >= 24) return 'tomorrow';
    if (d.inHours >= 1) {
      return 'in ${d.inHours} hour${d.inHours == 1 ? '' : 's'}';
    }
    return 'in ${d.inMinutes} min';
  }

  static NotificationDraft bookingConfirmed({
    required String eventTitle,
    required String ticketId,
  }) => _d(
    NotificationTypes.bookingConfirmed,
    NotificationCategory.bookings,
    'Booking Confirmed',
    "Your ticket for '$eventTitle' is ready",
    RouteNames.ticket(ticketId),
  );

  static NotificationDraft eventReminder({
    required String eventTitle,
    required String eventId,
    required Duration before,
  }) => _d(
    NotificationTypes.eventReminder,
    NotificationCategory.reminders,
    'Event Reminder',
    '$eventTitle starts ${_startsIn(before)}',
    RouteNames.event(eventId),
  );

  static NotificationDraft leaveNow({
    required String eventTitle,
    required String eventId,
    required int travelMinutes,
  }) => _d(
    NotificationTypes.leaveNow,
    NotificationCategory.reminders,
    'Leave Now!',
    'Travel time ~$travelMinutes min — depart now for $eventTitle',
    RouteNames.event(eventId),
  );

  static NotificationDraft eventApproved({
    required String eventTitle,
    required String eventId,
  }) => _d(
    NotificationTypes.eventApproved,
    NotificationCategory.events,
    'Event Approved',
    "Your event '$eventTitle' is live",
    RouteNames.organizerStatus(eventId),
  );

  static NotificationDraft eventRejected({
    required String eventTitle,
    required String eventId,
    required String reason,
  }) => _d(
    NotificationTypes.eventRejected,
    NotificationCategory.events,
    'Event Not Approved',
    "'$eventTitle' needs changes: $reason",
    RouteNames.organizerStatus(eventId),
  );

  static NotificationDraft waitlistSlot({
    required String eventTitle,
    required int minutes,
  }) => _d(
    NotificationTypes.waitlistSlot,
    NotificationCategory.bookings,
    'A Ticket Is Available!',
    "Book '$eventTitle' within $minutes min before it goes to the next person",
    RouteNames.waitlist,
  );

  /// M22 — sent to ticket holders. [data] lets their device move its
  /// reminders and Leave Now alert to the new time / place.
  static NotificationDraft eventPostponed({
    required String eventTitle,
    required String eventId,
    required DateTime startAt,
    required String venueName,
    required double venueLat,
    required double venueLng,
    required int refundHours,
  }) => _d(
    NotificationTypes.eventPostponed,
    NotificationCategory.events,
    'Event Postponed',
    "'$eventTitle' moved to ${Formatters.shortDate(startAt)}, "
        '${Formatters.time(startAt)} at $venueName. '
        "Can't make it? Cancel within $refundHours h for a full refund.",
    RouteNames.event(eventId),
    data: {
      'eventId': eventId,
      'title': eventTitle,
      'startAt': startAt.millisecondsSinceEpoch,
      'venueName': venueName,
      'venueLat': venueLat,
      'venueLng': venueLng,
    },
  );

  /// M22 — one per booking while the cancelled event is refunded.
  static NotificationDraft eventCancelled({
    required String eventTitle,
    required String eventId,
    required String bookingId,
    required int amount,
  }) => _d(
    NotificationTypes.eventCancelled,
    NotificationCategory.events,
    'Event Cancelled',
    amount > 0
        ? "'$eventTitle' was cancelled. Rs. $amount is being refunded to you."
        : "'$eventTitle' was cancelled. Your tickets are no longer valid.",
    RouteNames.booking(bookingId),
    data: {'eventId': eventId},
  );

  /// M22 — the organizer asks to postpone / cancel (to the approver).
  static NotificationDraft changeRequested({
    required String eventTitle,
    required String eventId,
    required String organizerName,
    required bool cancel,
  }) => _d(
    NotificationTypes.changeRequested,
    NotificationCategory.events,
    cancel ? 'Cancellation Request' : 'Postpone Request',
    "$organizerName wants to ${cancel ? 'cancel' : 'postpone'} "
    "'$eventTitle'. Review it now.",
    RouteNames.adminReview(eventId),
    data: {'eventId': eventId},
  );

  /// M32 — critical alert: some refunds of a cancelled event failed.
  static NotificationDraft refundsFailed({
    required String eventTitle,
    required String eventId,
    required int failed,
    required int total,
  }) => _d(
    NotificationTypes.refundsFailed,
    NotificationCategory.system,
    'Refunds Failed',
    "$failed of $total refunds for '$eventTitle' failed. Open the event "
        'and run the refund again.',
    RouteNames.adminReview(eventId),
    data: {'eventId': eventId},
  );

  /// M22 — attendees (used tickets) after the event is completed.
  /// M11 — opens Rate Event.
  static NotificationDraft eventCompleted({
    required String eventTitle,
    required String eventId,
  }) => _d(
    NotificationTypes.eventCompleted,
    NotificationCategory.events,
    'Rate this Event',
    "Thanks for attending '$eventTitle'! Tap to rate it and help improve "
        'future events.',
    RouteNames.feedback(eventId),
  );

  /// M22 — waiting students of a cancelled event.
  static NotificationDraft waitlistClosed({required String eventTitle}) => _d(
    NotificationTypes.waitlistClosed,
    NotificationCategory.bookings,
    'Waitlist Closed',
    "'$eventTitle' was cancelled, so its waitlist is closed.",
    RouteNames.waitlist,
  );

  static NotificationDraft refundProcessed({
    required String eventTitle,
    required String bookingId,
    required int amount,
  }) => _d(
    NotificationTypes.refundProcessed,
    NotificationCategory.bookings,
    'Refund Processed',
    "Rs. $amount for '$eventTitle' has been refunded",
    RouteNames.booking(bookingId),
  );

  static NotificationDraft bookingCancelled({
    required String eventTitle,
    required String bookingId,
  }) => _d(
    NotificationTypes.bookingCancelled,
    NotificationCategory.bookings,
    'Booking Cancelled',
    "The organizer cancelled your tickets for '$eventTitle'",
    RouteNames.booking(bookingId),
  );

  static NotificationDraft certificateReady({
    required String eventTitle,
    required String ticketId,
  }) => _d(
    NotificationTypes.certificateReady,
    NotificationCategory.events,
    'Certificate Ready',
    "Download your '$eventTitle' certificate",
    RouteNames.certificate(ticketId),
  );

  static NotificationDraft roleChanged(UserRole role) => _d(
    NotificationTypes.roleChanged,
    NotificationCategory.system,
    'Your Role Changed',
    'You are now ${role == UserRole.admin ? 'an' : 'a'} ${role.label}. '
        'Your new tools are ready.',
    RouteNames.homeFor(role),
  );

  static NotificationDraft volunteerAssigned({
    required String eventTitle,
    required String gate,
    bool moved = false,
  }) => _d(
    NotificationTypes.volunteerAssigned,
    NotificationCategory.events,
    moved ? 'Your Gate Changed' : 'Volunteer Duty Assigned',
    moved
        ? "You're now at $gate for '$eventTitle'"
        : "You've been assigned as a volunteer for '$eventTitle' at $gate",
    RouteNames.volunteerDuty,
  );

  static NotificationDraft volunteerRemoved({
    required String eventTitle,
    required bool backToStudent,
  }) => _d(
    NotificationTypes.volunteerRemoved,
    NotificationCategory.events,
    'Removed from Volunteer Team',
    backToStudent
        ? "You're no longer a volunteer for '$eventTitle'. "
              'Your account is a Student account again.'
        : "You're no longer a volunteer for '$eventTitle'.",
    backToStudent
        ? RouteNames.homeFor(UserRole.student)
        : RouteNames.volunteerDuty,
  );

  static NotificationDraft organizerMessage({
    required String eventTitle,
    required String organizerName,
    required String message,
  }) => _d(
    NotificationTypes.organizerMessage,
    NotificationCategory.events,
    '$organizerName · $eventTitle',
    message,
    RouteNames.volunteerDuty,
  );

  static NotificationDraft accountReactivated() => _d(
    NotificationTypes.accountReactivated,
    NotificationCategory.system,
    'Account Reactivated',
    'Welcome back! Your UniEvent 360 account is active again.',
    null,
  );

  static NotificationDraft welcomeStaff(UserRole role) => _d(
    NotificationTypes.welcomeStaff,
    NotificationCategory.system,
    'Welcome to UniEvent 360',
    'Your ${role.label} account is ready. Explore your new tools.',
    RouteNames.homeFor(role),
  );

  static NotificationDraft newQuestion({
    required String eventTitle,
    required String eventId,
  }) => _d(
    NotificationTypes.newQuestion,
    NotificationCategory.events,
    'New Question',
    "Someone asked a question on '$eventTitle'",
    RouteNames.organizerQa(eventId),
  );

  static NotificationDraft questionAnswered({
    required String eventTitle,
    required String eventId,
  }) => _d(
    NotificationTypes.questionAnswered,
    NotificationCategory.events,
    'Organizer answered your question',
    "Your question on '$eventTitle' has a new reply",
    RouteNames.eventQa(eventId),
  );
}

/// Pure rules of the Notification Center (unit-tested).
abstract final class NotificationLogic {
  static const int titleMax = 80;
  static const int bodyMax = 300;

  /// Live listener size (newest N) and "load more" page size.
  static const int liveLimit = 30;
  static const int pageSize = 20;

  /// iOS keeps max 64 pending notifications → stay safely below.
  static const int maxPending = 60;

  /// Reminders before an event starts.
  static const List<Duration> reminderOffsets = [
    Duration(hours: 24),
    Duration(hours: 1),
  ];

  static String clip(String s, int max) {
    final t = s.trim();
    return t.length <= max ? t : '${t.substring(0, max - 1)}…';
  }

  /// Same key → same id on every run/device (String.hashCode is not
  /// stable between runs). FNV-1a, kept positive 31-bit for Android.
  static int stableId(String key) {
    var h = 0x811c9dc5;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }

  /// `null` = All.
  static List<NotificationModel> filter(
    List<NotificationModel> items,
    NotificationCategory? category,
  ) => category == null
      ? items
      : items.where((n) => n.category == category).toList(growable: false);

  static int unread(Iterable<NotificationModel> items) =>
      items.where((n) => !n.isRead).length;

  /// List section of an item ("Today", "Yesterday", "This week",
  /// "Earlier"), counted in Pakistan calendar days.
  static String dayGroup(DateTime at, DateTime now) {
    final a = DateUtilsX.toPkt(at);
    final n = DateUtilsX.toPkt(now);
    final days = DateTime.utc(
      n.year,
      n.month,
      n.day,
    ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return 'This week';
    return 'Earlier';
  }

  /// [items] with a section title before each new [dayGroup]
  /// (String = header, NotificationModel = row).
  static List<Object> withDayHeaders(
    List<NotificationModel> items,
    DateTime now,
  ) {
    final out = <Object>[];
    String? last;
    for (final n in items) {
      final g = dayGroup(n.createdAt, now);
      if (g != last) out.add(g);
      out.add(n);
      last = g;
    }
    return out;
  }

  /// Unread items newer than [lastSeen] that were not popped up yet.
  static List<NotificationModel> fresh(
    List<NotificationModel> items,
    DateTime lastSeen,
    Set<String> shown,
  ) => items
      .where(
        (n) =>
            !n.isRead && n.createdAt.isAfter(lastSeen) && !shown.contains(n.id),
      )
      .toList(growable: false);

  /// Settings → Notifications switches decide which popups appear.
  /// (The item is still listed in the Notification Center.)
  static bool allowsPopup(NotificationModel n, NotificationPrefs prefs) {
    if (n.type == NotificationTypes.leaveNow) return prefs.leaveNow;
    if (n.category == NotificationCategory.reminders) {
      return prefs.eventReminders;
    }
    if (n.category == NotificationCategory.bookings) {
      return prefs.bookingUpdates;
    }
    return true;
  }

  /// Reminder times still in the future, newest offset first.
  static List<(Duration, DateTime)> reminderSlots(
    DateTime start,
    DateTime now,
  ) => [
    for (final before in reminderOffsets)
      if (start.subtract(before).isAfter(now)) (before, start.subtract(before)),
  ];

  /// M10 — a saved (bookmarked) event is reminded once, this long before.
  static const Duration savedReminderBefore = Duration(hours: 24);

  /// When a saved event's reminder fires, or null when that is already past.
  static DateTime? savedReminderAt(DateTime start, DateTime now) {
    final at = start.subtract(savedReminderBefore);
    return at.isAfter(now) ? at : null;
  }

  /// Only in-app paths are opened from a notification.
  static String? safeRoute(String? route) =>
      route != null && route.startsWith('/') && !route.startsWith('//')
      ? route
      : null;
}
