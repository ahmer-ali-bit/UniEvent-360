import 'dart:math' show min;

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/search_keywords.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/venue_slot.dart';
import 'refund_policy.dart';

/// What the organizer may still change.
/// full = draft / pending / rejected. minor = approved or postponed and not
/// ended (description, media, speakers, tags only — date / venue changes
/// are a Postpone request, M22). locked = ended / cancelled.
enum EventEditMode { full, minor, locked }

/// Result of the Tickets & Pricing check.
class TierCheck {
  const TierCheck({
    required this.errors,
    required this.warnings,
    required this.total,
    this.formError,
  });

  /// Tier id → first error of that tier.
  final Map<String, String> errors;
  final List<String> warnings;

  /// Sum of the enabled tier capacities.
  final int total;

  /// Error about the tiers as a whole (none enabled, over venue capacity…).
  final String? formError;

  bool get ok => errors.isEmpty && formError == null;
}

/// Pure rules of the Create / Edit Event wizard (M18). No Flutter, no
/// Firestore — every rule here is unit tested.
abstract final class EventFormLogic {
  static const int titleMin = 5;
  static const int titleMax = 80;
  static const int descriptionMax = 500;
  static const int speakerNameMax = 60;
  static const int speakerTextMax = 80;
  static const int bioMax = 300;
  static const int perkMax = 30;
  static const int maxPerks = 6;
  static const int priceMax = 100000;
  static const int capacityMax = 20000;
  static const int placeNameMax = 80;
  static const int placeAddressMax = 200;
  static const Duration maxDuration = Duration(days: 3);
  static const int stepCount = 4;

  static const List<String> stepTitles = [
    'Basic Information',
    'Media & Speakers',
    'Tickets & Pricing',
    'Settings & Submit',
  ];

  static const List<String> stepHints = [
    'Tell us the basic details about your event',
    'Add images and speakers',
    'Configure ticket tiers & pricing',
    'Review settings and submit',
  ];

  /// Short names for the "Next: …" button.
  static const List<String> stepShort = [
    'Basic Info',
    'Media & Speakers',
    'Tickets & Pricing',
    'Settings & Submit',
  ];

  // ───────────────────────── Step 1 ─────────────────────────

