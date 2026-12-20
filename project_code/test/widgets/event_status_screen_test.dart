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
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/features/events/screens/event_status_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

/// M19 — Event Status: live timeline, status cards, phone + web.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);
  final org = testUser('org', UserRole.organizer, name: 'Ali Organizer');

  // Real clock (the screen uses DateTime.now()); no cover → no network.
  final soon = DateTime.now().add(const Duration(days: 3));
  final sent = DateTime.now().subtract(const Duration(hours: 1));
  EventModel event(EventStatus s) =>
      testEvent(
        'e1',
        status: s,
        start: soon,
        end: soon.add(const Duration(hours: 3)),
      ).copyWith(
        coverUrl: '',
        statusHistory: [
          StatusHistoryEntry(
            status: EventStatus.pending,
            at: sent,
            byUid: 'org',
            byName: 'Ali Organizer',
          ),
        ],
      );

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> flush(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester);
  }

  Future<FakeFirebaseFirestore> pumpApp(
    WidgetTester tester, {
    EventStatus status = EventStatus.pending,
    Size size = phone,
    bool inFrame = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = FakeFirebaseFirestore();
    await tester.runAsync(() => seedEvents(db, [event(status)]));
    final prefs = await SharedPreferences.getInstance();
    Widget frame(Widget w) => inFrame ? WebFrameScope(child: w) : w;
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      initialLocation: RouteNames.organizerStatus('e1'),
      routes: [
        GoRoute(
          path: RouteNames.organizerStatusPattern,
          builder: (_, s) =>
              frame(EventStatusScreen(eventId: s.pathParameters['id']!)),
        ),
        GoRoute(
          path: RouteNames.organizerEditEventPattern,
          builder: (_, _) => stub('Edit page'),
        ),
        GoRoute(
          path: RouteNames.organizerPreviewPattern,
          builder: (_, _) => stub('Preview page'),
        ),
        GoRoute(
          path: RouteNames.organizerReportPattern,
          builder: (_, _) => stub('Report page'),
        ),
        GoRoute(
          path: RouteNames.organizerDashboard,
          builder: (_, _) => stub('Dashboard page'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(
            value: FakeAuth()..signIn(org),
          ),
          Provider.value(value: EventRepository(firestore: db)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await flush(tester);
    await flush(tester);
    return db;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  testWidgets('phone: pending → admin rejects live → Edit & Resubmit', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    expect(find.text('Event Status'), findsOneWidget);
    expect(find.text('AI Innovation Summit'), findsOneWidget);
    expect(find.text('Submitted'), findsOneWidget);
    expect(find.text('Admin Decision'), findsOneWidget);
    expect(find.text('Not reached yet'), findsOneWidget);
    expect(find.text('Status: Pending Approval'), findsOneWidget);
    expect(find.textContaining('Expected decision within'), findsOneWidget);

    await tester.runAsync(
      () => db.doc(FirestorePaths.event('e1')).update({
        'status': 'rejected',
        'rejectionReason': 'Venue capacity is too small',
        'adminFeedback': 'Try the Main Hall instead.',
        'statusHistory': [
          ...event(EventStatus.pending).statusHistory.map((h) => h.toMap()),
          StatusHistoryEntry(
            status: EventStatus.rejected,
            at: DateTime.now(),
            byUid: 'adm',
            byName: 'Sara Admin',
            note: 'Venue capacity is too small',
          ).toMap(),
        ],
      }),
    );
    await flush(tester);
    expect(
      find.text('Your event was not approved — see why below'),
      findsOneWidget,
    );
    expect(find.text('Rejected'), findsWidgets);
    expect(find.text('Reason from Admin:'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Admin Feedback'),
      300,
      scrollable: list.first,
    );
    expect(find.text('Try the Main Hall instead.'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Edit & Resubmit'),
      -200,
      scrollable: list.first,
    );
    await tester.tap(find.text('Edit & Resubmit'));
    await settle(tester);
    expect(find.text('Edit page'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('phone: approved → View as Student opens the preview', (
    tester,
  ) async {
    await pumpApp(tester, status: EventStatus.approved);
    expect(find.text('Your event is live'), findsOneWidget);
    expect(find.text('Not reached yet'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('View as Student'),
      200,
      scrollable: list.first,
    );
    await tester.tap(find.text('View as Student'));
    await settle(tester);
    expect(find.text('Preview page'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('web: two columns with details + actions', (tester) async {
    await pumpApp(tester, size: web, inFrame: true);
    expect(find.text('Approval progress'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Event details'), findsOneWidget);
    expect(find.text('Preview event page'), findsOneWidget);
    expect(find.text('Edit event'), findsOneWidget);
    expect(find.text('Status: Pending Approval'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('small phone: no overflow; missing event → not found', (
    tester,
  ) async {
    final db = await pumpApp(tester, size: small);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => db.doc(FirestorePaths.event('e1')).delete());
    await flush(tester);
    expect(find.text('Event not found'), findsOneWidget);
    await tester.tap(find.text('Back to dashboard'));
    await settle(tester);
    expect(find.text('Dashboard page'), findsOneWidget);
    await finish(tester);
  });
}
