import 'package:intl/intl.dart';

import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/roll_number_parser.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';

/// Sort chips of All Organizers.
enum OrganizerSort {
  events('By Events'),
  rating('By Rating'),
  added('By Date Added');

  const OrganizerSort(this.label);
  final String label;
}

/// "28 active organizers — 112 events — avg rating 4.6".
class OrganizerSummary {
  const OrganizerSummary({
    required this.active,
    required this.events,
    this.avgRating,
  });

  final int active;
  final int events;

  /// Null = no ratings yet.
  final double? avgRating;
}

/// Pure rules for M26 (unit-tested).
abstract final class OrganizerLogic {
  /// Organizers are few, so they load in one read and sort on the device.
  static const int maxOrganizers = 200;
  static const int suggestionsLimit = 5;
  static const int promotionsLimit = 20;
  static const int eventsLimit = 30;

  /// Students / volunteers that may be suggested for promotion.
  static const suggestRoles = [UserRole.student, UserRole.volunteer];

  static DateTime? since(UserModel u) => u.organizerSince ?? u.createdAt;

  /// "Since Oct 2026".
  static String sinceLabel(UserModel u) {
    final d = since(u);
    if (d == null) return 'New organizer';
    return 'Since ${DateFormat('MMM yyyy').format(DateUtilsX.toPkt(d))}';
  }

  /// "4.6" / "—".
  static String ratingLabel(double? r) =>
      r == null ? '—' : r.toStringAsFixed(1);

  static String eventsLabel(int n) => n == 1 ? '1 event' : '$n events';

  static int _byName(UserModel a, UserModel b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  /// Active organizers first, then the chosen order (ties → name).
  static List<UserModel> sorted(List<UserModel> list, OrganizerSort sort) {
    int bySort(UserModel a, UserModel b) {
      switch (sort) {
        case OrganizerSort.events:
          final c = b.eventsOrganized.compareTo(a.eventsOrganized);
          return c != 0 ? c : (b.avgRating ?? -1).compareTo(a.avgRating ?? -1);
        case OrganizerSort.rating:
          final c = (b.avgRating ?? -1).compareTo(a.avgRating ?? -1);
          return c != 0 ? c : b.ratingCount.compareTo(a.ratingCount);
        case OrganizerSort.added:
          final epoch = DateTime.fromMillisecondsSinceEpoch(0);
          return (since(b) ?? epoch).compareTo(since(a) ?? epoch);
      }
    }

    return [...list]..sort((a, b) {
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      final c = bySort(a, b);
      return c != 0 ? c : _byName(a, b);
    });
  }

  /// Totals of the ACTIVE organizers (ratings are weighted by count).
  static OrganizerSummary summary(List<UserModel> list) {
    var active = 0, events = 0, sum = 0, count = 0;
    for (final u in list.where((u) => u.isActive)) {
      active++;
      events += u.eventsOrganized;
      sum += u.ratingSum;
      count += u.ratingCount;
    }
    return OrganizerSummary(
      active: active,
      events: events,
      avgRating: count == 0 ? null : sum / count,
    );
  }

  /// "They've organized 112 events" + rating part.
  static String summaryLine(OrganizerSummary s) {
    final events = "They've organized ${eventsLabel(s.events)}";
    final r = s.avgRating;
    return r == null
        ? '$events · no ratings yet'
        : '$events with an avg. rating of ${ratingLabel(r)}';
  }

  /// Pending / approved / postponed events that haven't ended — shown
  /// before an organizer is demoted (the events stay).
  static List<EventModel> activeUpcoming(
    List<EventModel> events,
    DateTime now,
  ) => [
    for (final e in events)
      if (e.status.holdsVenue && e.endAt.isAfter(now)) e,
  ]..sort((a, b) => a.startAt.compareTo(b.startAt));

  /// Why a user is suggested ("High event attendance" …).
  static String suggestionReason(UserModel u) {
    final n = u.eventsAttended;
    if (u.role == UserRole.volunteer) {
      return n > 0 ? 'Helped in ${eventsLabel(n)}' : 'Active volunteer';
    }
    if (n >= 3) return 'High event attendance';
    return n > 0 ? 'Attended ${eventsLabel(n)}' : 'Active student';
  }

  /// "Roll" of a promoted user from the audit email (staff → none).
  static String? rollOf(AuditLogModel l) {
    final email = l.meta['email'];
    return email is String
        ? RollNumberParser.fromEmail(email)?.normalized
        : null;
  }

  /// "You promoted Riya Khan (S23BSCS1M01009) to Organizer".
  static String promotionLine(AuditLogModel l) {
    final roll = rollOf(l);
    final who = roll == null ? l.targetName : '${l.targetName} ($roll)';
    return 'You promoted $who to Organizer';
  }
}