  static String? titleError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Event title is required';
    if (t.length < titleMin) return 'Use at least $titleMin characters';
    if (t.length > titleMax) return 'Use at most $titleMax characters';
    return null;
  }

  static String? descriptionError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Description is required';
    if (t.length > descriptionMax) return 'Too long (max $descriptionMax)';
    return null;
  }

  /// Events may be scheduled at any future time; there is no two-hour lead
  /// requirement. Past start times remain invalid.
  static String? startError(DateTime start, DateTime now) =>
      start.isBefore(now) ? 'Start time cannot be in the past' : null;

  static String? endError(DateTime start, DateTime end) {
    if (!end.isAfter(start)) return 'End must be after the start';
    if (end.difference(start) > maxDuration) {
      return 'An event can last at most 3 days';
    }
    return null;
  }

  /// New event: tomorrow 10:00 AM – 1:00 PM (PKT).
  static (DateTime, DateTime) defaultSchedule(DateTime now) {
    final p = DateUtilsX.toPkt(now.add(const Duration(days: 1)));
    final start = DateUtilsX.fromPkt(p.year, p.month, p.day, 10);
    return (start, start.add(const Duration(hours: 3)));
  }

  /// Keeps the event length when the start moves (like calendar apps).
  static DateTime shiftedEnd(DateTime oldStart, DateTime oldEnd, DateTime s) {
    final length = oldEnd.difference(oldStart);
    return s.add(length.isNegative ? const Duration(hours: 1) : length);
  }

  // ───────────────────────── Venue ─────────────────────────

  /// "Other place" (typed name + map pin) instead of a campus venue from
  /// the Venue Database. Saved with an empty `venueId`.
  static bool isCustomVenue(EventModel e) =>
      e.venueId.isEmpty &&
      (e.venueName.trim().isNotEmpty || e.venueLat != 0 || e.venueLng != 0);

  static String? placeNameError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Enter the venue name';
    if (t.length < 2) return 'Use at least 2 characters';
    if (t.length > placeNameMax) return 'Use at most $placeNameMax characters';
    return null;
  }

  /// "3.2 km from IUB Baghdad campus" (under 1.5 km → on campus).
  static String campusDistanceLabel(double km) => km < 1.5
      ? 'On or near the IUB Baghdad campus'
      : '${km.toStringAsFixed(1)} km from the IUB Baghdad campus';

  // ───────────────────────── Anti-clash ─────────────────────────

  /// First slot of ANOTHER event that overlaps [start, end).
  static VenueSlot? findClash(
    Iterable<VenueSlot> slots, {
    required String eventId,
    required DateTime start,
    required DateTime end,
  }) {
    for (final s in slots) {
      if (s.eventId == eventId) continue;
      if (DateUtilsX.overlaps(start, end, s.startAt, s.endAt)) return s;
    }
    return null;
  }

  /// Slots of one schedule doc after removing [eventId] and adding [add].
  static List<VenueSlot> mergeSlots(
    Iterable<VenueSlot> slots,
    String eventId, [
    VenueSlot? add,
  ]) => [
    for (final s in slots)
      if (s.eventId != eventId) s,
    ?add,
  ]..sort((a, b) => a.startAt.compareTo(b.startAt));

  /// `Clash with "Tech Talk" 2:00 PM – 5:00 PM` (+ day when it differs).
  static String clashMessage(VenueSlot s, DateTime eventStart) {
    final day = DateUtilsX.isSamePktDay(s.startAt, eventStart)
        ? ''
        : '${Formatters.shortDate(s.startAt)}, ';
    return 'Clash with "${s.title}" '
        '$day${Formatters.timeRange(s.startAt, s.endAt)}';
  }

  // ───────────────────────── Tickets ─────────────────────────

  static const String vip = 'vip';
  static const String frontRow = 'front_row';
  static const String general = 'general';
  static const List<String> tierIds = [vip, frontRow, general];

  static TicketTier presetTier(String id) => switch (id) {
    vip => const TicketTier(
      id: vip,
      name: 'VIP',
      perks: ['Reserved seating', 'Refreshments'],
    ),
    frontRow => const TicketTier(
      id: frontRow,
      name: 'Front Row',
      perks: ['Front seats'],
      order: 1,
    ),
    _ => const TicketTier(id: general, name: 'General', order: 2),
  };

  /// Tiers that will be saved: Simple → only General; Free → prices 0;
  /// no outsiders → one price for everyone (outsiderPrice = studentPrice).
  static Map<String, TicketTier> finalTiers({
    required Map<String, TicketTier> all,
    required Set<String> enabled,
    required TicketMode mode,
    required bool isFree,
    required bool outsiders,
  }) {
    final ids = mode == TicketMode.simple
        ? const [general]
        : [
            for (final id in tierIds)
              if (enabled.contains(id)) id,
          ];
    return {
      for (final id in ids)
        id: () {
          final t = all[id] ?? presetTier(id);
          if (isFree) return t.copyWith(studentPrice: 0, outsiderPrice: 0);
          return outsiders ? t : t.copyWith(outsiderPrice: t.studentPrice);
        }(),
    };
  }

  static int totalCapacity(Iterable<TicketTier> tiers) =>
      tiers.fold(0, (sum, t) => sum + t.capacity);

  static TierCheck checkTiers({
    required Map<String, TicketTier> tiers,
    required bool isFree,
    required int venueCapacity,
    required EventLevel level,
    int seatLimit = 0,
  }) {
    final group = outsiderGroup(level);
    final own = level == EventLevel.faculty ? 'faculty' : 'department';
    final errors = <String, String>{};
    final warnings = <String>[];
    for (final t in tiers.values) {
      if (t.capacity < 1) {
        errors[t.id] = 'Add the number of seats';
      } else if (t.capacity > capacityMax) {
        errors[t.id] = 'At most $capacityMax seats';
      } else if (!isFree &&
          (t.studentPrice > priceMax || t.outsiderPrice > priceMax)) {
        errors[t.id] = 'Price can be at most ${Formatters.currency(priceMax)}';
      } else if (!isFree && group != null && t.outsiderPrice < t.studentPrice) {
        warnings.add(
          '${t.name}: ${group.toLowerCase()} pay less than this $own',
        );
      }
    }
    final total = totalCapacity(tiers.values);
    String? formError;
    if (tiers.isEmpty) {
      formError = 'Turn on at least one ticket tier';
    } else if (!isFree && tiers.values.every((t) => t.isFree)) {
      formError = 'Set a price, or mark the event as free';
    } else if (venueCapacity > 0 && total > venueCapacity) {
      formError =
          'Total seats ($total) are more than the venue capacity '
          '($venueCapacity)';
    } else if (seatLimit > 0 && total > seatLimit) {
      formError =
          'Total seats ($total) are more than the limit of '
          '${Formatters.number(seatLimit)} per event';
    }
    return TierCheck(
      errors: errors,
      warnings: warnings,
      total: total,
      formError: formError,
    );
  }

  // ───────────────────────── Audience ─────────────────────────

  /// University events are for everyone at IUB — no outsiders. Faculty /
  /// department events call students of other faculties / departments
  /// "outsiders".
  static bool hasOutsiders(EventLevel level) => level != EventLevel.university;

  /// Outsiders may book this event.
  static bool outsidersOn(EventModel e) =>
      hasOutsiders(e.level) && e.allowOutsiders;

  /// (main price, outsider price) field labels. Null = no outsider price.
  static (String, String?) priceLabels(EventLevel level) => switch (level) {
    EventLevel.university => ('Ticket price', null),
    EventLevel.faculty => ('Faculty price', 'Other faculties'),
    EventLevel.department => ('Department price', 'Other departments'),
  };

  /// "Other faculties" / "Other departments" (null for university).
  static String? outsiderGroup(EventLevel level) => switch (level) {
    EventLevel.university => null,
    EventLevel.faculty => 'Other faculties',
    EventLevel.department => 'Other departments',
  };

  /// Who the event is for: "All IUB students" / faculty / department name.
  static String audienceName(EventModel e) => switch (e.level) {
    EventLevel.university => 'All IUB students',
    EventLevel.faculty =>
      IubDirectory.faculty(e.facultyCode)?.name ?? 'the selected faculty',
    EventLevel.department =>
      IubDirectory.department(e.departmentCode)?.name ??
          'the selected department',
  };

  /// One line for summaries: who can book.
  static String audienceLine(EventModel e) {
    final group = outsiderGroup(e.level);
    if (group == null) return 'Open to all IUB students';
    return e.allowOutsiders
        ? '${audienceName(e)} + ${group.toLowerCase()}'
        : 'Only ${audienceName(e)}';
  }

  // ───────────────────────── Speakers ─────────────────────────

  static String? speakerNameError(String v) {
    final t = v.trim();
    if (t.length < 2) return 'Speaker name is required';
    if (t.length > speakerNameMax) return 'Too long (max $speakerNameMax)';
    return null;
  }

  /// Empty is fine. `linkedin.com/in/x` → `https://linkedin.com/in/x`.
  static String? normalizeUrl(String v) {
    final t = v.trim();
    if (t.isEmpty) return null;
    return t.startsWith(RegExp('https?://', caseSensitive: false))
        ? t
        : 'https://$t';
  }

  static String? urlError(String v) {
    final url = normalizeUrl(v);
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    final ok =
        uri != null &&
        uri.host.contains('.') &&
        !uri.host.startsWith('.') &&
        url.length <= 200;
    return ok ? null : 'Enter a valid link';
  }

  // ───────────────────────── Drafts & status ─────────────────────────

  /// `draftStep` = number of finished steps (0–4).
  static double progress(int stepsDone) =>
      (stepsDone.clamp(0, stepCount)) / stepCount;

  static String progressLabel(int stepsDone) =>
      '${stepsDone.clamp(0, stepCount)} of $stepCount steps completed';

  /// Step to open when a draft is resumed.
  static int resumeStep(int stepsDone) => stepsDone.clamp(0, stepCount - 1);

  static EventEditMode editMode(EventModel e, DateTime now) =>
      switch (e.status) {
        EventStatus.draft ||
        EventStatus.pending ||
        EventStatus.rejected => EventEditMode.full,
        EventStatus.approved || EventStatus.postponed =>
          e.endAt.isAfter(now) ? EventEditMode.minor : EventEditMode.locked,
        _ => EventEditMode.locked,
      };

  static List<String> keywords(EventModel e) => SearchKeywords.build(
    title: e.title,
    tags: [for (final t in e.interestTags) t.replaceAll('_', ' ')],
    venueName: e.venueName,
    speakers: [for (final s in e.speakers) s.name],
    organizer: e.organizerName,
    category: e.category,
  );

  static String levelLabel(EventModel e) => switch (e.level) {
    EventLevel.university => 'University Level',
    EventLevel.faculty =>
      'Faculty Level${_suffix(IubDirectory.faculty(e.facultyCode)?.code)}',
    EventLevel.department =>
      'Department Level${_suffix(IubDirectory.department(e.departmentCode)?.code)}',
  };

  static String _suffix(String? code) => code == null ? '' : ' · $code';
}

