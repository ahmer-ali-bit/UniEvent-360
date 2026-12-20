import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/event_details_repository.dart';
import 'package:unievent_360/data/repositories/ticket_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/tickets/screens/my_tickets_screen.dart';
import 'package:unievent_360/features/tickets/screens/ticket_detail_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/ticket_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = await seedWallet();
  });

  Future<void> settle(WidgetTester tester, [int steps = 15]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> run(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await settle(tester);
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    String location = RouteNames.studentTickets,
    Size size = phone,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.studentTickets,
          // Pinned clock: the fixtures sit whole days ahead of the real clock,
          // so a real-clock badge would say "Missed" on an "Upcoming" ticket.
          builder: (_, _) => MyTicketsScreen(clock: () => discoNow),
        ),
        GoRoute(
          path: RouteNames.ticketPattern,
          builder: (_, s) => TicketDetailScreen(
            ticketId: s.pathParameters['ticketId'] ?? '',
            clock: () => discoNow,
          ),
        ),
        GoRoute(
          path: RouteNames.studentExplore,
          builder: (_, _) => const Scaffold(body: Text('Explore page')),
        ),
        GoRoute(
          path: RouteNames.waitlist,
          builder: (_, _) => const Scaffold(body: Text('Waitlist page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(student()),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<BookingRepository?>.value(
            value: BookingRepository(firestore: db, clock: () => discoNow),
          ),
          Provider<EventDetailsRepository?>.value(
            value: EventDetailsRepository(firestore: db),
          ),
          Provider<TicketRepository?>.value(
            value: TicketRepository(firestore: db, clock: () => discoNow),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await run(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('phone: wallet card → Ticket Details', (tester) async {
    await pumpApp(tester);
    expect(find.text('My Tickets'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('AI for Tomorrow'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('× 2'), findsOneWidget);
    await tester.tap(find.text('AI for Tomorrow'));
    await run(tester);
    expect(find.text('Ticket Details'), findsOneWidget);
    expect(find.text('#UE2510254789-1'), findsOneWidget);
    expect(find.text('Show this at the gate'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Free cancellation until'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Cancel Ticket'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('cancel: dialog → refunded seat, toast, refund line', (
    tester,
  ) async {
    await pumpApp(tester, location: RouteNames.ticket('order1_1'));
    await tester.scrollUntilVisible(
      find.text('Cancel Ticket'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await settle(tester);
    await tester.tap(find.text('Cancel Ticket'));
    await settle(tester);
    expect(find.text('Cancel this ticket?'), findsOneWidget);
    expect(find.textContaining('full refund of Rs. 500'), findsOneWidget);
    await tester.tap(find.text('Yes, Cancel'));
    await run(tester);
    await run(tester);
    expect(find.text('Ticket cancelled — Rs. 500 refunded'), findsOneWidget);
    expect(find.text('Refund Status: '), findsOneWidget);
    expect(find.text('Cancel Ticket'), findsNothing);
    final t = await tester.runAsync(
      () => db.doc(FirestorePaths.ticket('order1_1')).get(),
    );
    expect(t?.data()?['status'], 'refunded');
    await finish(tester);
  });

  testWidgets('used ticket shows where and when it was used', (tester) async {
    final b = walletBooking();
    final used = ticketOf(
      b,
      2,
      status: TicketStatus.used,
      usedAt: nov(5, 15),
      usedGate: 'Gate 2',
    );
    await db.doc(FirestorePaths.ticket(used.ticketId)).set(used.toMap());
    await pumpApp(tester, location: RouteNames.ticket(used.ticketId));
    expect(find.textContaining('Used on'), findsOneWidget);
    expect(find.textContaining('at Gate 2'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('View Event'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('View Event'), findsOneWidget);
    expect(find.text('Cancel Ticket'), findsNothing);
    await finish(tester);
  });

  testWidgets('empty wallet → Browse Events', (tester) async {
    db = FakeFirebaseFirestore();
    await pumpApp(tester);
    expect(find.text('No tickets yet'), findsOneWidget);
    await tester.tap(find.text('Browse Events'));
    await settle(tester);
    expect(find.text('Explore page'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('search filters cards', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Search tickets'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'football');
    await settle(tester, 5);
    expect(find.text('No matches'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('web: keys 3 / 1 switch tabs', (tester) async {
    await pumpApp(tester, size: web);
    expect(find.text('AI for Tomorrow'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await settle(tester);
    expect(find.text('No cancelled tickets'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await settle(tester);
    expect(find.text('AI for Tomorrow'), findsOneWidget);
    await finish(tester);
  });

  for (final size in [phone, web]) {
    testWidgets('My Waitlist opens from ${size.width.toInt()} px', (t) async {
      await pumpApp(t, size: size);
      await t.tap(
        size == web ? find.text('My Waitlist') : find.byTooltip('My Waitlist'),
      );
      await settle(t);
      expect(find.text('Waitlist page'), findsOneWidget);
      await finish(t);
    });
  }

  for (final size in [small, web]) {
    testWidgets('no overflow at ${size.width.toInt()} px', (tester) async {
      await pumpApp(tester, size: size);
      expect(find.text('AI for Tomorrow'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('AI for Tomorrow'));
      await run(tester);
      if (size == small) {
        await tester.scrollUntilVisible(
          find.text('Cancel Ticket'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
      }
      expect(find.text('Cancel Ticket'), findsOneWidget);
      await finish(tester);
    });
  }
}
