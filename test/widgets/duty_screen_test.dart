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
import 'package:unievent_360/data/repositories/duty_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/data/services/location_service.dart';
import 'package:unievent_360/features/duty/screens/duty_screen.dart';
import 'package:unievent_360/features/duty/widgets/duty_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/duty_fakes.dart';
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
    LocationService location = const FakeLocation(),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: RouteNames.volunteerDuty,
      routes: [
        GoRoute(
          path: RouteNames.volunteerDuty,
          builder: (_, _) => DutyScreen(location: location),
        ),
        GoRoute(
          path: RouteNames.eventPattern,
          builder: (_, s) =>
              Scaffold(body: Text('Event ${s.pathParameters['id']}')),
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
          Provider<DutyRepository?>.value(value: DutyRepository(firestore: db)),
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

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester, 3);
    await tester.tap(f);
    await run(tester);
  }

  testWidgets('off duty: hero, assignments, summary → Check In', (
    tester,
  ) async {
    db = await seedDuty(now);
    await pumpApp(tester);
    expect(find.text('Duty Management'), findsOneWidget);
    expect(find.text('NOT ON DUTY'), findsOneWidget);
    expect(find.text('My Assignments'), findsOneWidget);
    expect(find.byType(DutyAssignmentTile), findsNWidgets(3));
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('UPCOMING'), findsOneWidget);
    expect(find.text('COMPLETED'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Today’s Summary'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Scans Completed'), findsOneWidget);
    expect(find.text('Events Today'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('NOT ON DUTY'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, find.text('Check In').first);
    await run(tester);
    expect(
      find.text('Checked in at Gate 1 · Location verified'),
      findsOneWidget,
    );
    expect(find.text('YOU’RE ON DUTY'), findsOneWidget);
    expect(find.text('LIVE TIMER'), findsOneWidget);
    expect(find.text('Location Verified'), findsOneWidget);
    expect(find.text('On duty'), findsOneWidget);
    final s = await tester.runAsync(
      () => db.doc('${FirestorePaths.volunteerAssignments}/ev_vol').get(),
    );
    expect(s?.data()?['openLogId'], isNotEmpty);
    await finish(tester);
  });

  testWidgets('on duty: live timer ticks → Check Out', (tester) async {
    db = await seedDuty(now, open: true);
    await pumpApp(tester);
    expect(find.text('YOU’RE ON DUTY'), findsOneWidget);
    expect(find.textContaining('Checked in at'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^00:4\d:\d\d$')), findsOneWidget);
    await tap(tester, find.text('Check Out'));
    expect(find.text('Check out now?'), findsOneWidget);
    await tap(tester, find.text('Check Out').last);
    await run(tester);
    expect(find.textContaining('Checked out ·'), findsOneWidget);
    expect(find.text('NOT ON DUTY'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('away from the venue → confirm → not verified', (tester) async {
    db = await seedDuty(now);
    await pumpApp(tester, location: const FakeLocation(at: (29.3898, 71.7647)));
    await tap(tester, find.text('Check In').first);
    expect(find.text('Away from the venue?'), findsOneWidget);
    expect(find.textContaining('(1.2 km)'), findsOneWidget);
    await tap(tester, find.text('Check In').last);
    await run(tester);
    expect(find.text('Not Verified'), findsOneWidget);
    expect(find.text('1.2 km away'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('tap an assignment → event details', (tester) async {
    db = await seedDuty(now);
    await pumpApp(tester);
    await tap(tester, find.text('Spring Gala'));
    expect(find.text('Event up'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('small phone, text scale 1.3 and web: no overflow', (
    tester,
  ) async {
    db = await seedDuty(now, open: true);
    await pumpApp(tester, size: small);
    expect(find.text('YOU’RE ON DUTY'), findsOneWidget);
    await finish(tester);
    await pumpApp(tester, textScale: 1.3);
    expect(find.text('Check Out'), findsOneWidget);
    await finish(tester);
    await pumpApp(tester, size: web);
    expect(find.text('Duty Management', findRichText: true), findsOneWidget);
    expect(find.byType(DutySummaryCard), findsOneWidget);
    expect(find.byType(DutyAssignmentTile), findsNWidgets(3));
    await finish(tester);
  });
}
