import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/features/event_details/logic/event_details_logic.dart';
import 'package:unievent_360/features/waitlist/logic/waitlist_logic.dart';

import '../../helpers/booking_fakes.dart';
import '../../helpers/discovery_fakes.dart';
import '../../helpers/event_details_fakes.dart';
import '../../helpers/waitlist_fakes.dart';

void main() {
  const min = Duration(minutes: 1);

  group('limits', () {
    test('offer window stays inside 2–60 minutes', () {
      expect(WaitlistLogic.offerMinutes(0), 2);
      expect(WaitlistLogic.offerMinutes(10), 10);
      expect(WaitlistLogic.offerMinutes(90), 60);
    });

    test('one seat per student', () {
      expect(WaitlistLogic.maxQuantity, 1);
    });

    test('free seats never negative', () {
      expect(WaitlistLogic.free(null), 0);
      expect(WaitlistLogic.free(seats('general', capacity: 5, sold: 3)), 2);
    });
  });

  group('canJoin', () {
    (bool, String?) join({bool booked = false, bool queued = false}) =>
        WaitlistLogic.canJoin(
          user: student(),
          event: bookableEvent(),
          booking: booked ? paidBooking(status: BookingStatus.confirmed) : null,
          entry: queued ? waitEntry() : null,
          now: discoNow,
        );

    test('student without tickets may join', () => expect(join().$1, isTrue));

    test('tickets already → no', () {
      expect(join(booked: true).$2, 'You already have tickets for this event.');
    });

    test('already queued → no', () {
      expect(join(queued: true).$2, "You're already on the waitlist.");
    });

    test('an expired seat hold does not count as tickets', () {
      final old = paidBooking(reservedUntil: discoNow.subtract(min));
      expect(WaitlistLogic.hasSeats(old, discoNow), isFalse);
      expect(WaitlistLogic.hasSeats(paidBooking(), discoNow), isTrue);
    });
  });

  test('joinable = sold-out tiers only', () {
    final stocks = EventDetailsLogic.stocks(bookableEvent(), {
      'general': seats('general', sold: 100),
      'vip': seats('vip', capacity: 20, sold: 3),
    }, student());
    expect(WaitlistLogic.joinable(stocks).map((s) => s.tier.id), ['general']);
  });

  test('pickNext skips entries that need more seats than are free', () {
    final head = [
      waitEntry(uid: 'a', quantity: 2, ago: const Duration(hours: 3)),
      waitEntry(uid: 'b', ago: const Duration(hours: 2)),
    ];
    expect(WaitlistLogic.pickNext(head, 1)?.uid, 'b');
    expect(WaitlistLogic.pickNext(head, 2)?.uid, 'a');
    expect(WaitlistLogic.pickNext(head, 0), isNull);
  });

  group('offer timer', () {
    test('view: offered → waiting → expired', () {
      final live = waitEntry(offerLeft: const Duration(minutes: 4));
      expect(WaitlistLogic.view(live, discoNow), WaitlistView.offered);
      expect(WaitlistLogic.view(waitEntry(), discoNow), WaitlistView.waiting);
      final late = waitEntry(offerLeft: -min);
      expect(WaitlistLogic.view(late, discoNow), WaitlistView.expired);
    });

    test('MIN : SEC boxes and the full window text', () {
      final e = waitEntry(offerLeft: const Duration(minutes: 4, seconds: 5));
      expect(WaitlistLogic.minSec(WaitlistLogic.offerLeft(e, discoNow)), (
        '04',
        '05',
      ));
      expect(WaitlistLogic.minSec(-min), ('00', '00'));
      expect(WaitlistLogic.windowText(e, discoNow), '10:00 min');
    });
  });

  test('visible only while the event is open and the place counts', () {
    final e = bookableEvent();
    expect(WaitlistLogic.visible(waitEntry(), e, discoNow), isTrue);
    final expired = waitEntry(status: WaitlistStatus.expired);
    expect(WaitlistLogic.visible(expired, e, discoNow), isTrue);
    final left = waitEntry(status: WaitlistStatus.left);
    expect(WaitlistLogic.visible(left, e, discoNow), isFalse);
    expect(WaitlistLogic.visible(waitEntry(), e, nov(6)), isFalse);
    final off = e.copyWith(status: EventStatus.cancelled);
    expect(WaitlistLogic.visible(waitEntry(), off, discoNow), isFalse);
    expect(WaitlistLogic.visible(waitEntry(), null, discoNow), isFalse);
  });
}
