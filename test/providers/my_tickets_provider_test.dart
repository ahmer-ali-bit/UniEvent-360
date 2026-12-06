import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/event_details_repository.dart';
import 'package:unievent_360/data/repositories/ticket_repository.dart';
import 'package:unievent_360/features/tickets/logic/ticket_logic.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/booking_view_provider.dart';
import 'package:unievent_360/providers/my_tickets_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/ticket_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TicketRepository repo;

  AuthProvider auth() => FakeAuth()..signIn(student());

  Future<MyTicketsProvider> started({TicketRepository? r}) async {
    final p = MyTicketsProvider(auth: auth(), repo: r, clock: () => discoNow)
      ..start();
    await pumpEventQueue();
    addTearDown(p.dispose);
    return p;
  }

  setUp(() async {
    db = await seedWallet();
    repo = TicketRepository(firestore: db, clock: () => discoNow);
  });

  test('loads Upcoming grouped by booking + counts + events', () async {
    final p = await started(r: repo);
    expect(p.loading, isFalse);
    expect(p.groups.single.count, 2);
    expect(p.countOf(TicketTab.upcoming), 2);
    expect(p.countOf(TicketTab.cancelled), 0);
    expect(p.eventOf('ai')?.refundAllowed, isTrue);
    expect(p.hasMore, isFalse);
  });

  test('tabs load lazily and search filters', () async {
    final p = await started(r: repo);
    p.setTab(TicketTab.cancelled);
    await pumpEventQueue();
    expect(p.tab, TicketTab.cancelled);
    expect(p.groups, isEmpty);
    p
      ..setTab(TicketTab.upcoming)
      ..search('zzz');
    expect(p.groups, isEmpty);
    p.search('auditorium');
    expect(p.groups, hasLength(1));
  });

  test('open orders: pending + running holds only', () async {
    await db
        .doc(FirestorePaths.booking('x_stu'))
        .set(paidBooking(status: BookingStatus.pending).toMap());
    await db
        .doc(FirestorePaths.booking('y_stu'))
        .set(
          paidBooking(
            reservedUntil: discoNow.subtract(const Duration(minutes: 1)),
          ).toMap(),
        );
    final p = await started(r: repo);
    expect(p.orders.map((b) => b.status), [BookingStatus.pending]);
  });

  test('no Firebase: empty wallet, never loading', () async {
    final p = await started();
    expect(p.loading, isFalse);
    expect(p.groups, isEmpty);
    expect(p.hasMore, isFalse);
  });

  group('BookingViewProvider (Ticket Details)', () {
    BookingViewProvider view() {
      final v = BookingViewProvider(
        bookings: BookingRepository(firestore: db, clock: () => discoNow),
        details: EventDetailsRepository(firestore: db),
        ticketId: 'order1_1',
        wallet: repo,
        clock: () => discoNow,
      );
      addTearDown(v.dispose);
      return v;
    }

    test('cancel refunds one seat and streams the change', () async {
      final v = view();
      await v.start();
      await pumpEventQueue();
      final t = v.tickets.first;
      expect(v.cancelState(t).$1, isTrue);
      expect(await v.cancel(t), 500);
      await pumpEventQueue();
      expect(v.tickets.first.status, TicketStatus.refunded);
      expect(v.booking?.refund?.amount, 500);
      expect(v.isCancelling(t), isFalse);
    });

    test('a fully refunded order still shows its tickets', () async {
      db = await seedWallet(
        booking: walletBooking().copyWith(
          status: BookingStatus.refunded,
          refund: RefundInfo(
            amount: 1000,
            reason: 'User cancelled',
            processedBy: 'stu',
            processedAt: discoNow,
          ),
        ),
        seats: const [TicketStatus.refunded, TicketStatus.refunded],
      );
      repo = TicketRepository(firestore: db, clock: () => discoNow);
      final v = view();
      await v.start();
      await pumpEventQueue();
      expect(v.ticketsReady, isTrue);
      expect(v.tickets, hasLength(2));
      expect(v.cancelState(v.tickets.first).$1, isFalse);
    });
  });
}
