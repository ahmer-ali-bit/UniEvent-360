import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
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
import 'package:unievent_360/data/repositories/waitlist_repository.dart';
import 'package:unievent_360/features/waitlist/screens/my_waitlist_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/waitlist_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = await seedBookingDb(sold: {'general': 99});
    await holdSeats(db, 1);
  });

  Future<void> seedAll() async {
    for (final id in ['ml', 'ux']) {
      await db.doc(FirestorePaths.event(id)).set(bookableEvent(id: id).toMap());
    }
    await seedEntry(db, waitEntry(offerLeft: const Duration(minutes: 5)));
    await seedEntry(db, waitEntry(eventId: 'ml'));
    await seedEntry(
      db,
      waitEntry(eventId: 'ux', status: WaitlistStatus.expired),
    );
  }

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

  Future<void> pumpApp(WidgetTester tester, {Size size = phone}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final waitlist = WaitlistRepository(firestore: db, clock: () => discoNow);
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      initialLocation: RouteNames.waitlist,
      routes: [
        GoRoute(
          path: RouteNames.waitlist,
          builder: (_, _) => const MyWaitlistScreen(),
        ),
        GoRoute(
          path: RouteNames.studentExplore,
          builder: (_, _) => stub('Explore page'),
        ),
        GoRoute(
          path: RouteNames.paymentPattern,
          builder: (_, s) => stub('Pay ${s.pathParameters['bookingId']}'),
        ),
        GoRoute(
          path: RouteNames.eventPattern,
          builder: (_, s) => stub('Event ${s.pathParameters['id']}'),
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
          Provider<WaitlistRepository?>.value(value: waitlist),
          Provider<BookingRepository?>.value(
            value: BookingRepository(
              firestore: db,
              waitlist: waitlist,
              clock: () => discoNow,
            ),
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

  /// Disposes the tree so countdown / pulse timers stop.
  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  for (final size in [phone, small, web]) {
    testWidgets('renders offer + queue cards at ${size.width}', (t) async {
      await seedAll();
      await pumpApp(t, size: size);
      expect(rich('My Waitlist'), findsWidgets);
      expect(rich('Slot Available!'), findsOneWidget);
      expect(rich('Book Now'), findsOneWidget);
      if (size == web) {
        expect(rich('In queue'), findsWidgets);
        expect(rich('Seats offered'), findsOneWidget);
        expect(rich('Offer expired'), findsOneWidget);
      }
      await finish(t);
    });
  }

  testWidgets('filter pills show one kind of place', (t) async {
    await seedAll();
    await pumpApp(t);
    await t.tap(find.text('Offers'));
    await settle(t);
    expect(rich('Slot Available!'), findsOneWidget);
    expect(rich('Leave Waitlist'), findsNothing);
    expect(rich('Offer expired'), findsNothing);
    await t.ensureVisible(find.text('Expired'));
    await settle(t, 5);
    await t.tap(find.text('Expired'));
    await settle(t);
    expect(rich('Offer expired'), findsOneWidget);
    expect(rich('Slot Available!'), findsNothing);
    await finish(t);
  });

  testWidgets('web page ends with the student footer', (t) async {
    await seedAll();
    await pumpApp(t, size: web);
    await t.scrollUntilVisible(
      find.text('NAVIGATE'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Help & Support'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);
    await finish(t);
  });

  testWidgets('empty → Browse Events opens Explore', (t) async {
    await pumpApp(t);
    expect(rich("You're not on any waitlist"), findsOneWidget);
    await t.tap(rich('Browse Events'));
    await settle(t);
    expect(find.text('Explore page'), findsOneWidget);
    await finish(t);
  });

  testWidgets('Leave Waitlist asks first, then leaves', (t) async {
    await seedEntry(db, waitEntry());
    await pumpApp(t);
    await t.tap(rich('Leave Waitlist'));
    await settle(t);
    expect(rich('Leave waitlist?'), findsOneWidget);
    await t.tap(find.text('Leave').last);
    await run(t);
    expect(rich('You left the waitlist'), findsOneWidget);
    final s = await db.doc(FirestorePaths.waitlistEntry('ai', 'stu')).get();
    expect(s.data()?['status'], 'left');
    await finish(t);
  });

  testWidgets('Book Now holds the seat and opens payment', (t) async {
    await seedEntry(db, waitEntry(offerLeft: const Duration(minutes: 5)));
    await pumpApp(t);
    await t.tap(rich('Book Now'));
    await run(t);
    await run(t);
    expect(find.text('Pay ai_stu'), findsOneWidget);
    await finish(t);
  });
}
