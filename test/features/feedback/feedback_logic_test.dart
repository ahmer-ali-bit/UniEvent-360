import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/features/feedback/logic/feedback_logic.dart';

import '../../helpers/booking_fakes.dart';
import '../../helpers/discovery_fakes.dart';
import '../../helpers/ticket_fakes.dart';

void main() {
  final e = bookableEvent(); // ends 5 Nov, 6 PM PKT
  final end = e.endAt;
  const days = 7;

  FeedbackBlock? block(DateTime now, {bool attended = true, EventStatus? s}) =>
      FeedbackLogic.block(
        event: s == null ? e : e.copyWith(status: s),
        attended: attended,
        now: now,
        days: days,
      );

  group('labels', () {
    test('stars, emojis and chips line up', () {
      expect(FeedbackLogic.labels, hasLength(5));
      expect(FeedbackLogic.emojis, hasLength(5));
      expect(FeedbackLogic.label(1), 'Terrible');
      expect(FeedbackLogic.label(4), 'Good');
      expect(FeedbackLogic.label(5), 'Excellent');
      expect(FeedbackLogic.label(0), 'Tap a star to rate');
      expect(FeedbackLogic.emojis.first, '😡');
      expect(FeedbackLogic.emojis.last, '😍');
      expect(FeedbackLogic.quickTags, hasLength(6));
    });
  });

  group('window', () {
    test('opens at the end, closes after N days', () {
      expect(
        FeedbackLogic.windowEnd(e, days),
        end.add(const Duration(days: 7)),
      );
      expect(FeedbackLogic.inWindow(e, end, days), isTrue);
      expect(
        FeedbackLogic.inWindow(e, end.subtract(const Duration(minutes: 1)), 7),
        isFalse,
      );
      expect(
        FeedbackLogic.inWindow(e, end.add(const Duration(days: 7)), days),
        isFalse,
      );
      expect(
        FeedbackLogic.inWindow(
          e.copyWith(status: EventStatus.cancelled),
          end.add(const Duration(hours: 1)),
          days,
        ),
        isFalse,
      );
    });
  });

  group('block', () {
    final after = end.add(const Duration(hours: 2));

    test('allowed for an attendee inside the window', () {
      expect(block(after), isNull);
    });

    test('cancelled → not ended → not attended → closed', () {
      expect(block(after, s: EventStatus.cancelled), FeedbackBlock.cancelled);
      expect(block(discoNow), FeedbackBlock.notEnded);
      expect(block(after, attended: false), FeedbackBlock.notAttended);
      expect(block(end.add(const Duration(days: 8))), FeedbackBlock.closed);
      expect(
        block(end.add(const Duration(days: 8)), attended: false),
        FeedbackBlock.notAttended,
      );
    });

    test('messages explain the reason', () {
      expect(
        FeedbackLogic.message(FeedbackBlock.notEnded, e, days),
        contains('after it ends'),
      );
      expect(
        FeedbackLogic.message(FeedbackBlock.notAttended, e, days),
        contains('scanned at the gate'),
      );
      expect(
        FeedbackLogic.message(FeedbackBlock.closed, e, days),
        contains('for 7 days'),
      );
      expect(
        FeedbackLogic.message(FeedbackBlock.closed, e, 1),
        contains('1 day'),
      );
      expect(FeedbackLogic.title(FeedbackBlock.cancelled), 'Event cancelled');
    });
  });

  group('My Tickets offer', () {
    final b = walletBooking();
    final used = [ticketOf(b, 1, status: TicketStatus.used), ticketOf(b, 2)];
    final after = end.add(const Duration(days: 1));

    test('only with a used seat, inside the window', () {
      expect(FeedbackLogic.canOffer(used, e, after, days), isTrue);
      expect(FeedbackLogic.canOffer([ticketOf(b, 1)], e, after, days), isFalse);
      expect(FeedbackLogic.canOffer(used, null, after, days), isFalse);
      expect(
        FeedbackLogic.canOffer(used, e, end.add(const Duration(days: 9)), 7),
        isFalse,
      );
    });
  });

  group('input', () {
    test('review is trimmed and limited', () {
      expect(FeedbackLogic.cleanReview('   '), isNull);
      expect(FeedbackLogic.cleanReview('  Nice  '), 'Nice');
      expect(FeedbackLogic.reviewError('x' * 500), isNull);
      expect(FeedbackLogic.reviewError('x' * 501), contains('500'));
    });

    test('chips: known only, fixed order', () {
      expect(
        FeedbackLogic.cleanTags(['Learning', 'Free Food', 'Great Speaker']),
        ['Great Speaker', 'Learning'],
      );
    });

    test('rating must be 1–5', () {
      expect(FeedbackLogic.ratingError(0), isNotNull);
      expect(FeedbackLogic.ratingError(6), isNotNull);
      expect(FeedbackLogic.ratingError(3), isNull);
    });

    test('delta: +1 count only on the first rating', () {
      expect(FeedbackLogic.delta(null, 4), (4, 1));
      expect(FeedbackLogic.delta(4, 5), (1, 0));
      expect(FeedbackLogic.delta(5, 2), (-3, 0));
      expect(FeedbackLogic.delta(3, 3), (0, 0));
    });
  });
}
