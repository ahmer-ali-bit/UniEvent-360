import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/event_details_repository.dart';
import 'package:unievent_360/data/repositories/payout_repository.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';
import 'package:unievent_360/features/booking/screens/booking_screen.dart';
import 'package:unievent_360/features/booking/screens/payment_result_screen.dart';
import 'package:unievent_360/features/booking/screens/payment_screen.dart';
import 'package:unievent_360/features/booking/screens/payout_accounts_screen.dart';
import 'package:unievent_360/features/booking/screens/select_tickets_screen.dart';
import 'package:unievent_360/features/booking/screens/verify_payments_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/event_details_fakes.dart';
import '../helpers/notification_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  late FakeFirebaseFirestore db;
  late BookingRepository bookings;
  late FakeEventDetailsRepository details;

  setUp(() async {
    db = await seedBookingDb();
    bookings = BookingRepository(
      firestore: db,
      cloudinary: FakeCloudinary(offline: true),
      clock: () => discoNow,
    );
    details = FakeEventDetailsRepository()
      ..event(bookableEvent())
      ..inventory({
        'general': seats('general'),
        'vip': seats('vip', capacity: 20),
      })
      ..booking(null);
  });

  Future<void> settle(WidgetTester tester, [int steps = 15]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    required String location,
    Size size = phone,
    UserModel? user,
    AppSettings settings = const AppSettings(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = FakeAuth()..signIn(user ?? student());
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    String id(GoRouterState s) => s.pathParameters['bookingId'] ?? '';
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.eventBookPattern,
          builder: (_, s) =>
              SelectTicketsScreen(eventId: s.pathParameters['id'] ?? ''),
        ),
        GoRoute(
          path: RouteNames.paymentPattern,
          builder: (_, s) =>
              PaymentScreen(bookingId: id(s), gateway: InstantGateway()),
        ),
        GoRoute(
          path: RouteNames.paymentResultPattern,
          builder: (_, s) => PaymentResultScreen(
            bookingId: id(s),
            failureCode: s.uri.queryParameters['code'],
            transactionId: s.uri.queryParameters['txn'],
          ),
        ),
        GoRoute(
          path: RouteNames.bookingPattern,
          builder: (_, s) => BookingScreen(bookingId: id(s)),
        ),
        GoRoute(
          path: RouteNames.organizerPayments,
          builder: (_, _) => const VerifyPaymentsScreen(),
        ),
        GoRoute(
          path: RouteNames.organizerPayoutAccounts,
          builder: (_, _) => const PayoutAccountsScreen(),
        ),
        GoRoute(
          path: RouteNames.studentHome,
          builder: (_, _) => stub('Home page'),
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
          Provider<EventDetailsRepository?>.value(value: details),
          Provider<BookingRepository?>.value(value: bookings),
          Provider<PayoutRepository?>.value(
            value: PayoutRepository(firestore: db),
          ),
          Provider<SettingsRepository>.value(value: settingsRepo),
          ChangeNotifierProvider<SettingsProvider>(
            create: (_) => FakeSettings(settingsRepo, settings),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> reserve(WidgetTester tester) => tester.runAsync(
    () => bookings.reserve(
      event: bookableEvent(),
      user: student(),
      tierId: 'general',
      quantity: 1,
    ),
  );

  Future<void> run(WidgetTester tester, [int steps = 15]) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await settle(tester, steps);
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  group('Select Tickets', () {
    testWidgets('phone: tiers, quantity, total and reserve', (tester) async {
      await pumpApp(tester, location: RouteNames.eventBook('ai'));
      expect(find.text('Choose Your Tier'), findsOneWidget);
      expect(find.text('VIP'), findsOneWidget);
      expect(find.text('100 left'), findsOneWidget);
      expect(
        find.text('One ticket per student · issued in your name'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.add_rounded), findsNothing);
      expect(rich('You pay'), findsOneWidget);
      expect(find.text('Rs. 500'), findsWidgets);
      await tester.tap(find.text('Proceed to Payment'));
      await run(tester);
      await settle(tester);
      expect(find.text('Order Summary'), findsOneWidget);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.booking('ai_stu')).get(),
      );
      expect(saved?.data()?['quantity'], 1);
      await finish(tester);
    });

    testWidgets('small phone and web: no overflow', (tester) async {
      await pumpApp(tester, location: RouteNames.eventBook('ai'), size: small);
      expect(find.text('Proceed to Payment'), findsOneWidget);
      await finish(tester);
      await pumpApp(tester, location: RouteNames.eventBook('ai'), size: web);
      expect(find.text('Order summary'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('organizer sees why booking is blocked', (tester) async {
      await pumpApp(
        tester,
        location: RouteNames.eventBook('ai'),
        user: student().copyWith(role: UserRole.organizer),
      );
      expect(rich('Only student accounts'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Payment', () {
    testWidgets('sandbox: wallet → MPIN → confirmed', (tester) async {
      await reserve(tester);
      await pumpApp(tester, location: RouteNames.payment('ai_stu'));
      expect(find.text('Order Summary'), findsOneWidget);
      expect(find.text('Pay Rs. 500'), findsOneWidget);
      await tester.tap(find.text('Pay Rs. 500'));
      await settle(tester, 3);
      expect(find.text('Enter a valid 03XX number'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), '03001234567');
      await tester.enterText(find.byType(TextFormField).at(1), 'Ahmer Ali');
      await tester.tap(find.text('Pay Rs. 500'));
      await settle(tester);
      expect(find.text('Enter JazzCash MPIN'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, '1234');
      await tester.tap(find.text('Confirm Payment'));
      await run(tester);
      await run(tester);
      expect(find.text('Payment Successful! 🎉'), findsOneWidget);
      expect(find.text('View Ticket'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('live: organizer accounts + proof form', (tester) async {
      await tester.runAsync(
        () => PayoutRepository(firestore: db).save(payoutAll),
      );
      await reserve(tester);
      await pumpApp(
        tester,
        location: RouteNames.payment('ai_stu'),
        settings: const AppSettings(paymentMode: PaymentMode.live),
      );
      await run(tester);
      expect(find.text('Pay the organizer directly'), findsOneWidget);
      expect(find.text('03001112223'), findsOneWidget);
      await tester.scrollUntilVisible(
        rich('Transaction ID (TID)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(rich('Transaction ID (TID)'), findsOneWidget);
      expect(find.text('Submit for Verification'), findsOneWidget);
      expect(find.text('SANDBOX MODE'), findsNothing);
      await finish(tester);
    });

    testWidgets('web layout renders both columns', (tester) async {
      await reserve(tester);
      await pumpApp(tester, location: RouteNames.payment('ai_stu'), size: web);
      expect(find.text('Select Payment Method'), findsOneWidget);
      expect(find.text('Cancel booking & release seats'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Result + ticket', () {
    testWidgets('failed sandbox payment shows the error details', (
      tester,
    ) async {
      await reserve(tester);
      await pumpApp(
        tester,
        location:
            '${RouteNames.paymentResult('ai_stu')}?code=INSUFFICIENT_BALANCE'
            '&txn=TXN_1',
      );
      expect(find.text('Payment Failed'), findsOneWidget);
      expect(find.text('INSUFFICIENT_BALANCE'), findsOneWidget);
      expect(find.text('Retry Payment'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('under review and rejected states', (tester) async {
      await reserve(tester);
      await tester.runAsync(
        () => bookings.submitProof(
          bookingId: 'ai_stu',
          method: PaymentMethod.jazzcash,
          payerName: 'Ahmer Ali',
          payerAccount: '03001234567',
          reference: 'TID12345',
          receipt: XFile('r.jpg'),
        ),
      );
      await pumpApp(tester, location: RouteNames.paymentResult('ai_stu'));
      expect(find.text('Payment Under Review'), findsOneWidget);
      await tester.runAsync(
        () => bookings.reject(
          'ai_stu',
          verifierId: 'org',
          reason: 'Amount not received',
        ),
      );
      await run(tester);
      expect(find.text('Payment Rejected'), findsOneWidget);
      expect(rich('Amount not received'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('ticket: details, actions, small phone', (tester) async {
      await reserve(tester);
      await tester.runAsync(
        () => bookings.confirmSandbox(
          'ai_stu',
          method: PaymentMethod.card,
          transactionId: 'TXN_1',
        ),
      );
      await pumpApp(
        tester,
        location: RouteNames.booking('ai_stu'),
        size: small,
      );
      await run(tester);
      expect(find.text('Your Ticket'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Download PDF'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Add to Calendar'), findsOneWidget);
      expect(find.text('Quantity'), findsNothing);
      expect(find.text('Ahmer Ali'), findsWidgets);
      await finish(tester);
    });
  });

  group('Organizer + admin', () {
    final organizer = student(uid: 'org').copyWith(role: UserRole.organizer);

    Future<void> pending(WidgetTester tester) async {
      await reserve(tester);
      await tester.runAsync(
        () => bookings.submitProof(
          bookingId: 'ai_stu',
          method: PaymentMethod.jazzcash,
          payerName: 'Ahmer Ali',
          payerAccount: '03001234567',
          reference: 'TID12345',
          receipt: XFile('r.jpg'),
        ),
      );
    }

    testWidgets('verify queue → approve', (tester) async {
      await pending(tester);
      await pumpApp(
        tester,
        location: RouteNames.organizerPayments,
        user: organizer,
      );
      await run(tester);
      expect(find.text('TID12345'), findsOneWidget);
      expect(find.text('Add your payout accounts'), findsOneWidget);
      await tester.ensureVisible(find.text('Approve'));
      await settle(tester);
      await tester.tap(find.text('Approve'));
      await settle(tester);
      await tester.tap(find.text('Approve').last);
      await run(tester);
      await run(tester);
      expect(find.text('All caught up'), findsOneWidget);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.booking('ai_stu')).get(),
      );
      expect(saved?.data()?['status'], 'confirmed');
      await finish(tester);
    });

    testWidgets('verify queue on web uses a table + detail panel', (
      tester,
    ) async {
      await pending(tester);
      await pumpApp(
        tester,
        location: RouteNames.organizerPayments,
        user: organizer,
        size: web,
      );
      await run(tester);
      expect(find.text('Payment verification'), findsOneWidget);
      expect(find.text('Student'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('payout accounts validate and save', (tester) async {
      await pumpApp(
        tester,
        location: RouteNames.organizerPayoutAccounts,
        user: organizer,
      );
      await run(tester);
      await tester.tap(find.byType(Switch).first);
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).at(0), 'CS Society');
      await tester.enterText(find.byType(TextFormField).at(1), '0400123');
      await tester.tap(find.text('Save Accounts'));
      await settle(tester, 3);
      expect(find.text('Enter a valid 03XX number'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), '03001112223');
      await tester.tap(find.text('Save Accounts'));
      await run(tester);
      final saved = await tester.runAsync(
        () => PayoutRepository(firestore: db).fetch('org'),
      );
      expect(saved?.jazzcash?.number, '03001112223');
      await finish(tester);
    });
  });
}
