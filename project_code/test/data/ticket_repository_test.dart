import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/ticket_repository.dart';
import 'package:unievent_360/features/tickets/logic/ticket_logic.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/ticket_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TicketRepository repo;
  var now = discoNow;

  Future<Map<String, dynamic>> doc(String path) async =>
      (await db.doc(path).get()).data() ?? const {};

  Future<void> use({List<TicketStatus>? seats, bool refunds = true}) async {
    db = await seedWallet(
      event: bookableEvent().copyWith(refundAllowed: refunds),
      seats: seats ?? const [TicketStatus.active, TicketStatus.active],
    );
    repo = TicketRepository(firestore: db, clock: () => now);
  }

  setUp(() async {
    now = discoNow;
    await use();
  });

  group('tabs', () {
    test('upcoming holds active + used seats before the event', () async {
      await use(seats: const [TicketStatus.active, TicketStatus.used]);
      final page = await repo.fetchTickets('stu', TicketTab.upcoming);
      expect(page.items.map((t) => t.seat), [1, 2]);
      expect((await repo.fetchTickets('stu', TicketTab.past)).items, isEmpty);
    });

    test('moves to Past 12 h after the start', () async {
      now = nov(6, 4);
      expect(
        (await repo.fetchTickets('stu', TicketTab.past)).items,
        hasLength(2),
      );
      expect(
        (await repo.fetchTickets('stu', TicketTab.upcoming)).items,
        isEmpty,
      );
    });

    test('cancelled tab + counts + only own tickets', () async {
      await use(seats: const [TicketStatus.refunded, TicketStatus.active]);
      final gone = await repo.fetchTickets('stu', TicketTab.cancelled);
      expect(gone.items.single.status, TicketStatus.refunded);
      expect(await repo.counts('stu'), {
        TicketTab.upcoming: 1,
        TicketTab.past: 0,
        TicketTab.cancelled: 1,
      });
      expect(
        (await repo.fetchTickets('other', TicketTab.upcoming)).items,
        isEmpty,
      );
    });

    test('open orders: reserved + pending only', () async {
      await db
          .doc(FirestorePaths.booking('x_stu'))
          .set(
            paidBooking(status: BookingStatus.pending).toMap()
              ..['eventId'] = 'x',
          );
      final list = await repo.watchOpenOrders('stu').first;
      expect(list.map((b) => b.id), ['x_stu']);
    });
  });

  group('cancelTicket', () {
    test('paid seat: refunded, seat back, counter −1, stats, notice', () async {
      final refund = await repo.cancelTicket('order1_1', uid: 'stu');
      expect(refund, 500);
      expect(
        (await doc(FirestorePaths.ticket('order1_1')))['status'],
        'refunded',
      );
      final b = await doc(FirestorePaths.booking('ai_stu'));
      expect(b['status'], 'confirmed');
      expect(b['cancelledSeats'], 1);
      expect(b['lastCancelledTicketId'], 'order1_1');
      expect((b['refund'] as Map)['amount'], 500);
      expect((b['refund'] as Map)['reason'], 'User cancelled');
      final inv = await doc(FirestorePaths.inventoryTier('ai', 'general'));
      expect(inv['sold'], 1);
      expect(inv['opId'], 'order1_1');
      final e = await doc(FirestorePaths.event('ai'));
      expect((e['counters'] as Map)['bookings'], 1);
      expect((await doc(FirestorePaths.statsGlobal))['refundsTotal'], 500);
      final n = await db.collection(FirestorePaths.notifications).get();
      expect(n.docs.single.data()['route'], '/ticket/order1_1');
    });

    test('last seat closes the booking as refunded', () async {
      await repo.cancelTicket('order1_1', uid: 'stu');
      await repo.cancelTicket('order1_2', uid: 'stu');
      final b = await doc(FirestorePaths.booking('ai_stu'));
      expect(b['status'], 'refunded');
      expect((b['refund'] as Map)['amount'], 1000);
    });

    test('free seat: cancelled, no refund notice', () async {
      db = await seedWallet(
        event: bookableEvent(free: true),
        booking: walletBooking(total: 0),
      );
      repo = TicketRepository(firestore: db, clock: () => now);
      expect(await repo.cancelTicket('order1_1', uid: 'stu'), 0);
      expect(
        (await doc(FirestorePaths.ticket('order1_1')))['status'],
        'cancelled',
      );
      await repo.cancelTicket('order1_2', uid: 'stu');
      expect(
        (await doc(FirestorePaths.booking('ai_stu')))['status'],
        'cancelled',
      );
      expect(
        (await db.collection(FirestorePaths.notifications).get()).docs,
        isEmpty,
      );
    });

    test('denied: refunds off, inside 24 h, not owner, already used', () async {
      await use(refunds: false);
      await expectLater(
        () => repo.cancelTicket('order1_1', uid: 'stu'),
        throwsA(isA<AppException>()),
      );
      await use();
      now = nov(5, 0);
      await expectLater(
        () => repo.cancelTicket('order1_1', uid: 'stu'),
        throwsA(isA<AppException>()),
      );
      now = discoNow;
      await expectLater(
        () => repo.cancelTicket('order1_1', uid: 'other'),
        throwsA(isA<AppException>()),
      );
      await use(seats: const [TicketStatus.used]);
      await expectLater(
        () => repo.cancelTicket('order1_1', uid: 'stu'),
        throwsA(isA<AppException>()),
      );
    });
  });
}
