import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/inventory_repository.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';
import 'package:unievent_360/features/inventory/screens/event_bookings_screen.dart';
import 'package:unievent_360/features/inventory/screens/inventory_screen.dart';
import 'package:unievent_360/features/inventory/screens/refund_screen.dart';
import 'package:unievent_360/features/inventory/screens/walk_in_screen.dart';
import 'package:unievent_360/features/inventory/widgets/inventory_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/inventory_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/ticket_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  late FakeFirebaseFirestore db;
  final soon = DateTime.now().add(const Duration(days: 30));
  final event = bookableEvent().copyWith(
    startAt: soon,
    endAt: soon.add(const Duration(hours: 3)),
  );

  setUp(() async {
    db = await seedWallet(event: event);
    await db.doc(FirestorePaths.inventoryTier('ai', 'general')).update({
      'onlineSold': 2,
    });
    await db.doc(FirestorePaths.rollNumber('S23BINFT1M01017')).set({
      'uid': 'stu',
    });
    await db.doc(FirestorePaths.user('stu')).set(student().toMap());
    // fake_cloud_firestore cannot sum() a missing field.
    await db.doc(FirestorePaths.booking('ai_stu')).update({
      'refund': {'amount': 0},
    });
  });

  Future<void> settle(WidgetTester tester, [int steps = 15]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> run(WidgetTester tester, [int steps = 15]) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await settle(tester, steps);
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    required String location,
    Size size = phone,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = FakeAuth()..signIn(staff);
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    String id(GoRouterState s) => s.pathParameters['id'] ?? '';
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.organizerBookings,
          builder: (_, _) => const InventoryScreen(),
        ),
        GoRoute(
          path: RouteNames.organizerInventoryPattern,
          builder: (_, s) => InventoryScreen(eventId: id(s)),
        ),
        GoRoute(
          path: RouteNames.organizerEventBookingsPattern,
          builder: (_, s) => EventBookingsScreen(eventId: id(s)),
        ),
        GoRoute(
          path: RouteNames.organizerWalkInPattern,
          builder: (_, s) => WalkInScreen(eventId: id(s)),
        ),
        GoRoute(
          path: RouteNames.organizerRefundPattern,
          builder: (_, s) =>
              RefundScreen(bookingId: s.pathParameters['bookingId'] ?? ''),
        ),
        GoRoute(
          path: RouteNames.organizerPayments,
          builder: (_, _) => stub('Payments page'),
        ),
      ],
    );
    addTearDown(router.dispose);
    final settingsRepo = SettingsRepository(
      firestore: db,
      audit: AuditRepository(firestore: db),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider<EventRepository>.value(
            value: EventRepository(firestore: db),
          ),
          Provider<InventoryRepository?>.value(
            value: InventoryRepository(firestore: db),
          ),
          ChangeNotifierProvider<SettingsProvider>(
            create: (_) => FakeSettings(settingsRepo),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await run(tester);
    await run(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await settle(tester, 3);
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  group('Inventory', () {
    testWidgets('tab: totals, tiers, online switch', (tester) async {
      await pumpApp(tester, location: RouteNames.organizerBookings);
      expect(find.text('AI for Tomorrow'), findsOneWidget);
      expect(find.text('Tier Breakdown'), findsOneWidget);
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Online: 2'), findsOneWidget);
      expect(find.text('Verify payments (0)'), findsOneWidget);
      await tester.ensureVisible(find.byType(Switch));
      await settle(tester, 3);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      expect(find.text('Pause online booking?'), findsOneWidget);
      await tester.tap(find.text('Pause').last);
      await run(tester);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.event('ai')).get(),
      );
      expect(saved?.data()?['onlineBookingEnabled'], isFalse);
      expect(find.text('Paused — walk-in sales only'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('quick action opens All Bookings', (tester) async {
      await pumpApp(tester, location: RouteNames.organizerBookings);
      await tapText(tester, 'View All Bookings');
      await run(tester);
      await run(tester);
      expect(find.text('Ahmer Ali'), findsOneWidget);
      expect(find.text('Walk-in'), findsWidgets);
      await finish(tester);
    });

    testWidgets('small phone + web: no overflow', (tester) async {
      await pumpApp(
        tester,
        location: RouteNames.organizerBookings,
        size: small,
      );
      expect(find.byType(TierInventoryCard), findsWidgets);
      await finish(tester);
      await pumpApp(
        tester,
        location: RouteNames.organizerInventory('ai'),
        size: web,
      );
      expect(find.text('Ticket inventory'), findsOneWidget);
      expect(find.text('Total Capacity'), findsOneWidget);
      expect(find.text('Waitlist'), findsOneWidget);
      expect(find.text('Sold at Counter'), findsOneWidget);
      await finish(tester);
    });
  });

  group('All Bookings', () {
    testWidgets('details sheet + cancel', (tester) async {
      await pumpApp(tester, location: RouteNames.organizerEventBookings('ai'));
      expect(find.text('Ahmer Ali'), findsOneWidget);
      await tester.tap(find.byTooltip('Booking actions'));
      await settle(tester);
      await tester.tap(find.text('View Details'));
      await run(tester);
      expect(find.text('Booking Details'), findsOneWidget);
      expect(find.text('Seat 1'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      await tester.tap(find.byTooltip('Booking actions'));
      await settle(tester);
      await tester.tap(find.text('Cancel Booking'));
      await settle(tester);
      expect(find.text('Cancel this booking?'), findsOneWidget);
      await tester.tap(find.text('Cancel Booking').last);
      await run(tester);
      await run(tester);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.booking('ai_stu')).get(),
      );
      expect(saved?.data()?['status'], 'cancelled');
      await finish(tester);
    });

    testWidgets('refund from the menu returns to the list', (tester) async {
      await pumpApp(tester, location: RouteNames.organizerEventBookings('ai'));
      await tester.tap(find.byTooltip('Booking actions'));
      await settle(tester);
      await tester.tap(find.text('Refund'));
      await run(tester);
      await run(tester);
      expect(find.text('Booking Summary'), findsOneWidget);
      final amount = find.byType(TextFormField).first;
      await tester.enterText(amount, '1500');
      await tapText(tester, 'Confirm Refund');
      expect(find.text('Max refundable is Rs. 1000'), findsOneWidget);
      await tester.enterText(amount, '600');
      await tapText(tester, 'Duplicate Booking');
      await tapText(tester, 'Confirm Refund');
      expect(find.text('Refund Rs. 600?'), findsOneWidget);
      await tester.tap(find.text('Confirm Refund').last);
      await run(tester);
      await run(tester);
      expect(find.text('Booking Summary'), findsNothing);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.booking('ai_stu')).get(),
      );
      expect(saved?.data()?['status'], 'refunded');
      expect(saved?.data()?['refund']['reason'], 'Duplicate Booking');
      await finish(tester);
    });

    testWidgets('web table', (tester) async {
      await pumpApp(
        tester,
        location: RouteNames.organizerEventBookings('ai'),
        size: web,
      );
      expect(find.text('All bookings'), findsOneWidget);
      expect(find.text('Qty × Price'), findsOneWidget);
      expect(find.text('Ahmer Ali'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Walk-in', () {
    Future<void> roll(WidgetTester tester, String value) async {
      await tester.enterText(find.byType(TextFormField).first, value);
      await tester.pump(const Duration(milliseconds: 500));
      await run(tester);
      await run(tester);
    }

    testWidgets('unregistered roll: cash sale → success → issue another', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.organizerWalkIn('ai'));
      expect(find.text('General (98 available)'), findsOneWidget);
      await roll(tester, 'S23BINFT1M01099');
      expect(
        find.text('Department detected · no app account, type the name'),
        findsOneWidget,
      );
      expect(find.text('Department of Information Technology'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), 'Hina Fatima');
      await settle(tester);
      expect(find.text('Student rate applicable'), findsOneWidget);
      await tapText(tester, 'I confirm Rs. 500 cash was received');
      await tapText(tester, 'Issue Ticket');
      await run(tester);
      await run(tester);
      expect(find.text('Ticket Issued'), findsOneWidget);
      expect(find.textContaining('QR keys are missing'), findsOneWidget);
      await tapText(tester, 'Issue Another');
      await run(tester);
      expect(find.text('Ticket Issued'), findsNothing);
      expect(find.text('General (97 available)'), findsOneWidget);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.booking('ai_rS23BINFT1M01099')).get(),
      );
      expect(saved?.data()?['total'], 500);
      await finish(tester);
    });

    testWidgets('linked roll locks the name; existing booking blocks it', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.organizerWalkIn('ai'));
      await roll(tester, 'S23BINFT1M01017');
      expect(find.text('Name (from app account)'), findsOneWidget);
      expect(find.text('Ahmer Ali'), findsOneWidget);
      await tapText(tester, 'Free (complimentary)');
      expect(find.text('Complimentary ticket'), findsOneWidget);
      await tapText(tester, 'Issue Ticket');
      await run(tester, 5);
      expect(
        find.text('This student already has tickets for this event.'),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('small phone + web: no overflow', (tester) async {
      await pumpApp(
        tester,
        location: RouteNames.organizerWalkIn('ai'),
        size: small,
      );
      await roll(tester, 'S23BZZZZ1M01001');
      expect(find.text('Department not detected'), findsOneWidget);
      await finish(tester);
      await pumpApp(
        tester,
        location: RouteNames.organizerWalkIn('ai'),
        size: web,
      );
      expect(find.text('Student'), findsOneWidget);
      expect(find.text('Ticket'), findsOneWidget);
      expect(find.text('Inventory available'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Refund', () {
    testWidgets('scanned ticket blocks; web layout', (tester) async {
      await db
          .doc(FirestorePaths.ticket(ticketOf(walletBooking(), 1).ticketId))
          .update({'status': 'used'});
      await pumpApp(
        tester,
        location: RouteNames.organizerRefund('ai_stu'),
        size: web,
      );
      expect(
        find.text('A ticket of this booking was already scanned.'),
        findsOneWidget,
      );
      expect(find.text('Refund Details'), findsOneWidget);
      await finish(tester);
    });
  });
}
