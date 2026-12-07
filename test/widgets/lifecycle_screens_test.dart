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
import 'package:unievent_360/core/widgets/widgets.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/lifecycle_repository.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/features/events/screens/event_status_screen.dart';
import 'package:unievent_360/features/lifecycle/screens/cancel_event_screen.dart';
import 'package:unievent_360/features/lifecycle/screens/postpone_event_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/lifecycle_fakes.dart';
import '../helpers/notification_fakes.dart';

/// M22 — Postpone / Cancel request screens + Manage event on Event Status.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  // The screens use the real clock → dates relative to now.
  final now = DateTime.now();
  final soon = DateTime(now.year, now.month, now.day + 3, 10);

  EventModel event({
    EventStatus status = EventStatus.approved,
    DateTime? start,
    PendingChange? change,
  }) {
    final s = start ?? soon;
    return lifeEvent(status: status, change: change).copyWith(
      startAt: s,
      endAt: s.add(const Duration(hours: 3)),
      coverUrl: '',
      galleryUrls: const [],
    );
  }

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> flush(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await settle(tester);
  }

  Future<FakeFirebaseFirestore> pumpApp(
    WidgetTester tester, {
    required String push,
    EventModel? seed,
    Size size = phone,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = (await tester.runAsync(
      () => seedLifecycle(event: seed ?? event()),
    ))!;
    final prefs = await SharedPreferences.getInstance();
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    EventModel? extra(GoRouterState s) => switch (s.extra) {
      final EventModel e => e,
      _ => null,
    };
    final router = GoRouter(
      initialLocation: RouteNames.organizerDashboard,
      routes: [
        GoRoute(
          path: RouteNames.organizerDashboard,
          builder: (_, _) => stub('Dashboard page'),
        ),
        GoRoute(
          path: RouteNames.organizerStatusPattern,
          builder: (_, s) => EventStatusScreen(
            eventId: s.pathParameters['id']!,
            initial: extra(s),
          ),
        ),
        GoRoute(
          path: RouteNames.organizerPostponePattern,
          builder: (_, s) => PostponeEventScreen(
            eventId: s.pathParameters['id']!,
            initial: extra(s),
          ),
        ),
        GoRoute(
          path: RouteNames.organizerCancelPattern,
          builder: (_, s) => CancelEventScreen(
            eventId: s.pathParameters['id']!,
            initial: extra(s),
          ),
        ),
        GoRoute(
          path: RouteNames.organizerPreviewPattern,
          builder: (_, _) => stub('Preview page'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(
            value: FakeAuth()..signIn(approvalOrganizer),
          ),
          Provider.value(value: EventRepository(firestore: db)),
          Provider.value(value: VenueRepository(firestore: db)),
          Provider<LifecycleRepository?>.value(
            value: LifecycleRepository(firestore: db),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester, 2);
    router.push(push);
    await flush(tester);
    await flush(tester);
    return db;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Future<Map<String, dynamic>?> changeOf(
    WidgetTester tester,
    FakeFirebaseFirestore db,
  ) async {
    final snap = await tester.runAsync(
      () => db.doc(FirestorePaths.event('ai')).get(),
    );
    return snap?.data()?['pendingChange'] as Map<String, dynamic>?;
  }

  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  Future<void> reveal(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: list.first,
      );
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await reveal(tester, text);
    final f = find.text(text).last;
    await tester.ensureVisible(f);
    await settle(tester, 4);
    // The label's centre can sit under the sheet/row decoration it belongs
    // to; the tap still lands on the intended control, so keep it quiet.
    await tester.tap(f, warnIfMissed: false);
    await settle(tester, 4);
  }

  group('Postpone', () {
    testWidgets('phone: errors first, then venue + reason → request sent', (
      tester,
    ) async {
      final db = await pumpApp(
        tester,
        push: RouteNames.organizerPostpone('ai'),
      );
      expect(find.text('Schedule Change Notice'), findsOneWidget);
      expect(find.text('New Event Date'), findsOneWidget);
      expect(find.text('Anti-Clash Status'), findsOneWidget);

      await tapText(tester, 'Submit for Re-approval');
      expect(find.text('Pick a new date, time or venue'), findsWidgets);
      expect(find.text('Please give a reason'), findsOneWidget);

      await tapText(tester, 'Main Auditorium');
      expect(find.text('Choose venue'), findsOneWidget);
      expect(find.textContaining('too small'), findsOneWidget);
      await tapText(tester, 'Lecture Hall');
      await tester.pump(const Duration(milliseconds: 600));
      await flush(tester);
      expect(find.text('Venue Available'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).first,
        'Heavy rain is expected',
      );
      await settle(tester, 2);
      await tapText(tester, 'Submit for Re-approval');
      expect(find.text('Send for re-approval?'), findsOneWidget);
      await tapText(tester, 'Submit');
      await flush(tester);
      await flush(tester);
      expect(find.text('Dashboard page'), findsOneWidget);
      final c = await changeOf(tester, db);
      expect(c?['type'], 'postpone');
      expect(c?['newVenueName'], 'Lecture Hall');
      await finish(tester);
    });

    testWidgets('small phone + keyboard: no overflow', (tester) async {
      await pumpApp(
        tester,
        push: RouteNames.organizerPostpone('ai'),
        size: small,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await settle(tester, 4);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: form + schedule compare + steps', (tester) async {
      await pumpApp(
        tester,
        push: RouteNames.organizerPostpone('ai'),
        size: web,
      );
      expect(find.text('Schedule change'), findsOneWidget);
      expect(find.text('CURRENT'), findsOneWidget);
      expect(find.text('What happens next'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('a waiting request blocks the form', (tester) async {
      await pumpApp(
        tester,
        push: RouteNames.organizerPostpone('ai'),
        seed: event(
          change: PendingChange(
            type: PendingChangeType.cancel,
            reason: 'Venue Issue',
            requestedAt: now,
            requestedBy: 'org',
          ),
        ),
      );
      expect(find.textContaining('already waiting'), findsOneWidget);
      await reveal(tester, 'Submit for Re-approval');
      final btn = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Submit for Re-approval'),
      );
      expect(btn.onPressed, isNull);
      await finish(tester);
    });
  });

  group('Cancel', () {
    testWidgets('phone: reason + CANCEL → request sent', (tester) async {
      final db = await pumpApp(tester, push: RouteNames.organizerCancel('ai'));
      expect(find.text('Event Refund Policy'), findsOneWidget);
      expect(find.text('Confirmation Text'), findsOneWidget);

      await tapText(tester, 'Select a reason');
      await tapText(tester, 'Venue Issue');
      await tester.enterText(find.byType(TextField).last, 'CANCEL');
      await settle(tester, 4);
      await tapText(tester, 'Confirm Cancellation Request');
      await flush(tester);
      await flush(tester);
      expect(find.text('Dashboard page'), findsOneWidget);
      final c = await changeOf(tester, db);
      expect(c?['type'], 'cancel');
      expect(c?['reason'], 'Venue Issue');
      await finish(tester);
    });

    testWidgets('Keep Event Active goes back', (tester) async {
      final db = await pumpApp(tester, push: RouteNames.organizerCancel('ai'));
      await tapText(tester, 'Keep Event Active');
      await settle(tester);
      expect(find.text('Dashboard page'), findsOneWidget);
      expect(await changeOf(tester, db), isNull);
      await finish(tester);
    });

    testWidgets('small phone + web: no overflow, web shows impact', (
      tester,
    ) async {
      await pumpApp(
        tester,
        push: RouteNames.organizerCancel('ai'),
        size: small,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await settle(tester, 4);
      expect(tester.takeException(), isNull);
      await finish(tester);
      tester.view.resetViewInsets();

      await pumpApp(tester, push: RouteNames.organizerCancel('ai'), size: web);
      expect(find.text('Cancellation impact'), findsOneWidget);
      expect(find.text('After you submit'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Event Status', () {
    testWidgets('Manage event → Postpone opens the form', (tester) async {
      await pumpApp(tester, push: RouteNames.organizerStatus('ai'));
      expect(find.text('Manage event'), findsOneWidget);
      await tapText(tester, 'Postpone event');
      await flush(tester);
      expect(find.text('Schedule Change Notice'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('ended event → Mark as completed', (tester) async {
      final ended = now.subtract(const Duration(hours: 5));
      final db = await pumpApp(
        tester,
        push: RouteNames.organizerStatus('ai'),
        seed: event(start: ended),
      );
      await tapText(tester, 'Mark as completed');
      expect(find.text('Mark as completed?'), findsOneWidget);
      await tapText(tester, 'Mark Completed');
      await flush(tester);
      await flush(tester);
      final snap = await tester.runAsync(
        () => db.doc(FirestorePaths.event('ai')).get(),
      );
      expect(snap?.data()?['status'], 'completed');
      expect(find.text('Manage event'), findsNothing);
      await finish(tester);
    });

    testWidgets('cancelled event → refunds pending → Refund all now', (
      tester,
    ) async {
      final db = await pumpApp(
        tester,
        push: RouteNames.organizerStatus('ai'),
        seed: event(status: EventStatus.cancelled),
      );
      await flush(tester);
      expect(find.text('Refunds pending'), findsOneWidget);
      await tapText(tester, 'Refund all now');
      await flush(tester);
      await flush(tester);
      expect(find.text('Refunds complete'), findsOneWidget);
      final b = await tester.runAsync(
        () => db.doc(FirestorePaths.booking('ai_stu')).get(),
      );
      expect(b?.data()?['status'], 'refunded');
      await finish(tester);
    });
  });
}
