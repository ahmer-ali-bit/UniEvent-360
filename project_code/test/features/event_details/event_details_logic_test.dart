import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/event_details/logic/event_details_logic.dart';

import '../../helpers/discovery_fakes.dart';
import '../../helpers/event_details_fakes.dart';

void main() {
  final it = student();
  final cs = student(uid: 'cs', dept: 'CS', faculty: 'FOC');

  DetailsCta cta(
    EventModel e, {
    Object? user = 'it',
    DateTime? now,
    List<TierStock>? stocks,
    bool booked = false,
    int? feedbackDays,
  }) => EventDetailsLogic.cta(
    event: e,
    user: user == 'it' ? it : (user == 'cs' ? cs : null),
    booking: booked ? booking(e.id) : null,
    stocks: stocks ?? EventDetailsLogic.stocks(e, const {}, it),
    now: now ?? discoNow,
    feedbackDays: feedbackDays,
  );

  group('visibility', () {
    test('published statuses are public, others are not', () {
      expect(EventDetailsLogic.isPublic(richEvent()), isTrue);
      expect(
        EventDetailsLogic.isPublic(richEvent(status: EventStatus.cancelled)),
        isTrue,
      );
      expect(
        EventDetailsLogic.isPublic(richEvent(status: EventStatus.pending)),
        isFalse,
      );
      expect(
        EventDetailsLogic.isPublic(richEvent(status: EventStatus.draft)),
        isFalse,
      );
    });
  });

  group('price', () {
    test('insider sees student rate with department code', () {
      final p = EventDetailsLogic.price(it, richEvent());
      expect(p.headline, 'Starting from Rs. 500');
      expect(p.insiderLabel, 'IT students');
      expect(p.insiderPrice, 500);
      expect(p.outsiderLabel, 'Outsiders');
      expect(p.outsiderPrice, 800);
      expect(p.youPay, 'Student rate (IT)');
    });

    test('outsider pays the outsider price', () {
      final p = EventDetailsLogic.price(cs, richEvent());
      expect(p.from, 800);
      expect(p.youPay, 'Outsider rate');
    });

    test('closed event hides the outsider chip', () {
      final p = EventDetailsLogic.price(it, richEvent(outsiders: false));
      expect(p.outsiderLabel, isNull);
    });

    test('university event: one student price, no outsiders', () {
      final p = EventDetailsLogic.price(
        cs,
        richEvent(level: EventLevel.university),
      );
      expect(p.insiderLabel, 'Students');
      expect(p.outsiderLabel, isNull);
      expect(p.youPay, 'Student rate');
      expect(p.from, 500);
    });

    test('free event', () {
      final p = EventDetailsLogic.price(it, disco('f', free: true));
      expect(p.isFree, isTrue);
      expect(p.headline, 'Free entry');
      expect(p.youPay, isNull);
    });

    test('single tier shows a plain price', () {
      expect(EventDetailsLogic.price(it, disco('d')).headline, 'Rs. 300');
    });
  });

  group('stocks', () {
    test('uses live seats, falls back to capacity', () {
      final s = EventDetailsLogic.stocks(richEvent(), {
        'vip': seats('vip', capacity: 20, sold: 15),
      }, it);
      expect(s.map((t) => t.tier.id), ['general', 'vip']);
      expect(s[0].left, 100);
      expect(s[1].left, 5);
      expect(s[1].fewLeft, isTrue);
      expect(s[1].label, '5 left');
      expect(s[1].price, 1500);
    });

    test('sold out', () {
      final s = EventDetailsLogic.stocks(richEvent(), {
        'general': seats('general', sold: 100),
        'vip': seats('vip', capacity: 20, sold: 20),
      }, it);
      expect(s[0].label, 'Sold out');
      expect(EventDetailsLogic.allSoldOut(s), isTrue);
      expect(EventDetailsLogic.allSoldOut(const []), isFalse);
    });
  });

  group('audience', () {
    test('labels', () {
      expect(
        EventDetailsLogic.audience(richEvent(level: EventLevel.university)),
        (true, 'Open to all IUB students'),
      );
      expect(EventDetailsLogic.audience(richEvent()).$1, isTrue);
      final closed = EventDetailsLogic.audience(richEvent(outsiders: false));
      expect(closed.$1, isFalse);
      expect(closed.$2, contains('students only'));
    });
  });

  group('cta', () {
    test('book with the cheapest open seat', () {
      final c = cta(richEvent());
      expect(c.kind, CtaKind.book);
      expect(c.label, 'Book Now - Rs. 500');
      expect(c.enabled, isTrue);
    });

    test('cheapest tier sold out → next price', () {
      final e = richEvent();
      final s = EventDetailsLogic.stocks(e, {
        'general': seats('general', sold: 100),
      }, it);
      expect(cta(e, stocks: s).label, 'Book Now - Rs. 1,500');
    });

    test('free event', () {
      expect(cta(disco('f', free: true)).kind, CtaKind.free);
    });

    test('all sold out → waitlist', () {
      final e = richEvent();
      final s = EventDetailsLogic.stocks(e, {
        'general': seats('general', sold: 100),
        'vip': seats('vip', capacity: 20, sold: 20),
      }, it);
      expect(cta(e, stocks: s).kind, CtaKind.waitlist);
    });

    test('booked → view ticket (beats sold out)', () {
      expect(cta(richEvent(), booked: true).kind, CtaKind.viewTicket);
    });

    test('held seat → complete payment, expired hold → book', () {
      final e = richEvent();
      DetailsCta held(DateTime until) => EventDetailsLogic.cta(
        event: e,
        user: it,
        booking: booking(
          e.id,
          status: BookingStatus.reserved,
          reservedUntil: until,
        ),
        stocks: EventDetailsLogic.stocks(e, const {}, it),
        now: discoNow,
      );
      expect(
        held(discoNow.add(const Duration(minutes: 5))).kind,
        CtaKind.completePayment,
      );
      expect(
        held(discoNow.subtract(const Duration(minutes: 1))).kind,
        CtaKind.book,
      );
    });

    test('started, ended and cancelled', () {
      final e = richEvent();
      expect(
        cta(e, now: e.startAt.add(const Duration(minutes: 5))).kind,
        CtaKind.started,
      );
      expect(
        cta(e, now: e.endAt.add(const Duration(minutes: 1))).kind,
        CtaKind.ended,
      );
      expect(
        cta(richEvent(status: EventStatus.cancelled)).kind,
        CtaKind.cancelled,
      );
      expect(cta(richEvent(status: EventStatus.cancelled)).enabled, isFalse);
    });

    test('rate: booked + ended + inside the window', () {
      final e = richEvent();
      final after = e.endAt.add(const Duration(days: 1));
      final c = cta(e, now: after, booked: true, feedbackDays: 7);
      expect(c.kind, CtaKind.rate);
      expect(c.label, 'Rate this Event');
      expect(c.enabled, isTrue);
      expect(c.note, contains('Ratings are open until'));
      expect(cta(e, now: after, feedbackDays: 7).kind, CtaKind.ended);
      expect(cta(e, now: after, booked: true).kind, CtaKind.ended);
      expect(
        cta(
          e,
          now: e.endAt.add(const Duration(days: 8)),
          booked: true,
          feedbackDays: 7,
        ).kind,
        CtaKind.ended,
      );
    });

    test('venue-only booking', () {
      final e = richEvent().copyWith(bookingMode: BookingMode.physical);
      expect(cta(e).kind, CtaKind.venueOnly);
      final off = richEvent().copyWith(onlineBookingEnabled: false);
      expect(cta(off).label, 'Tickets available at venue');
    });

    test('outsider blocked, insider allowed', () {
      final e = richEvent(outsiders: false);
      expect(cta(e, user: 'cs').kind, CtaKind.notOpen);
      expect(cta(e).kind, CtaKind.book);
    });

    test('non-students and suspended users cannot book', () {
      expect(cta(richEvent(), user: null).kind, CtaKind.studentsOnly);
      final c = EventDetailsLogic.cta(
        event: richEvent(),
        user: it.copyWith(isActive: false),
        booking: null,
        stocks: const [],
        now: discoNow,
      );
      expect(c.kind, CtaKind.suspended);
    });
  });

  group('misc', () {
    test('next change = start, then end, then nothing', () {
      final e = richEvent();
      expect(EventDetailsLogic.nextChange(e, null, discoNow), e.startAt);
      final live = e.startAt.add(const Duration(minutes: 1));
      expect(EventDetailsLogic.nextChange(e, null, live), e.endAt);
      expect(EventDetailsLogic.nextChange(e, null, e.endAt), isNull);
      final hold = discoNow.add(const Duration(minutes: 5));
      expect(
        EventDetailsLogic.nextChange(
          e,
          booking(e.id, status: BookingStatus.reserved, reservedUntil: hold),
          discoNow,
        ),
        hold,
      );
    });

    test('rating', () {
      expect(EventDetailsLogic.rating(richEvent()), ('4.8', '(10 reviews)'));
      expect(EventDetailsLogic.rating(disco('x')), isNull);
    });

    test('share text', () {
      final t = EventDetailsLogic.shareText(richEvent());
      expect(t, startsWith('Check out AI for Tomorrow on UniEvent 360'));
      expect(t, contains('IUB Main Auditorium'));
    });

    test('gallery index is clamped', () {
      expect(EventDetailsLogic.galleryIndex('2', 3), 2);
      expect(EventDetailsLogic.galleryIndex('9', 3), 2);
      expect(EventDetailsLogic.galleryIndex('x', 3), 0);
      expect(EventDetailsLogic.galleryIndex('-4', 3), 0);
      expect(EventDetailsLogic.galleryIndex('1', 0), 0);
    });

    test('other events by the same speaker (case/space-insensitive)', () {
      final a = richEvent();
      final b = richEvent(id: 'b');
      final c = disco('c');
      final r = EventDetailsLogic.otherEventsBy('  dr. sana   ALI ', [
        a,
        b,
        c,
      ], excludeId: 'ai');
      expect(r.map((e) => e.id), ['b']);
      expect(EventDetailsLogic.otherEventsBy('', [a], excludeId: 'x'), isEmpty);
    });

    test('speaker chips skip blanks', () {
      expect(EventDetailsLogic.speakerChips(richEvent().speakers[1]), [
        'ML Engineer',
      ]);
    });
  });
}
