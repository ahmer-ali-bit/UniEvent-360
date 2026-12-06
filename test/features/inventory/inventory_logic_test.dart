import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/features/inventory/logic/inventory_logic.dart';

import '../../helpers/booking_fakes.dart';
import '../../helpers/discovery_fakes.dart';
import '../../helpers/event_details_fakes.dart';
import '../../helpers/inventory_fakes.dart';
import '../../helpers/ticket_fakes.dart';

void main() {
  final e = bookableEvent();

  group('holder', () {
    test('linked account keeps uid + department', () {
      final h = WalkInHolder.fromUser(student());
      expect(h.registered, isTrue);
      expect(h.roll, 'S23BINFT1M01017');
      expect(h.departmentCode, 'IT');
      expect(InventoryLogic.walkInBookingId('ai', h), 'ai_stu');
    });

    test('roll only: department from the program, id by roll', () {
      final h = rollHolder('s23binft1m01099');
      expect(h.registered, isFalse);
      expect(h.departmentCode, 'IT');
      expect(h.facultyCode, isNotNull);
      expect(h.departmentName, contains('Information Technology'));
      expect(InventoryLogic.walkInBookingId('ai', h), 'ai_rS23BINFT1M01099');
    });

    test('unknown program → no department', () {
      final h = rollHolder('S23BZZZZ1M01001');
      expect(h.departmentCode, isNull);
      expect(h.departmentName, isNull);
    });

    test('name rules', () {
      expect(InventoryLogic.holderName('  Al '), isNotNull);
      expect(InventoryLogic.holderName('Ali Raza'), isNull);
      expect(InventoryLogic.holderName('x' * 61), 'Name is too long');
    });
  });

  group('walk-in rules', () {
    test('open only for approved / postponed venue events before the end', () {
      expect(InventoryLogic.canIssue(e, discoNow).$1, isTrue);
      expect(
        InventoryLogic.canIssue(
          e.copyWith(bookingMode: BookingMode.online),
          discoNow,
        ).$2,
        contains('online only'),
      );
      expect(
        InventoryLogic.canIssue(
          e.copyWith(status: EventStatus.pending),
          discoNow,
        ).$1,
        isFalse,
      );
      expect(
        InventoryLogic.canIssue(e, e.endAt.add(const Duration(minutes: 1))).$2,
        'This event has ended.',
      );
    });

    test('department event: own department = student price', () {
      final it = rollHolder('S23BINFT1M01099');
      final cs = rollHolder('S23BCSF1M01001');
      expect(InventoryLogic.pricingFor(e, it), PricingType.student);
      expect(InventoryLogic.pricingFor(e, cs), PricingType.outsider);
      final tier = e.tiers['general']!;
      expect(
        InventoryLogic.unitPrice(e, tier, PricingType.outsider, free: false),
        800,
      );
      expect(
        InventoryLogic.unitPrice(e, tier, PricingType.outsider, free: true),
        0,
      );
    });

    test('faculty + university levels', () {
      final cs = rollHolder('S23BCSF1M01001');
      final math = rollHolder('S23BMATH1M01001');
      final faculty = richEvent(level: EventLevel.faculty);
      expect(InventoryLogic.pricingFor(faculty, cs), PricingType.student);
      expect(InventoryLogic.pricingFor(faculty, math), PricingType.outsider);
      final uni = richEvent(level: EventLevel.university);
      expect(InventoryLogic.pricingFor(uni, math), PricingType.student);
    });

    test('outsiders blocked when the event is closed to them', () {
      final closed = richEvent(outsiders: false);
      final cs = rollHolder('S23BCSF1M01001');
      final (ok, why) = InventoryLogic.canAttend(closed, cs);
      expect(ok, isFalse);
      expect(why, contains('department'));
      expect(
        InventoryLogic.canAttend(closed, rollHolder('S23BINFT1M01099')).$1,
        isTrue,
      );
      expect(InventoryLogic.canAttend(e, cs).$1, isTrue);
    });

    test('max quantity = seats left, setting and 10', () {
      const inv = InventoryModel(
        tierId: 'general',
        name: 'General',
        capacity: 100,
        sold: 97,
      );
      expect(InventoryLogic.maxQuantity(inv, 5), 3);
      expect(InventoryLogic.maxQuantity(null, 5), 0);
      const big = InventoryModel(tierId: 'g', name: 'G', capacity: 100);
      expect(InventoryLogic.maxQuantity(big, 20), 10);
    });
  });

  group('refund rules', () {
    final b = walletBooking();
    final tickets = [ticketOf(b, 1), ticketOf(b, 2)];

    test('max = paid minus earlier refunds', () {
      expect(InventoryLogic.maxRefund(b), 1000);
      final partly = b.copyWith(
        refund: RefundInfo(
          amount: 500,
          reason: 'User cancelled',
          processedBy: 'stu',
          processedAt: discoNow,
        ),
      );
      expect(InventoryLogic.maxRefund(partly), 500);
    });

    test('only confirmed, unscanned, before the end', () {
      expect(InventoryLogic.canRefund(b, e, tickets, discoNow).$1, isTrue);
      expect(
        InventoryLogic.canRefund(
          b.copyWith(status: BookingStatus.refunded),
          e,
          tickets,
          discoNow,
        ).$1,
        isFalse,
      );
      expect(InventoryLogic.canRefund(b, null, tickets, discoNow).$1, isFalse);
      expect(
        InventoryLogic.canRefund(b, e, [
          ticketOf(b, 1, status: TicketStatus.used),
        ], discoNow).$2,
        contains('scanned'),
      );
      final after = e.endAt.add(const Duration(hours: 1));
      expect(
        InventoryLogic.canRefund(b, e, tickets, after).$2,
        contains('ended'),
      );
      expect(
        InventoryLogic.canRefund(
          b,
          e.copyWith(status: EventStatus.cancelled),
          tickets,
          after,
        ).$1,
        isTrue,
      );
    });

    test('no active seats left', () {
      final gone = walkInBooking(cancelled: 2);
      expect(
        InventoryLogic.canRefund(gone, e, const [], discoNow).$2,
        'No active tickets left.',
      );
    });

    test('amount validation', () {
      expect(InventoryLogic.refundAmount('', 500), 'Enter the amount');
      expect(InventoryLogic.refundAmount('0', 500), 'Enter the amount');
      expect(
        InventoryLogic.refundAmount('600', 500),
        'Max refundable is Rs. 500',
      );
      expect(InventoryLogic.refundAmount('Rs. 500', 500), isNull);
    });

    test('notice follows the payment mode', () {
      expect(InventoryLogic.refundNotice(walkInBooking()), contains('cash'));
      expect(InventoryLogic.refundNotice(b), contains('Sandbox'));
      expect(
        InventoryLogic.refundNotice(walletBooking(mode: PaymentMode.live)),
        contains('account'),
      );
    });
  });

  group('lists', () {
    test('filters map to channel + statuses', () {
      expect(BookingFilter.walkIn.channel, BookingChannel.walkIn);
      expect(BookingFilter.all.channel, isNull);
      expect(BookingFilter.refunded.statuses, [BookingStatus.refunded]);
      expect(
        BookingFilter.all.statuses,
        isNot(contains(BookingStatus.reserved)),
      );
      expect(BookingFilter.cancelled.showsRefunds, isTrue);
      expect(BookingFilter.online.showsRefunds, isFalse);
    });

    test('search by name, roll or code', () {
      final b = walletBooking();
      expect(InventoryLogic.matches(b, ''), isTrue);
      expect(InventoryLogic.matches(b, 'ahmer'), isTrue);
      expect(InventoryLogic.matches(b, b.bookingCode.toLowerCase()), isTrue);
      expect(InventoryLogic.matches(b, 'zainab'), isFalse);
    });

    test('channel label', () {
      expect(InventoryLogic.channelLabel(walkInBooking()), 'Cash');
      expect(InventoryLogic.channelLabel(walletBooking()), 'Online');
    });

    test('totals + percent', () {
      const inv = [
        InventoryModel(tierId: 'a', name: 'A', capacity: 15, sold: 15),
        InventoryModel(
          tierId: 'b',
          name: 'B',
          capacity: 50,
          sold: 32,
          heldForWaitlist: 2,
        ),
      ];
      expect(InventoryLogic.capacity(inv), 65);
      expect(InventoryLogic.sold(inv), 47);
      expect(InventoryLogic.available(inv), 16);
      expect(InventoryLogic.held(inv), 2);
      expect(InventoryLogic.ratio(inv), closeTo(47 / 65, 0.001));
      expect(InventoryLogic.ratio(const []), 0);
      expect(InventoryLogic.percent(32, 50), 64);
      expect(InventoryLogic.percent(1, 0), 0);
    });
  });
}
