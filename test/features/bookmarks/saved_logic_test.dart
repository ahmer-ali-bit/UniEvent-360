import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/core/utils/formatters.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/bookmarks/logic/saved_logic.dart';

import '../../helpers/bookmark_fakes.dart';
import '../../helpers/test_clock.dart';
import '../../helpers/discovery_fakes.dart';

SavedItem item(EventModel e, {BookingModel? booking, bool gone = false}) =>
    SavedItem(
      bookmark: bookmarkOf(e),
      event: gone ? null : e,
      booking: booking,
    );

BookingModel order(BookingStatus status, {DateTime? until}) => BookingModel(
  id: 'e1_stu',
  bookingCode: 'UE-1',
  holderName: 'Ahmer',
  eventId: 'e1',
  eventTitle: 'Campus Event',
  eventStartAt: nov(5),
  tierId: 'general',
  tierName: 'General',
  createdAt: discoNow,
  status: status,
  reservedUntil: until,
);

void main() {
  final now = discoNow; // Tue 3 Nov, 10:00 PKT
  final user = student();

  group('canSave / isPast', () {
    test('only published events that have not ended', () {
      expect(SavedLogic.canSave(disco('a'), now), isTrue);
      expect(
        SavedLogic.canSave(disco('a', status: EventStatus.postponed), now),
        isTrue,
      );
      expect(
        SavedLogic.canSave(disco('a', status: EventStatus.pending), now),
        isFalse,
      );
      expect(
        SavedLogic.canSave(disco('a', start: nov(1), end: nov(1, 12)), now),
        isFalse,
      );
    });

    test('ended, cancelled and gone events are past', () {
      expect(SavedLogic.isPast(item(disco('a')), now), isFalse);
      expect(SavedLogic.isPast(item(disco('a'), gone: true), now), isTrue);
      expect(
        SavedLogic.isPast(item(disco('a', status: EventStatus.cancelled)), now),
        isTrue,
      );
      expect(
        SavedLogic.isPast(
          item(disco('a', start: nov(2), end: nov(2, 12))),
          now,
        ),
        isTrue,
      );
      // Running right now = still upcoming.
      expect(
        SavedLogic.isPast(
          item(disco('a', start: nov(3, 9), end: nov(3, 12))),
          now,
        ),
        isFalse,
      );
    });

    test('only ended or completed events auto-remove their bookmark', () {
      expect(
        SavedLogic.shouldRemoveEndedBookmark(
          item(disco('ended', start: nov(2), end: nov(2, 12))),
          now,
        ),
        isTrue,
      );
      expect(
        SavedLogic.shouldRemoveEndedBookmark(
          item(disco('completed', status: EventStatus.completed)),
          now,
        ),
        isTrue,
      );
      expect(
        SavedLogic.shouldRemoveEndedBookmark(item(disco('upcoming')), now),
        isFalse,
      );
      expect(
        SavedLogic.shouldRemoveEndedBookmark(
          item(disco('cancelled', status: EventStatus.cancelled)),
          now,
        ),
        isFalse,
      );
      expect(
        SavedLogic.shouldRemoveEndedBookmark(item(disco('gone'), gone: true), now),
        isFalse,
      );
    });
  });

  test('chips: today / this week / upcoming (PKT)', () {
    final today = disco('t', start: nov(3, 15));
    final week = disco('w', start: nov(7));
    final later = disco('l', start: nov(12));
    for (final (f, hits) in [
      (SavedFilter.all, [true, true, true]),
      (SavedFilter.today, [true, false, false]),
      (SavedFilter.week, [true, true, false]),
      (SavedFilter.upcoming, [false, false, true]),
    ]) {
      expect(
        [
          for (final e in [today, week, later]) SavedLogic.matches(f, e, now),
        ],
        hits,
        reason: f.label,
      );
    }
  });

  test('sort: soonest first / recently saved (stable)', () {
    final a = SavedItem(
      bookmark: bookmarkOf(disco('a', start: nov(9)), ago: Duration.zero),
      event: disco('a', start: nov(9)),
    );
    final b = SavedItem(
      bookmark: bookmarkOf(disco('b', start: nov(4)), ago: Duration(hours: 2)),
      event: disco('b', start: nov(4)),
    );
    final c = SavedItem(
      bookmark: bookmarkOf(disco('c', start: nov(4)), ago: Duration(hours: 1)),
      event: disco('c', start: nov(4)),
    );
    expect(SavedLogic.sorted([a, c, b], SavedSort.soonest).map((i) => i.id), [
      'b',
      'c',
      'a',
    ]);
    expect(SavedLogic.sorted([b, a, c], SavedSort.recent).map((i) => i.id), [
      'a',
      'c',
      'b',
    ]);
  });

  test('sold out and "onwards" price', () {
    expect(SavedLogic.soldOut(disco('a', bookings: 500)), isFalse); // no cap
    expect(
      SavedLogic.soldOut(
        disco('a', bookings: 100).copyWith(totalCapacity: 100),
      ),
      isTrue,
    );
    expect(SavedLogic.manyPrices(user, disco('a')), isFalse);
    expect(SavedLogic.manyPrices(user, disco('a', free: true)), isFalse);
    final two = disco('a').copyWith(
      tiers: const {
        'general': TicketTier(
          id: 'general',
          name: 'General',
          studentPrice: 300,
          outsiderPrice: 500,
          capacity: 100,
        ),
        'vip': TicketTier(
          id: 'vip',
          name: 'VIP',
          studentPrice: 900,
          outsiderPrice: 1200,
          capacity: 10,
        ),
      },
    );
    expect(SavedLogic.manyPrices(user, two), isTrue);
  });

  test('card button for every state', () {
    SavedAction act(SavedItem i) => SavedLogic.action(i, user, now);
    final e = disco('e1');
    expect(act(item(e, gone: true)), SavedAction.unavailable);
    expect(
      act(item(disco('e1', status: EventStatus.cancelled))),
      SavedAction.cancelled,
    );
    expect(
      act(item(disco('e1', start: nov(1), end: nov(1, 12)))),
      SavedAction.ended,
    );
    expect(
      act(item(e, booking: order(BookingStatus.confirmed))),
      SavedAction.booked,
    );
    expect(
      act(item(e, booking: order(BookingStatus.pending))),
      SavedAction.review,
    );
    expect(
      act(
        item(
          e,
          booking: order(
            BookingStatus.reserved,
            until: now.add(const Duration(minutes: 5)),
          ),
        ),
      ),
      SavedAction.pay,
    );
    // An expired hold or a cancelled order → book again.
    expect(
      act(
        item(
          e,
          booking: order(
            BookingStatus.reserved,
            until: now.subtract(const Duration(minutes: 1)),
          ),
        ),
      ),
      SavedAction.book,
    );
    expect(
      act(item(e, booking: order(BookingStatus.cancelled))),
      SavedAction.book,
    );
    expect(
      act(item(disco('e1', start: nov(3, 9), end: nov(3, 12)))),
      SavedAction.live,
    );
    expect(
      act(item(e.copyWith(bookingMode: BookingMode.physical))),
      SavedAction.atVenue,
    );
    expect(
      act(item(disco('e1', bookings: 5).copyWith(totalCapacity: 5))),
      SavedAction.soldOut,
    );
    expect(act(item(e)), SavedAction.book);
    expect(SavedAction.ended.disabled, isTrue);
    expect(SavedAction.book.disabled, isFalse);

    // Department event closed to outsiders: the student of another
    // department keeps it saved but has nothing to book.
    final locked = disco(
      'e2',
      level: EventLevel.department,
      dept: 'SE',
      outsiders: false,
    );
    expect(act(item(locked)), SavedAction.restricted);
    expect(SavedAction.restricted.disabled, isTrue);
    expect(SavedAction.restricted.label, 'Not for you');
    // The same event for a student of that department is bookable.
    expect(
      SavedLogic.action(item(locked), student(dept: 'SE'), now),
      SavedAction.book,
    );
    // Open-to-outsiders department events still book.
    expect(
      act(item(disco('e3', level: EventLevel.department, dept: 'SE'))),
      SavedAction.book,
    );
  });

  group('pill', () {
    test('reminder 24 h before when reminders work', () {
      final (label, tone) = SavedLogic.pill(
        disco('a', start: nov(6, 14)),
        now,
        canRemind: true,
      );
      expect(label, SavedLogic.reminderText(shiftPkt(11, 5, 14)));
      expect(tone, PillTone.reminder);
    });

    test('countdown when reminders are off (web)', () {
      final (label, tone) = SavedLogic.pill(
        disco('a', start: nov(6, 14)),
        now,
        canRemind: false,
      );
      expect(label, 'Starts in 3 days');
      expect(tone, PillTone.neutral);
    });

    test('starting soon and live', () {
      expect(
        SavedLogic.pill(disco('a', start: nov(3, 15)), now, canRemind: true),
        ('Starts in 5 hr', PillTone.soon),
      );
      expect(
        SavedLogic.pill(
          disco('a', start: nov(3, 9), end: nov(3, 12)),
          now,
          canRemind: true,
        ).$2,
        PillTone.live,
      );
    });
  });

  test('past row subline', () {
    expect(
      SavedLogic.pastLabel(item(disco('a'), gone: true)),
      'No longer available',
    );
    expect(
      SavedLogic.pastLabel(item(disco('a', status: EventStatus.cancelled))),
      'Cancelled',
    );
    expect(
      SavedLogic.pastLabel(item(disco('a', start: nov(1), end: nov(1, 12)))),
      'Ended · ${Formatters.date(shiftPkt(11, 1, 12))}',
    );
  });
}
