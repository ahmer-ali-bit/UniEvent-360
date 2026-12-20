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
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/scan_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/scanner/screens/scan_history_screen.dart';
import 'package:unievent_360/features/scanner/screens/scanner_screen.dart';
import 'package:unievent_360/features/scanner/screens/volunteer_home_screen.dart';
import 'package:unievent_360/features/scanner/widgets/scanner_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/scan_fakes.dart';
import '../helpers/volunteer_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// Stands in for the camera: buttons "read" a QR.
Widget _camera(BuildContext context, ValueChanged<String> onCode) => Center(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextButton(
        onPressed: () => onCode(testQr.encode('order1_1', 'ev')),
        child: const Text('Read good QR'),
      ),
      TextButton(
        onPressed: () => onCode('hello'),
        child: const Text('Read bad QR'),
      ),
    ],
  ),
);

void main() {
  late FakeFirebaseFirestore db;
  final now = DateTime.now();

  Future<void> seed([EventModel? event]) async {
    db = await seedGate(
      event: event ?? liveEvent(),
      scans: [for (var i = 3; i > 0; i--) now.subtract(Duration(minutes: i))],
    );
  }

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
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.volunteerScanner,
          builder: (_, _) => const VolunteerHomeScreen(),
        ),
        GoRoute(
          path: RouteNames.volunteerScanPattern,
          builder: (_, s) => ScannerScreen(
            eventId: s.pathParameters['eventId'] ?? '',
            camera: _camera,
          ),
        ),
        GoRoute(
          path: RouteNames.volunteerHistory,
          builder: (_, _) => const ScanHistoryScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(volunteer),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<VolunteerRepository?>.value(
            value: VolunteerRepository(firestore: db),
          ),
          Provider<ScanRepository?>.value(
            value: ScanRepository(firestore: db, crypto: testQr),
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
    await tester.pump(const Duration(seconds: 3));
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

  Future<String?> ticketStatus(WidgetTester tester, String id) async {
    final s = await tester.runAsync(
      () => db.doc(FirestorePaths.ticket(id)).get(),
    );
    return s?.data()?['status'] as String?;
  }

  final scanner = RouteNames.volunteerScan('ev');

  group('Volunteer Dashboard', () {
    testWidgets('event, gate, counts, recent → Start Scanning', (tester) async {
      await seed();
      await pumpApp(tester, location: RouteNames.volunteerScanner);
      expect(find.text('Hello, Zainab 👋'), findsOneWidget);
      expect(find.text('TechFest 26'), findsWidgets);
      expect(find.text('Gate 1'), findsWidgets);
      expect(find.text('On Duty Since'), findsOneWidget);
      expect(find.byType(ScanCountCard), findsNWidgets(2));
      expect(find.byType(ScanTile), findsNWidgets(3));
      await tapText(tester, 'Start Scanning');
      await run(tester);
      expect(find.text('Scan Ticket'), findsOneWidget);
      expect(find.text('Read good QR'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('ended duty → empty state', (tester) async {
      await seed(
        teamEvent(
          start: now.subtract(const Duration(hours: 5)),
          end: now.subtract(const Duration(hours: 1)),
        ),
      );
      await pumpApp(tester, location: RouteNames.volunteerScanner);
      expect(find.text('No duty assigned yet'), findsWidgets);
      await finish(tester);
    });

    testWidgets('small phone + web layouts', (tester) async {
      await seed();
      await pumpApp(tester, location: RouteNames.volunteerScanner, size: small);
      expect(find.text('Start Scanning'), findsOneWidget);
      await finish(tester);
      await pumpApp(tester, location: RouteNames.volunteerScanner, size: web);
      expect(find.text('Start Scanning'), findsOneWidget);
      expect(find.text('Recent Activity'), findsOneWidget);
      await finish(tester);
    });
  });

  group('QR Scanner', () {
    testWidgets('valid QR → SUCCESS, ticket used, card auto-hides', (
      tester,
    ) async {
      await seed();
      await pumpApp(tester, location: scanner);
      expect(find.text('Position QR code within the frame'), findsOneWidget);
      await tester.tap(find.text('Read good QR'));
      await run(tester, 5);
      expect(find.text('SUCCESS'), findsOneWidget);
      expect(
        find.text('Valid Entry – Musa Abbas – General Tier'),
        findsOneWidget,
      );
      expect(await ticketStatus(tester, 'order1_1'), 'used');
      await settle(tester, 30);
      expect(find.text('SUCCESS'), findsNothing);
      await tester.tap(find.text('Read bad QR'));
      await run(tester, 5);
      expect(find.text('FAKE'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Manual Entry → choose a seat → verified', (tester) async {
      await seed();
      await pumpApp(tester, location: scanner);
      await tester.tap(find.text('Manual Entry'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, 'UE2510254789');
      await tester.tap(find.text('Verify Ticket'));
      await run(tester);
      expect(find.text('Choose a seat'), findsOneWidget);
      expect(find.text('UE2510254789-3', findRichText: true), findsNothing);
      await tester.tap(find.text('General · UE2510254789-1'));
      await run(tester, 5);
      expect(find.text('SUCCESS'), findsOneWidget);
      expect(await ticketStatus(tester, 'order1_1'), 'used');
      await finish(tester);
    });

    testWidgets('closed event → locked with the reason', (tester) async {
      await seed(
        teamEvent(
          start: now.add(const Duration(hours: 5)),
          end: now.add(const Duration(hours: 8)),
        ),
      );
      await pumpApp(tester, location: scanner);
      expect(find.text('Scanning is closed'), findsOneWidget);
      expect(find.textContaining('Scanning opens at'), findsOneWidget);
      expect(find.text('Read good QR'), findsNothing);
      await finish(tester);
    });

    testWidgets('not on the team → error', (tester) async {
      await seed();
      await tester.runAsync(
        () => db.doc('${FirestorePaths.volunteerAssignments}/ev_vol').update({
          'isActive': false,
        }),
      );
      await pumpApp(tester, location: scanner);
      expect(find.textContaining('not on the volunteer team'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('web: side panel form + session list; small phone', (
      tester,
    ) async {
      await seed();
      await pumpApp(tester, location: scanner, size: web);
      expect(find.byType(ManualEntryForm), findsOneWidget);
      expect(find.text('Scanned tickets appear here.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'UE2510254789-3');
      await tester.tap(find.text('Verify Ticket'));
      await run(tester, 5);
      expect(find.text('CANCELLED'), findsOneWidget);
      expect(find.text('Musa Abbas’s ticket was refunded'), findsWidgets);
      await finish(tester);
      await pumpApp(tester, location: scanner, size: small);
      expect(find.text('Manual Entry'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Scan History', () {
    testWidgets('totals, filter chips and details', (tester) async {
      await seed();
      await pumpApp(tester, location: RouteNames.volunteerHistory);
      expect(find.text('Total Scans'), findsOneWidget);
      expect(find.byType(ScanTile), findsNWidgets(3));
      await tester.ensureVisible(find.text('Rejected').first);
      await settle(tester, 3);
      await tester.tap(find.text('Rejected').first);
      await settle(tester);
      expect(find.byType(ScanTile), findsOneWidget);
      await tester.tap(find.byType(ScanTile));
      await settle(tester);
      expect(find.text('Scan Details'), findsOneWidget);
      expect(find.text('Gate'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('web + small phone', (tester) async {
      await seed();
      await pumpApp(tester, location: RouteNames.volunteerHistory, size: web);
      expect(find.byType(ScanTile), findsNWidgets(3));
      await finish(tester);
      await pumpApp(tester, location: RouteNames.volunteerHistory, size: small);
      expect(find.text('Scan History'), findsOneWidget);
      await finish(tester);
    });
  });
}
