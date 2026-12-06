import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/features/volunteers/screens/volunteer_performance_screen.dart';
import 'package:unievent_360/features/volunteers/screens/volunteers_screen.dart';
import 'package:unievent_360/features/volunteers/widgets/volunteer_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/volunteer_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  late FakeFirebaseFirestore db;
  bool? popped;
  final now = DateTime.now();
  final event = teamEvent(
    start: now.subtract(const Duration(hours: 1)),
    end: now.add(const Duration(hours: 4)),
  );

  setUp(() async {
    db = await seedTeam(
      event: event,
      checkIn: now.subtract(const Duration(minutes: 30)),
      scans: [for (var i = 3; i > 0; i--) now.subtract(Duration(minutes: i))],
    );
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
    final auth = FakeAuth()..signIn(organizer);
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (c) => Center(
                child: TextButton(
                  onPressed: () async => popped = await c.push<bool>(
                    RouteNames.organizerAssignment('ev_vol'),
                  ),
                  child: const Text('Open performance'),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: RouteNames.organizerVolunteersPattern,
          builder: (_, s) =>
              VolunteersScreen(eventId: s.pathParameters['id'] ?? ''),
        ),
        GoRoute(
          path: RouteNames.organizerAssignmentPattern,
          builder: (_, s) => VolunteerPerformanceScreen(
            assignmentId: s.pathParameters['assignmentId'] ?? '',
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<SharedPreferences>.value(value: prefs),
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider<EventRepository>.value(
            value: EventRepository(firestore: db),
          ),
          Provider<VolunteerRepository?>.value(
            value: VolunteerRepository(firestore: db),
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

  Future<void> searchStudent(WidgetTester tester, String q) async {
    final field = find.byType(TextField).last;
    await tester.ensureVisible(field);
    await settle(tester, 3);
    await tester.enterText(field, q);
    await settle(tester, 6);
    await run(tester);
  }

  final volunteers = RouteNames.organizerVolunteers('ev');

  group('Manage Volunteers', () {
    testWidgets('team card: gate, duty, scans today', (tester) async {
      await pumpApp(tester, location: volunteers);
      expect(find.text('TechFest 26'), findsOneWidget);
      expect(find.text('Current Volunteers (1)'), findsOneWidget);
      expect(find.text('Zainab Fatima'), findsOneWidget);
      expect(find.text('On Duty'), findsOneWidget);
      expect(find.text('3 scans today'), findsOneWidget);
      expect(find.byType(GateChip), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Make Volunteer at Gate 2 → toast + card', (tester) async {
      await pumpApp(tester, location: volunteers);
      await tester.tap(find.text('Add'));
      await settle(tester);
      expect(find.text('Add New Volunteer'), findsOneWidget);
      await tapText(tester, 'Gate 2');
      await searchStudent(tester, 'musa');
      expect(find.text('Musa Abbas'), findsOneWidget);
      await tapText(tester, 'Make Volunteer');
      expect(find.text('Make Musa a volunteer?'), findsOneWidget);
      await tester.tap(find.text('Make Volunteer').last);
      await run(tester);
      await settle(tester, 5);
      expect(
        find.textContaining(
          'has been added as a volunteer and assigned to Gate 2',
        ),
        findsOneWidget,
      );
      expect(find.text('Current Volunteers (2)'), findsOneWidget);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.user('stu')).get(),
      );
      expect(saved?.data()?['role'], 'volunteer');
      await finish(tester);
    });

    testWidgets('empty gates can be deleted and stay deleted (#14)', (
      tester,
    ) async {
      await pumpApp(tester, location: volunteers);
      await tester.tap(find.text('Add'));
      await settle(tester);
      expect(find.byTooltip('Delete Gate 1'), findsNothing);
      await tester.tap(find.byTooltip('Delete Gate 3'));
      await settle(tester, 5);
      expect(find.text('Gate 3 deleted'), findsOneWidget);
      expect(find.text('Gate 3'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(PrefKeys.eventGates('ev')), [
        'Gate 1',
        'Gate 2',
      ]);
      await finish(tester);
    });

    testWidgets('change gate from the card', (tester) async {
      await pumpApp(tester, location: volunteers);
      await tester.tap(find.byTooltip('Change gate'));
      await settle(tester);
      expect(find.text('Change gate'), findsWidgets);
      await tester.tap(find.text('Gate 3').last);
      await settle(tester, 5);
      await tester.tap(find.text('Move to Gate 3'));
      await run(tester);
      expect(find.text('Gate 3'), findsWidgets);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.volunteerAssignment('ev', 'vol')).get(),
      );
      expect(saved?.data()?['gate'], 'Gate 3');
      await finish(tester);
    });

    testWidgets('remove + revert to Student', (tester) async {
      await pumpApp(tester, location: volunteers);
      await tester.tap(find.byTooltip('Remove volunteer'));
      await settle(tester);
      expect(find.text('Remove Volunteer?'), findsOneWidget);
      await tester.tap(find.text('Yes, Remove').last);
      await run(tester);
      expect(find.text('Also revert role to Student?'), findsOneWidget);
      await tester.tap(find.text('Make Student').last);
      await run(tester);
      expect(find.text('Current Volunteers (0)'), findsOneWidget);
      expect(find.text('No volunteers yet'), findsOneWidget);
      final saved = await tester.runAsync(
        () => db.doc(FirestorePaths.user('vol')).get(),
      );
      expect(saved?.data()?['role'], 'student');
      await finish(tester);
    });

    testWidgets('card opens the performance page', (tester) async {
      await pumpApp(tester, location: volunteers);
      await tester.tap(find.text('Zainab Fatima'));
      await run(tester);
      await run(tester);
      expect(find.text('Duty Log'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone + web: no overflow', (tester) async {
      await pumpApp(tester, location: volunteers, size: small);
      await tester.tap(find.text('Add'));
      await settle(tester);
      expect(find.text('Quick Assign Gate'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
      await pumpApp(tester, location: volunteers, size: web);
      for (final t in [
        'Volunteers',
        'On Duty',
        'Scans Today',
        'Gates in Use',
      ]) {
        expect(find.text(t), findsWidgets);
      }
      expect(find.text('Add New Volunteer'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Volunteer Performance', () {
    final perf = RouteNames.organizerAssignment('ev_vol');

    testWidgets('header, duty, rings, log, chart', (tester) async {
      await pumpApp(tester, location: perf);
      expect(find.text('Zainab Fatima'), findsOneWidget);
      expect(find.text('On Duty'), findsOneWidget);
      expect(find.byType(ScanRing), findsNWidgets(4));
      expect(find.text('66.7%'), findsOneWidget);
      expect(find.text('Duty Log'), findsOneWidget);
      expect(find.text('On duty now'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Send Message'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Scan Activity (Today)'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('send message', (tester) async {
      await pumpApp(tester, location: perf);
      await tapText(tester, 'Send Message');
      await tester.enterText(find.byType(TextField).last, 'Go to Gate 2');
      await settle(tester, 3);
      await tester.tap(find.text('Send').last);
      await run(tester);
      expect(find.text('Message sent to Zainab Fatima'), findsOneWidget);
      final notes = await tester.runAsync(
        () => db.collection(FirestorePaths.notifications).get(),
      );
      expect(notes?.docs.single.data()['body'], 'Go to Gate 2');
      await finish(tester);
    });

    testWidgets('remove pops with true', (tester) async {
      popped = null;
      await pumpApp(tester, location: '/home');
      await tester.tap(find.text('Open performance'));
      await run(tester);
      await run(tester);
      await tapText(tester, 'Remove from Event');
      await tester.tap(find.text('Yes, Remove').last);
      await run(tester);
      await tester.tap(find.text('Keep Volunteer').last);
      await run(tester);
      await run(tester);
      expect(popped, isTrue);
      expect(find.text('Open performance'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone + web: no overflow', (tester) async {
      await pumpApp(tester, location: perf, size: small);
      await tester.scrollUntilVisible(
        find.text('Remove from Event'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
      await pumpApp(tester, location: perf, size: web);
      expect(find.text('Scan Activity (Today)'), findsOneWidget);
      await finish(tester);
    });
  });
}
