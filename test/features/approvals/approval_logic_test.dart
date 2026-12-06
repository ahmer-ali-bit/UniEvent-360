import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/venue_slot.dart';
import 'package:unievent_360/features/approvals/logic/approval_logic.dart';

import '../../helpers/approval_fakes.dart';
import '../../helpers/event_fakes.dart';
import '../../helpers/user_admin_fakes.dart';
import '../../helpers/venue_fakes.dart';

void main() {
  final e = pendingEvent('e1');
  final venue = testVenue('v1');
  final org = approvalOrganizer;

  ReviewContext ctx({
    bool hasVenue = true,
    VenueSlot? clash,
    int? avg = 300,
    int samples = 3,
    bool hasOrg = true,
  }) => ReviewContext(
    venue: hasVenue ? venue : null,
    organizer: hasOrg ? org : null,
    clash: clash,
    categoryAverage: avg,
    categorySamples: samples,
  );

  CheckLevel level(List<ReviewCheck> checks, String label) =>
      checks.firstWhere((c) => c.label.startsWith(label)).level;

  group('reason', () {
    test('empty, short, long, ok', () {
      expect(ApprovalLogic.reasonError('  '), 'Please give a reason');
      expect(ApprovalLogic.reasonError('too short'), contains('min 10'));
      expect(ApprovalLogic.reasonError('x' * 301), contains('max 300'));
      expect(ApprovalLogic.reasonError('Venue is booked'), isNull);
    });

    test('quick reasons are valid reasons', () {
      for (final (_, text) in ApprovalLogic.quickReasons) {
        expect(ApprovalLogic.reasonError(text), isNull);
      }
    });
  });

  group('checks', () {
    test('clean event → all ok, can approve', () {
      final checks = ApprovalLogic.checks(e, ctx(), eventNow);
      expect(checks.every((c) => c.level == CheckLevel.ok), isTrue);
      expect(level(checks, 'Venue available'), CheckLevel.ok);
      expect(level(checks, 'Capacity fits'), CheckLevel.ok);
      expect(ApprovalLogic.canApprove(checks), isTrue);
    });

    test('clash, missing venue and passed start block approval', () {
      final clash = VenueSlot(
        eventId: 'other',
        title: 'Robotics Expo',
        startAt: nov5(11),
        endAt: nov5(14),
      );
      var checks = ApprovalLogic.checks(e, ctx(clash: clash), eventNow);
      expect(level(checks, 'Venue clash'), CheckLevel.blocker);
      expect(ApprovalLogic.canApprove(checks), isFalse);

      checks = ApprovalLogic.checks(e, ctx(hasVenue: false), eventNow);
      expect(level(checks, 'Venue not found'), CheckLevel.blocker);

      checks = ApprovalLogic.checks(e, ctx(), nov5(11));
      expect(level(checks, 'Start time has passed'), CheckLevel.blocker);
    });

    test('starts within 24 h → warning only', () {
      final checks = ApprovalLogic.checks(e, ctx(), nov5(5));
      expect(level(checks, 'Starts in'), CheckLevel.warning);
      expect(ApprovalLogic.canApprove(checks), isTrue);
    });

    test('price, seats and organizer warnings', () {
      final big = pendingEvent('e2', capacity: 900);
      final checks = ApprovalLogic.checks(big, ctx(avg: 100), eventNow);
      expect(level(checks, 'Price higher'), CheckLevel.warning);
      expect(level(checks, 'Seats exceed'), CheckLevel.warning);

      final off = ApprovalLogic.checks(
        e,
        ReviewContext(
          venue: venue,
          organizer: testUser('org', UserRole.organizer, active: false),
          categoryAverage: null,
          categorySamples: 0,
        ),
        eventNow,
      );
      expect(
        level(off, 'Organizer account is deactivated'),
        CheckLevel.warning,
      );
      expect(level(off, 'No category average'), CheckLevel.info);
    });

    test('other place → info, never a clash', () {
      final custom = pendingEvent('e3', venueId: '').copyWith(
        venueName: 'Lal Sohanra Park',
        venueLat: 29.40,
        venueLng: 71.80,
      );
      final checks = ApprovalLogic.checks(
        custom,
        ctx(hasVenue: false),
        eventNow,
      );
      expect(level(checks, 'Other place'), CheckLevel.info);
      expect(checks.any((c) => c.label.startsWith('Capacity')), isFalse);
      expect(ApprovalLogic.canApprove(checks), isTrue);
    });

    test('missing cover is a blocker', () {
      final noCover = e.copyWith(coverUrl: '');
      expect(ApprovalLogic.missingFields(noCover), ['cover image']);
      final checks = ApprovalLogic.checks(noCover, ctx(), eventNow);
      expect(level(checks, 'Required fields missing'), CheckLevel.blocker);
    });
  });

  group('helpers', () {
    test('submittedAt = last pending entry, else updatedAt', () {
      final at = DateTime.utc(2026, 10, 20).add(eventShift);
      expect(ApprovalLogic.submittedAt(e), at);
      final plain = testEvent('x', updated: at.add(const Duration(days: 5)));
      expect(ApprovalLogic.submittedAt(plain), at.add(const Duration(days: 5)));
    });

    test('averagePrice skips itself and free events', () {
      final events = [testEvent('a'), testEvent('b').copyWith(isFree: true), e];
      expect(ApprovalLogic.averagePrice(events, 'e1'), (300, 1));
      expect(ApprovalLogic.averagePrice(const [], 'e1'), (null, 0));
    });

    test('position', () {
      expect(ApprovalLogic.position(0, 5), '1 of 5');
      expect(ApprovalLogic.position(-1, 5), isNull);
    });

    test('changeSummary', () {
      expect(
        ApprovalLogic.changeSummary(changeEvent('c', PendingChangeType.cancel)),
        'Cancel this event',
      );
      final p = changeEvent(
        'p',
        PendingChangeType.postpone,
        newStart: nov5(10),
      );
      expect(ApprovalLogic.changeSummary(p), contains('→'));
      expect(ApprovalLogic.changeSummary(p), isNot(contains('·')));
      final moved = changeEvent(
        'm',
        PendingChangeType.postpone,
        newStart: nov5(10),
        newVenueId: 'v2',
        newVenueName: 'Seminar Hall 2',
      );
      expect(ApprovalLogic.changeSummary(moved), endsWith('· Seminar Hall 2'));
      expect(ApprovalLogic.changeSummary(e), isNull);
    });

    test('activityText says "you" for my own actions', () {
      final log = AuditLogModel(
        id: 'l1',
        actorId: 'ad',
        actorName: 'Sara Admin',
        actorRole: UserRole.admin,
        action: AuditAction.eventApproved,
        targetType: 'event',
        targetId: 'e1',
        targetName: 'Tech Fest',
        createdAt: eventNow,
      );
      expect(
        ApprovalLogic.activityText(log, 'ad'),
        "Event 'Tech Fest' approved by you",
      );
      expect(ApprovalLogic.activityText(log, 'x'), contains('Sara Admin'));
    });

    test('isActiveOrganizer', () {
      expect(ApprovalLogic.isActiveOrganizer(org), isTrue);
      expect(
        ApprovalLogic.isActiveOrganizer(testUser('s', UserRole.student)),
        isFalse,
      );
      expect(ApprovalLogic.isActiveOrganizer(null), isFalse);
    });
  });

  test('pending event round-trips its history', () {
    final back = EventModel.fromMap(e.toMap(), e.id);
    expect(back.statusHistory.single.status, EventStatus.pending);
  });
}
