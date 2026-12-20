import 'package:latlong2/latlong.dart' show LatLng;

import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/models/venue_model.dart';
import '../../../data/models/venue_slot.dart';
import '../../events/logic/event_form_logic.dart';
import '../../maps/logic/map_logic.dart';

/// Severity of one Validation Check. [blocker] = Approve is disabled.
enum CheckLevel { ok, info, warning, blocker }

class ReviewCheck {
  const ReviewCheck(this.label, this.level, [this.detail]);

  final String label;
  final CheckLevel level;
  final String? detail;
}

/// Live data behind the Validation Checks (read fresh for every review).
class ReviewContext {
  const ReviewContext({
    this.venue,
    this.organizer,
    this.clash,
    this.categoryAverage,
    this.categorySamples = 0,
  });

  /// Campus venue doc (null for "Other place" or a deleted venue).
  final VenueModel? venue;
  final UserModel? organizer;

  /// Another event holding the venue at the same time.
  final VenueSlot? clash;

  /// Average lowest ticket price of approved paid events in the category.
  final int? categoryAverage;
  final int categorySamples;
}

/// Approvals tabs.
enum ApprovalTab {
  submissions('New Submissions', 'New'),
  reapproval('Re-approval', 'Re-approval'),
  history('History', 'History');

  const ApprovalTab(this.label, this.short);

  final String label;
  final String short;
}

/// Pure rules of the Admin Approval Queue (M25). Unit tested.
abstract final class ApprovalLogic {
  static const int reasonMin = 10;
  static const int reasonMax = 300;
  static const int feedbackMax = 500;

  /// Queue loaded for "1 of N" ‹ › navigation.
  static const int queueLimit = 50;

  /// Price warning above 1.5 × the category average.
  static const double priceHighFactor = 1.5;

  /// "Starts soon" warning window.
  static const Duration soonWindow = Duration(hours: 24);

  /// Quick reason chip → the text it fills in.
  static const List<(String, String)> quickReasons = [
    (
      'Venue Conflict',
      'Venue conflict: the venue is not available at this time. '
          'Please choose another venue or time.',
    ),
    (
      'Insufficient Info',
      'Insufficient information: please add a clearer description, '
          'agenda and speaker details.',
    ),
    (
      'Price Issue',
      'Price issue: ticket prices are too high for students. '
          'Please revise the pricing.',
    ),
    (
      'Policy Violation',
      'Policy violation: this event does not follow the university '
          'event policy.',
    ),
  ];