/// Dashboard tabs → one Firestore query each (organizerId + status [+ endAt]).
enum OrganizerTab {
  active('Active', ['approved'], ended: false),
  pending('Pending', ['pending']),
  rejected('Rejected', ['rejected']),
  postponed('Postponed', ['postponed'], ended: false),
  completed('Completed', ['approved', 'postponed', 'completed'], ended: true);

  const OrganizerTab(this.label, this.statuses, {this.ended});

  final String label;
  final List<String> statuses;

  /// null = any time, false = not ended yet, true = already ended.
  final bool? ended;

  /// Field the query is ordered by (a range filter must order by itself).
  String get orderField => ended == null ? 'startAt' : 'endAt';

  /// Ended / rejected → newest first. Upcoming / pending → soonest first.
  bool get descending => ended ?? this == rejected;
}

/// Auto-made FAQ for the event page — answers come from the settings, so
/// they are always true.
abstract final class EventFaq {
  static List<(String, String)> of(EventModel e) {
    final tiers = e.sortedTiers;
    final group = EventFormLogic.outsiderGroup(e.level)?.toLowerCase();
    final from = tiers.isEmpty || e.isFree
        ? ''
        : ' Tickets for $group start from '
              '${Formatters.currency(tiers.map((t) => t.outsiderPrice).reduce(min), freeLabel: true)}.';
    final audience = EventFormLogic.audienceName(e);
    return [
      (
        'Will there be a certificate?',
        'Yes. Everyone whose ticket is scanned at the entry gets a digital '
            'certificate in My Certificates after the event.',
      ),
      (
        'Who can book this event?',
        group == null
            ? 'All IUB students can book tickets for this event.'
            : e.allowOutsiders
            ? 'Students of $audience and of $group can book.$from'
            : 'Only students of $audience can book tickets.',
      ),
      (
        'How do I get a ticket?',
        switch (e.bookingMode) {
          BookingMode.online =>
            'Book online in the app. Your QR ticket appears in My Tickets.',
          BookingMode.physical =>
            'Tickets are sold at the venue only, before the event starts.',
          BookingMode.both =>
            'Book online in the app, or buy a ticket at the venue.',
        },
      ),
      if (!e.isFree)
        (
          'Can I get a refund?',
          e.refundAllowed
              ? 'Yes. Cancel from My Tickets until '
                    '${RefundPolicy.window(e.refundCutoffHours)} before the '
                    'event starts for a full refund.'
                    '${e.refundNote.trim().isEmpty ? '' : ' ${e.refundNote.trim()}'}'
              : 'No. Tickets for this event are non-refundable.',
        ),
      (
        'What should I bring to the event?',
        'Your QR ticket from My Tickets and your university ID card.',
      ),
    ];
  }
}
