import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/inventory_repository.dart';
import 'package:unievent_360/features/inventory/logic/inventory_logic.dart';
import 'package:unievent_360/providers/event_bookings_provider.dart';
import 'package:unievent_360/providers/inventory_provider.dart';
import 'package:unievent_360/providers/refund_provider.dart';
import 'package:unievent_360/providers/walk_in_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/inventory_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/ticket_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late InventoryRepository repo;
  final event = bookableEvent();

  Future<void> idle([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  setUp(() async {
    db = await seedWallet(event: event);
    await db.doc(FirestorePaths.inventoryTier('ai', 'general')).update({
      'onlineSold': 2,
    });
    await db.doc(FirestorePaths.rollNumber('S23BINFT1M01017')).set({
      'uid': 'stu',
    });
    await db.doc(FirestorePaths.user('stu')).set(student().toMap());
    repo = InventoryRepository(firestore: db, clock: () => discoNow);
  });

  group('InventoryProvider', () {
    InventoryProvider make({String? eventId, String uid = 'org'}) {
      final p = InventoryProvider(
        auth: FakeAuth()
          ..signIn(
            student(
              uid: uid,
            ).copyWith(name: 'CS Society', role: UserRole.organizer),
          ),
        repository: repo,
        events: EventRepository(firestore: db),
        eventId: eventId,
        clock: () => discoNow,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('tab: live events, totals and counts', () async {
      final p = make();
      await p.start();
      await idle();
      expect(p.isTab, isTrue);
      expect(p.events.map((e) => e.id), ['ai']);
      expect(p.event?.id, 'ai');
      expect(p.capacity, 120);
      expect(p.sold, 2);
      expect(p.available, 118);
      expect(p.tiers.map((t) => t.tierId), ['general', 'vip']);
      expect(p.waitlist, 0);
      expect(p.toVerify, 0);
      expect(p.walkIn.$1, isTrue);
      expect(p.loading, isFalse);
    });

    test('fixed event + online switch; demo users are unavailable', () async {
      final p = make(eventId: 'ai');
      await p.start();
      await idle();
      expect(p.isTab, isFalse);
      expect(p.toVerify, isNull);
      await p.setOnline(false);
      await idle();
      expect(p.event?.onlineBookingEnabled, isFalse);
      final demo = make(uid: 'demo-org');
      await demo.start();
      expect(demo.isAvailable, isFalse);
      expect(demo.loading, isFalse);
    });

    test('no live events → empty', () async {
      final p = make(uid: 'other');
      await p.start();
      expect(p.isEmpty, isTrue);
    });
  });

  group('EventBookingsProvider', () {
    EventBookingsProvider make() {
      final p = EventBookingsProvider(
        auth: FakeAuth()..signIn(staff),
        repository: repo,
        eventId: 'ai',
      );
      addTearDown(p.dispose);
      return p;
    }

    test('loads, filters, searches and cancels', () async {
      final p = make();
      await p.start();
      expect(p.loaded, isTrue);
      expect(p.items.single.id, 'ai_stu');
      p.setQuery('nobody');
      expect(p.items, isEmpty);
      p.setQuery('ahmer');
      expect(p.items, hasLength(1));
      expect(p.canRefund(p.items.single), isTrue);
      expect(await p.tickets(p.items.single), hasLength(2));
      await p.setFilter(BookingFilter.walkIn);
      expect(p.items, isEmpty);
      await p.setFilter(BookingFilter.all);
      await p.cancel(p.items.single, 'Cancelled by the organizer');
      expect(p.items.single.status, BookingStatus.cancelled);
      expect(p.canRefund(p.items.single), isFalse);
      expect(p.isBusy('ai_stu'), isFalse);
    });
  });

  group('WalkInProvider', () {
    WalkInProvider make() {
      final p = WalkInProvider(
        auth: FakeAuth()..signIn(staff),
        repository: repo,
        eventId: 'ai',
        lookupDelay: Duration.zero,
        clock: () => discoNow,
      );
      addTearDown(p.dispose);
      p.start();
      return p;
    }

    test('roll states: invalid, linked, unregistered', () async {
      final p = make();
      await idle();
      expect(p.tierId, 'general');
      p.setRoll('S23BINFT1M0');
      expect(p.rollState, RollState.invalid);
      expect(p.rollError, isNull);
      p.setRoll('S23BINFT1M0101X');
      expect(p.rollError, 'Not a valid IUB roll number');
      p.setRoll('s23binft1m01017');
      expect(p.rollState, RollState.looking);
      await idle();
      expect(p.rollState, RollState.linked);
      expect(p.name, 'Ahmer Ali');
      expect(p.holder?.uid, 'stu');
      p.setRoll('S23BINFT1M01099');
      await idle();
      expect(p.rollState, RollState.unregistered);
      expect(p.holder, isNull);
      p.setName('Hina Fatima');
      expect(p.holder?.departmentCode, 'IT');
    });

    test('price, cash confirm and issue → reset', () async {
      final p = make();
      await idle();
      p.setRoll('S23BCSF1M01001');
      await idle();
      p.setName('Usman Ali');
      expect(p.pricingType, PricingType.outsider);
      p.setQuantity(2);
      expect(p.total, 1600);
      expect(p.canIssue, isFalse);
      p.setCashConfirmed(true);
      expect(p.canIssue, isTrue);
      p.setPay(WalkInPay.free);
      expect(p.total, 0);
      expect(p.priceIsZero, isFalse);
      p.setPay(WalkInPay.account);
      await p.issue();
      expect(p.result?.$2, hasLength(2));
      expect(p.result?.$1.paymentMethod, PaymentMethod.bank);
      expect(p.history.first.id, p.result?.$1.id);
      await idle();
      expect(p.inventoryOf('general')?.walkInSold, 2);
      p.reset();
      expect(p.result, isNull);
      expect(p.rollState, RollState.empty);
      expect(p.quantity, 1);
      expect(p.cashConfirmed, isFalse);
    });

    test('tier switch clamps the quantity; errors surface', () async {
      final p = make();
      await idle();
      await db.doc(FirestorePaths.inventoryTier('ai', 'vip')).update({
        'sold': 19,
      });
      await idle();
      p.setQuantity(4);
      p.setTier('vip');
      expect(p.quantity, 1);
      expect(p.maxQuantity, 1);
      p.setRoll('S23BINFT1M01017');
      await idle();
      p.setCashConfirmed(true);
      expect(p.canIssue, isTrue);
      await expectLater(p.issue(), throwsA(isA<AppException>()));
      expect(p.issuing, isFalse);
    });
  });

  group('RefundProvider', () {
    RefundProvider make([String id = 'ai_stu']) {
      final p = RefundProvider(
        auth: FakeAuth()..signIn(staff),
        repository: repo,
        bookingId: id,
        clock: () => discoNow,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('loads the booking, refunds part of it', () async {
      final p = make();
      await p.load();
      expect(p.booking?.id, 'ai_stu');
      expect(p.event?.id, 'ai');
      expect(p.tickets, hasLength(2));
      expect(p.max, 1000);
      expect(p.allowed.$1, isTrue);
      final to = await p.submit(
        amount: 400,
        reason: RefundReason.changeOfPlans,
        note: 'Sorry',
      );
      expect(to, BookingStatus.refunded);
      final saved = await repo.fetchBooking('ai_stu');
      expect(saved?.refund?.reason, 'Change of Plans');
      expect(saved?.refundedAmount, 400);
    });

    test('missing booking', () async {
      final p = make('nope');
      await p.load();
      expect(p.booking, isNull);
      expect(p.allowed.$2, 'Booking not found.');
    });
  });
}