  static String? reasonError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Please give a reason';
    if (t.length < reasonMin) {
      return 'Add a little more detail (min $reasonMin characters)';
    }
    if (t.length > reasonMax) return 'Too long (max $reasonMax)';
    return null;
  }

  /// When the organizer last sent it for review.
  static DateTime submittedAt(EventModel e) {
    for (final h in e.statusHistory.reversed) {
      if (h.status == EventStatus.pending) return h.at;
    }
    return e.updatedAt ?? e.createdAt ?? e.startAt;
  }

  /// Required fields still missing (normally none — the wizard checks).
  static List<String> missingFields(EventModel e) => [
    if (e.title.trim().length < EventFormLogic.titleMin) 'title',
    if (e.description.trim().isEmpty) 'description',
    if (e.coverUrl.isEmpty) 'cover image',
    if (e.venueId.isEmpty && e.venueName.trim().isEmpty) 'venue',
    if (e.tiers.isEmpty || e.totalCapacity < 1) 'tickets',
  ];

  static bool isActiveOrganizer(UserModel? u) =>
      u != null &&
      u.isActive &&
      (u.role == UserRole.organizer ||
          u.role == UserRole.admin ||
          u.role == UserRole.superAdmin);

  /// The Validation Checks panel, top to bottom.
  static List<ReviewCheck> checks(EventModel e, ReviewContext c, DateTime now) {
    final custom = e.venueId.isEmpty;
    final venue = c.venue;
    final clash = c.clash;
    final missing = missingFields(e);
    final org = c.organizer;
    final price = e.isFree ? 0 : e.minPrice;
    final avg = c.categoryAverage;
    final left = e.startAt.difference(now);

    return [
      if (!e.startAt.isAfter(now))
        const ReviewCheck(
          'Start time has passed',
          CheckLevel.blocker,
          'Reject it so the organizer can pick a new date.',
        )
      else if (left < soonWindow)
        ReviewCheck(
          'Starts in ${Formatters.duration(left)}',
          CheckLevel.warning,
          'Little time to sell tickets.',
        ),
      if (custom)
        ReviewCheck(
          'Other place — not checked for time clashes',
          CheckLevel.info,
          '${e.venueName} · ${campusDistance(e)}',
        )
      else if (venue == null)
        const ReviewCheck(
          'Venue not found',
          CheckLevel.blocker,
          'The venue was removed from the database.',
        )
      else if (clash != null)
        ReviewCheck(
          'Venue clash',
          CheckLevel.blocker,
          EventFormLogic.clashMessage(clash, e.startAt),
        )
      else if (!venue.isBookable)
        ReviewCheck(
          'Venue is inactive or under maintenance',
          CheckLevel.warning,
          venue.name,
        )
      else
        ReviewCheck(
          'Venue available (anti-clash passed)',
          CheckLevel.ok,
          venue.name,
        ),
      if (missing.isEmpty)
        const ReviewCheck('Required fields complete', CheckLevel.ok)
      else
        ReviewCheck(
          'Required fields missing',
          CheckLevel.blocker,
          'Missing: ${missing.join(', ')}',
        ),
      if (org == null)
        const ReviewCheck('Organizer account not found', CheckLevel.warning)
      else if (!isActiveOrganizer(org))
        ReviewCheck(
          org.isActive
              ? 'Organizer is no longer an organizer'
              : 'Organizer account is deactivated',
          CheckLevel.warning,
          org.name,
        )
      else
        ReviewCheck(
          'Organizer verified',
          CheckLevel.ok,
          '${org.eventsOrganized} past events',
        ),
      if (price == 0)
        const ReviewCheck('Free event', CheckLevel.ok)
      else if (avg == null || c.categorySamples == 0)
        ReviewCheck(
          'No category average yet',
          CheckLevel.info,
          'First paid ${EventCategories.byId(e.category).label} event',
        )
      else if (price > avg * priceHighFactor)
        ReviewCheck(
          'Price higher than category average',
          CheckLevel.warning,
          '${Formatters.currency(price)} vs average '
              '${Formatters.currency(avg)}',
        )
      else
        ReviewCheck(
          'Price within category average',
          CheckLevel.ok,
          'Average ${Formatters.currency(avg)}',
        ),
      if (venue != null && !custom)
        e.totalCapacity > venue.capacity
            ? ReviewCheck(
                'Seats exceed venue capacity',
                CheckLevel.warning,
                '${Formatters.number(e.totalCapacity)} seats · venue holds '
                    '${Formatters.number(venue.capacity)}',
              )
            : ReviewCheck(
                'Capacity fits the venue',
                CheckLevel.ok,
                '${Formatters.number(e.totalCapacity)} of '
                    '${Formatters.number(venue.capacity)} seats',
              ),
    ];
  }

  /// "12.4 km from the IUB Baghdad campus" for an "Other place".
  static String campusDistance(EventModel e) =>
      EventFormLogic.campusDistanceLabel(
        GeoMath.haversineKm(
          MapDefaults.iubCampus,
          LatLng(e.venueLat, e.venueLng),
        ),
      );

  static bool canApprove(List<ReviewCheck> checks) =>
      !checks.any((c) => c.level == CheckLevel.blocker);

  /// Lowest ticket price, average over [events] that are paid (others
  /// skipped). Null when none.
  static (int?, int) averagePrice(Iterable<EventModel> events, String skipId) {
    var sum = 0;
    var n = 0;
    for (final e in events) {
      if (e.id == skipId || e.isFree || e.minPrice <= 0) continue;
      sum += e.minPrice;
      n++;
    }
    return (n == 0 ? null : (sum / n).round(), n);
  }

  /// "1 of 5" (or null when the event is not in the queue).
  static String? position(int index, int total) =>
      index < 0 || total == 0 ? null : '${index + 1} of $total';

  /// Postpone request: "Sat, 24 May → Mon, 2 Jun".
  static String? changeSummary(EventModel e) {
    final c = e.pendingChange;
    if (c == null) return null;
    if (c.type == PendingChangeType.cancel) return 'Cancel this event';
    final start = c.newStartAt;
    final to = start == null
        ? 'same date'
        : '${Formatters.date(start)}, ${Formatters.time(start)}';
    final venue = c.newVenueName;
    final at = venue == null || venue == e.venueName ? '' : ' · $venue';
    return '${Formatters.date(e.startAt)}, ${Formatters.time(e.startAt)} '
        '→ $to$at';
  }

  /// Recent Activity sentence for the dashboard.
  static String activityText(AuditLogModel log, String? myUid) {
    final by = log.actorId == myUid ? 'you' : log.actorName;
    final name = log.targetName;
    return switch (log.action) {
      AuditAction.eventApproved => "Event '$name' approved by $by",
      AuditAction.eventRejected => "Event '$name' rejected by $by",
      AuditAction.postponeApproved => "Postpone of '$name' approved by $by",
      AuditAction.cancelApproved => "Cancellation of '$name' approved by $by",
      AuditAction.changeDeclined => "Change request of '$name' declined",
      AuditAction.roleChanged =>
        '$name is now ${UserRole.fromValue('${log.newValue}').label}',
      AuditAction.accountCreated => 'New account created: $name',
      AuditAction.venueCreated => "Venue '$name' added by $by",
      AuditAction.venueUpdated => "Venue '$name' updated by $by",
      AuditAction.venueDeactivated => "Venue '$name' deactivated",
      AuditAction.userDeactivated => '$name was deactivated',
      AuditAction.userReactivated => '$name was reactivated',
      _ => '${log.action.label}: $name',
    };
  }
}
