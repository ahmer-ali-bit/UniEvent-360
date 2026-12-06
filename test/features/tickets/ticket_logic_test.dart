import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/tickets/logic/ticket_logic.dart';

import '../../helpers/booking_fakes.dart';
import '../../helpers/discovery_fakes.dart';
import '../../helpers/ticket_fakes.dart';

void main() {
  final b = walletBooking();
  final e = bookableEvent().copyWith(refundAllowed: true);
  final t1 = ticketOf(b, 1);

  test('groups by booking, keeps order, sorts seats', () {
    final other = TicketModel(
      ticketId: 'o_1',
      bookingId: 'other',
      bookingCode: 'UE1',
      eventId: 'x',
      eventTitle: 'Other',
      eventStartAt: discoNow,
      holderName: 'A',
      tierId: 'general',
      tierName: 'General',
      createdAt: discoNow,
    );
    final g = TicketLogic.group([ticketOf(b, 2), other, t1]);
    expect(g.map((x) => x.bookingId), ['ai_stu', 'other']);
    expect(g.first.tickets.map((t) => t.seat), [1, 2]);
    expect(g.first.count, 2);
  });

  test('search matches title, venue, tier and booking code', () {
    final g = TicketLogic.group([t1]).first;
    expect(TicketLogic.matches(g, ''), isTrue);
    expect(TicketLogic.matches(g, 'ai for'), isTrue);
    expect(TicketLogic.matches(g, 'auditorium'), isTrue);
    expect(TicketLogic.matches(g, 'ue2510'), isTrue);
    expect(TicketLogic.matches(g, 'football'), isFalse);
  });

  test('badges', () {
    expect(TicketLogic.badge(t1, e, discoNow), TicketBadge.confirmed);
    expect(
      TicketLogic.badge(
        t1,
        e.copyWith(status: EventStatus.postponed),
        discoNow,
      ),
      TicketBadge.postponed,
    );
    expect(
      TicketLogic.badge(
        t1,
        e.copyWith(status: EventStatus.cancelled),
        discoNow,
      ),
      TicketBadge.eventCancelled,
    );
    expect(TicketLogic.badge(t1, e, nov(5, 16)), TicketBadge.live);
    expect(TicketLogic.badge(t1, e, nov(9)), TicketBadge.missed);
    expect(
      TicketLogic.badge(ticketOf(b, 1, status: TicketStatus.used), e, discoNow),
      TicketBadge.used,
    );
    expect(
      TicketLogic.badge(
        ticketOf(b, 1, status: TicketStatus.refunded),
        e,
        discoNow,
      ),
      TicketBadge.refunded,
    );
  });

  test('group badge prefers an active seat', () {
    final g = TicketGroup([ticketOf(b, 1, status: TicketStatus.used), t1]);
    expect(TicketLogic.groupBadge(g, e, discoNow), TicketBadge.confirmed);
  });

  test('display id adds the seat only for multi-seat orders', () {
    expect(TicketLogic.displayId(t1, 1), '#UE2510254789');
    expect(TicketLogic.displayId(ticketOf(b, 2), 2), '#UE2510254789-2');
  });

  group('canCancel', () {
    bool ok((bool, String?) r) => r.$1;

    test('allowed 24 h+ before with refunds on', () {
      expect(ok(TicketLogic.canCancel(t1, b, e, discoNow)), isTrue);
    });

    test('paid ticket needs refundAllowed; free does not', () {
      final off = e.copyWith(refundAllowed: false);
      expect(ok(TicketLogic.canCancel(t1, b, off, discoNow)), isFalse);
      final free = walletBooking(total: 0);
      expect(
        ok(TicketLogic.canCancel(ticketOf(free, 1), free, off, discoNow)),
        isTrue,
      );
    });

    test('a postponed event opens a full-refund window (M22)', () {
      final moved = EventModel.fromMap({
        ...e.copyWith(refundAllowed: false).toMap(),
        'status': 'postponed',
        'refundOptOutUntil': nov(4),
      }, e.id);
      expect(ok(TicketLogic.canCancel(t1, b, moved, discoNow)), isTrue);
      expect(ok(TicketLogic.canCancel(t1, b, moved, nov(4, 11))), isFalse);
    });

    test(
      'closed 1 day before, for live payments, used or cancelled events',
      () {
        final (allowed, why) = TicketLogic.canCancel(t1, b, e, nov(5, 0));
        expect(allowed, isFalse);
        expect(why, 'Cancellation closed 1 day before the event.');
        final live = walletBooking(mode: PaymentMode.live);
        expect(ok(TicketLogic.canCancel(t1, live, e, discoNow)), isFalse);
        expect(
          ok(
            TicketLogic.canCancel(
              ticketOf(b, 1, status: TicketStatus.used),
              b,
              e,
              discoNow,
            ),
          ),
          isFalse,
        );
        expect(
          ok(
            TicketLogic.canCancel(
              t1,
              b,
              e.copyWith(status: EventStatus.cancelled),
              discoNow,
            ),
          ),
          isFalse,
        );
        expect(ok(TicketLogic.canCancel(t1, b, null, discoNow)), isFalse);
      },
    );

    test('walk-in tickets go back at the counter', () {
      final walk = BookingModel.fromMap({
        ...b.toMap(),
        'channel': 'walkIn',
        'paymentMethod': 'cash',
        'paymentMode': 'offline',
      }, b.id);
      final (allowed, why) = TicketLogic.canCancel(t1, walk, e, discoNow);
      expect(allowed, isFalse);
      expect(why, contains('venue counter'));
    });
  });
}
