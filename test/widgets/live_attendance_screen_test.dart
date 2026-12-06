import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/attendance_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/features/attendance/screens/live_attendance_screen.dart';
import 'package:unievent_360/features/attendance/widgets/attendance_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/attendance_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/scan_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  late FakeFirebaseFirestore db;
  final now = DateTime.now();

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
    Size size = phone,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: RouteNames.volunteerAttendance,
      routes: [
        GoRoute(
          path: RouteNames.volunteerAttendance,
          builder: (_, _) => const LiveAttendanceScreen(),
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
          Provider<VolunteerRepository?>.value(
            value: VolunteerRepository(firestore: db),
          ),
          Provider<AttendanceRepository?>.value(
            value: AttendanceRepository(firestore: db),
          ),
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      ),
    );
    await run(tester);
    await run(tester);
  }

  testWidgets('phone: ring, stats, gates and the live feed', (tester) async {
    db = await seedAttendance(now);
    await pumpApp(tester);
    expect(find.text('Live Attendance'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('TechFest 26'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.text('Entered / Total Tickets'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    for (final l in ['Valid Entries', 'Rejected', 'Walk-ins', 'Pending']) {
      expect(find.text(l), findsWidgets);
    }
    expect(find.byType(GateBarRow), findsNWidgets(3));
    expect(find.textContaining('(Closed)', findRichText: true), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Holder 0'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Live updates'), findsOneWidget);
    expect(find.text('Walk-in'), findsOneWidget);
    expect(find.text('Fake ticket'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gate tap filters the feed; row tap opens details', (
    tester,
  ) async {
    db = await seedAttendance(now);
    await pumpApp(tester);
    await tester.tap(find.byType(GateBarRow).first);
    await run(tester);
    expect(find.text('Only Gate 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Holder 3'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Holder 1'), findsNothing);
    await settle(tester);
    await tester.ensureVisible(find.text('Holder 3'));
    await settle(tester);
    await tester.tap(find.text('Holder 3'));
    await settle(tester);
    expect(find.text('Scan Details'), findsOneWidget);
    expect(find.text('UE2510254789-3'), findsOneWidget);
  });

  testWidgets('event picker → ended event with the final-figures note', (
    tester,
  ) async {
    db = await seedAttendance(now);
    await pumpApp(tester);
    await tester.tap(find.byType(AttendanceEventCard));
    await settle(tester);
    expect(find.text('Choose event'), findsOneWidget);
    await tester.tap(find.text('ENDED').last);
    await run(tester);
    expect(find.text('ENDED'), findsOneWidget);
    expect(find.textContaining('final figures'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('no assignment → empty state', (tester) async {
    db = FakeFirebaseFirestore();
    await pumpApp(tester);
    expect(find.text('No event assigned'), findsOneWidget);
  });

  testWidgets('small phone + text scale 1.3: no overflow', (tester) async {
    db = await seedAttendance(now);
    await pumpApp(tester, size: small, textScale: 1.3);
    await tester.scrollUntilVisible(
      find.text('Holder 4'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('web: two-column dashboard + scans table', (tester) async {
    db = await seedAttendance(now);
    await pumpApp(tester, size: web);
    expect(
      find.textContaining('Live Attendance', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('TICKET HOLDER'), findsOneWidget);
    expect(find.text('SCANNED BY'), findsOneWidget);
    expect(find.byType(GateBarRow), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
