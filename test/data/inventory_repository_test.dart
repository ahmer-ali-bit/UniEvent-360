import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/inventory_repository.dart';
import 'package:unievent_360/features/inventory/logic/inventory_logic.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/inventory_fakes.dart';
import '../helpers/ticket_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late InventoryRepository repo;
  var now = discoNow;
  final event = bookableEvent();

  Future<Map<String, dynamic>> doc(String path) async =>
      (await db.doc(path).get()).data() ?? const {};

  Future<List<Map<String, dynamic>>> notes(String uid) async => [
    for (final d
        in (await db
                .collection(FirestorePaths.notifications)
                .where('userId', isEqualTo: uid)
                .get())
            .docs)
      d.data(),
  ];

  Future<void> use({EventModel? e, BookingModel? booking}) async {
    db = booking == null
        ? await seedBookingDb(event: e ?? event)
        : await seedWallet(event: e, booking: booking);
    if (booking != null) {
      await db
          .doc(FirestorePaths.inventoryTier(event.id, booking.tierId))
          .update({'onlineSold': 2});
    }
    await db.doc(FirestorePaths.eventLiveStats(event.id)).set({
      'walkIns': 0,
      'revenueCash': 0,
      'refundsTotal': 0,
    });
    await db.doc(FirestorePaths.rollNumber('S23BINFT1M01017')).set({
      'uid': 'stu',
    });
    await db.doc(FirestorePaths.user('stu')).set(student().toMap());
    repo = InventoryRepository(firestore: db, clock: () => now);
  }

  setUp(() async {
    now = discoNow;
    await use();
  });

  group('lookup', () {
    test('registered roll → locked account; unknown → null', () async {
      final h = await repo.lookupRoll('S23BINFT1M01017');
      expect(h?.uid, 'stu');
      expect(h?.name, 'Ahmer Ali');
      expect(await repo.lookupRoll('S23BINFT1M01099'), isNull);
    });

    test('staff accounts cannot get student tickets', () async {
      await db.doc(FirestorePaths.user('stu')).update({
        'role': UserRole.organizer.value,
      });
      expect(
        () => repo.lookupRoll('S23BINFT1M01017'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('walk-in', () {
    test('unregistered roll: cash sale, tickets, inventory, stats', () async {
      final (b, tickets) = await repo.issueWalkIn(
        event: event,
        staff: staff,
        holder: rollHolder('S23BINFT1M01099'),
        tierId: 'general',
        quantity: 2,
        pay: WalkInPay.cash,
      );
      expect(b.id, 'ai_rS23BINFT1M01099');
      expect(b.userId, isNull);
      expect(b.total, 1000);
      expect(b.paymentMethod, PaymentMethod.cash);
      expect(tickets, hasLength(2));
      expect(tickets.first.isGuest, isTrue);
      final inv = await doc(FirestorePaths.inventoryTier('ai', 'general'));
      expect(inv['sold'], 2);
      expect(inv['walkInSold'], 2);
      expect(inv['opId'], b.id);
      final live = await doc(FirestorePaths.eventLiveStats('ai'));
      expect(live['walkIns'], 2);
      expect(live['revenueCash'], 1000);
      final saved = await doc(FirestorePaths.booking(b.id));
      expect(saved['status'], 'confirmed');
      expect(saved['issuedBy'], 'org');
      expect(
        (await doc(FirestorePaths.ticket(tickets.last.ticketId)))['status'],
        'active',
      );
    });

    test('linked student: own booking id + notification', () async {
      final (b, _) = await repo.issueWalkIn(
        event: event,
        staff: staff,
        holder: WalkInHolder.fromUser(student()),
        tierId: 'vip',
        quantity: 1,
        pay: WalkInPay.free,
      );
      expect(b.id, 'ai_stu');
      expect(b.total, 0);
      expect(b.paymentMethod, PaymentMethod.free);
      expect((await notes('stu')).single['type'], 'bookingConfirmed');
      final live = await doc(FirestorePaths.eventLiveStats('ai'));
      expect(live['revenueCash'], 0);
    });

    test('outsider price for another department', () async {
      final (b, _) = await repo.issueWalkIn(
        event: event,
        staff: staff,
        holder: rollHolder('S23BCSF1M01001'),
        tierId: 'general',
        quantity: 1,
        pay: WalkInPay.cash,
      );
      expect(b.pricingType, PricingType.outsider);
      expect(b.total, 800);
    });

    test('blocks a second sale, a registered roll typed by hand and '
        'too many seats', () async {
      final h = rollHolder('S23BINFT1M01099');
      await repo.issueWalkIn(
        event: event,
        staff: staff,
        holder: h,
        tierId: 'general',
        quantity: 1,
        pay: WalkInPay.cash,
      );
      Future<void> sell(WalkInHolder h, {int q = 1}) => repo.issueWalkIn(
        event: event,
        staff: staff,
        holder: h,
        tierId: 'general',
        quantity: q,
        pay: WalkInPay.cash,
      );
      await expectLater(
        sell(h),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('already has tickets'),
          ),
        ),
      );
      await expectLater(
        sell(rollHolder('S23BINFT1M01017')),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('app account'),
          ),
        ),
      );
      await expectLater(
        sell(rollHolder('S23BINFT1M01055'), q: 6),
        throwsA(isA<AppException>()),
      );
    });

    test('closed events and sold-out tiers', () async {
      await use(e: event.copyWith(bookingMode: BookingMode.online));
      await expectLater(
        repo.issueWalkIn(
          event: event,
          staff: staff,
          holder: rollHolder('S23BINFT1M01099'),
          tierId: 'general',
          quantity: 1,
          pay: WalkInPay.cash,
        ),
        throwsA(isA<AppException>()),
      );
      await use();
      await db.doc(FirestorePaths.inventoryTier('ai', 'vip')).update({
        'sold': 20,
      });
      await expectLater(
        repo.issueWalkIn(
          event: event,
          staff: staff,
          holder: rollHolder('S23BINFT1M01099'),
          tierId: 'vip',
          quantity: 1,
          pay: WalkInPay.cash,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'VIP is sold out.',
          ),
        ),
      );
    });
  });

  group('refund / cancel', () {
    setUp(() => use(booking: walletBooking()));

    test('full refund: tickets, seats, counter, stats, audit, note', () async {
      final to = await repo.close(
        bookingId: 'ai_stu',
        staff: staff,
        amount: 1000,
        reason: RefundReason.eventIssue.label,
        note: '  Stage issue ',
      );
      expect(to, BookingStatus.refunded);
      final b = await doc(FirestorePaths.booking('ai_stu'));
      expect(b['status'], 'refunded');
      expect(b['refund']['amount'], 1000);
      expect(b['refund']['note'], 'Stage issue');
      expect(b['refund']['processedBy'], 'org');
      expect(
        (await doc(FirestorePaths.ticket('order1_1')))['status'],
        'refunded',
      );
      final inv = await doc(FirestorePaths.inventoryTier('ai', 'general'));
      expect(inv['sold'], 0);
      expect(inv['onlineSold'], 0);
      expect(
        (await doc(FirestorePaths.event('ai')))['counters']['bookings'],
        0,
      );
      expect(
        (await doc(FirestorePaths.eventLiveStats('ai')))['refundsTotal'],
        1000,
      );
      final audit = await db.collection(FirestorePaths.auditLogs).get();
      expect(audit.docs.single.data()['action'], 'refundProcessed');
      expect((await notes('stu')).single['type'], 'refundProcessed');
    });

    test('amount 0 = cancel, partial keeps the max', () async {
      await expectLater(
        repo.close(
          bookingId: 'ai_stu',
          staff: staff,
          amount: 1001,
          reason: 'x',
        ),
        throwsA(isA<AppException>()),
      );
      final to = await repo.close(
        bookingId: 'ai_stu',
        staff: staff,
        amount: 0,
        reason: 'Cancelled by the organizer',
      );
      expect(to, BookingStatus.cancelled);
      expect(
        (await doc(FirestorePaths.ticket('order1_2')))['status'],
        'cancelled',
      );
      expect((await notes('stu')).single['type'], 'bookingCancelled');
      expect(
        (await doc(FirestorePaths.eventLiveStats('ai')))['refundsTotal'],
        0,
      );
    });

    test('scanned tickets block the refund', () async {
      await db.doc(FirestorePaths.ticket('order1_1')).update({
        'status': TicketStatus.used.value,
      });
      await expectLater(
        repo.close(bookingId: 'ai_stu', staff: staff, amount: 500, reason: 'x'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('scanned'),
          ),
        ),
      );
    });

    test('walk-in refund moves walk-in seats back', () async {
      await use();
      final (b, _) = await repo.issueWalkIn(
        event: event,
        staff: staff,
        holder: rollHolder('S23BINFT1M01099'),
        tierId: 'general',
        quantity: 3,
        pay: WalkInPay.cash,
      );
      await repo.close(
        bookingId: b.id,
        staff: staff,
        amount: 1500,
        reason: 'x',
      );
      final inv = await doc(FirestorePaths.inventoryTier('ai', 'general'));
      expect(inv['sold'], 0);
      expect(inv['walkInSold'], 0);
    });
  });

  group('lists', () {
    Future<void> seedList() async {
      await use();
      for (final (i, roll) in ['S23BINFT1M01091', 'S23BINFT1M01092'].indexed) {
        now = discoNow.add(Duration(minutes: i));
        await repo.issueWalkIn(
          event: event,
          staff: staff,
          holder: rollHolder(roll),
          tierId: 'general',
          quantity: 1,
          pay: WalkInPay.cash,
        );
      }
      await db
          .doc(FirestorePaths.booking('ai_stu'))
          .set(walletBooking().toMap());
      // fake_cloud_firestore cannot sum() a missing field (Firestore skips it).
      for (final d
          in (await db.collection(FirestorePaths.bookings).get()).docs) {
        await d.reference.update({
          'refund': {'amount': 0},
        });
      }
    }

    test('filters, newest first, summary and refunds', () async {
      await seedList();
      final all = await repo.fetchBookings(
        event: event,
        filter: BookingFilter.all,
      );
      expect(all.items, hasLength(3));
      final walk = await repo.fetchBookings(
        event: event,
        filter: BookingFilter.walkIn,
      );
      expect(walk.items.map((b) => b.holderRoll), [
        'S23BINFT1M01092',
        'S23BINFT1M01091',
      ]);
      final s = await repo.summary(event, BookingFilter.all);
      expect(s.count, 3);
      expect(s.amount, 2000);
      await repo.close(
        bookingId: 'ai_rS23BINFT1M01091',
        staff: staff,
        amount: 500,
        reason: 'x',
      );
      final r = await repo.summary(event, BookingFilter.refunded);
      expect(r.count, 1);
      expect(r.amount, 500);
      expect(
        (await repo.fetchBookings(
          event: event,
          filter: BookingFilter.online,
        )).items.single.id,
        'ai_stu',
      );
    });

    test('tickets, booking, counts and the online switch', () async {
      await use(booking: walletBooking());
      final b = (await repo.fetchBooking('ai_stu'))!;
      expect(await repo.fetchTickets(b), hasLength(2));
      expect(await repo.fetchBooking('nope'), isNull);
      await db.doc(FirestorePaths.waitlistEntry('ai', 'w1')).set({
        'status': 'waiting',
      });
      expect(await repo.waitlistCount('ai'), 1);
      await db.doc(FirestorePaths.booking('p1')).set({
        ...walletBooking().toMap(),
        'status': 'pending',
      });
      expect(await repo.toVerifyCount('org'), 1);
      await repo.setOnlineBooking('ai', false);
      final e = await repo.watchEvent('ai').first;
      expect(e?.onlineBookingEnabled, isFalse);
      expect(await repo.watchInventory('ai').first, hasLength(2));
    });

    test('resend only for app accounts', () async {
      await use(booking: walletBooking());
      final b = (await repo.fetchBooking('ai_stu'))!;
      await repo.resendTicket(b, staff);
      expect((await notes('stu')).single['route'], contains('order1_1'));
      final guest = BookingModel.fromMap({
        ...b.toMap(),
        'userId': null,
      }, 'ai_r1');
      expect(
        () => repo.resendTicket(guest, staff),
        throwsA(isA<AppException>()),
      );
    });
  });
}
