import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/core/widgets/widgets.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/data/repositories/lifecycle_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';
import 'package:unievent_360/features/approvals/screens/admin_dashboard_screen.dart';
import 'package:unievent_360/features/approvals/screens/approvals_screen.dart';
import 'package:unievent_360/features/approvals/screens/event_review_screen.dart';
import 'package:unievent_360/features/approvals/widgets/approval_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

/// M25 — Admin Dashboard, Approvals and Review Event on a fake
/// Firestore, phone and web; zero overflow.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  /// Real-clock events (the screens use DateTime.now()).
  final day = DateTime.now().add(const Duration(days: 3));
  final start = DateTime(day.year, day.month, day.day, 10);
  EventModel pending(String id, String title, int hoursAgo) => pendingEvent(
    id,
    title: title,
    start: start,
    end: start.add(const Duration(hours: 3)),
    submitted: DateTime.now().subtract(Duration(hours: hoursAgo)),
  ).copyWith(coverUrl: '');

  final cancelRequest = changeEvent('c1', PendingChangeType.cancel).copyWith(
    coverUrl: '',
    startAt: start,
    endAt: start.add(const Duration(hours: 2)),
  );

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> flush(WidgetTester tester, [int steps = 12]) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester, steps);
  }

  Future<FakeFirebaseFirestore> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Size size = phone,
    bool inFrame = false,
    List<EventModel>? events,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = FakeFirebaseFirestore();
    await tester.runAsync(() async {
      await seedApprovalWorld(db);
      await seedEvents(
        db,
        events ??
            [pending('e1', 'Tech Fest 2026', 30), pending('e2', 'Art Show', 2)],
      );
    });
    final prefs = await SharedPreferences.getInstance();
    final auth = FakeAuth()..signIn(approvalAdmin);
    Widget framed(Widget w) => inFrame ? WebFrameScope(child: w) : w;
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => framed(screen)),
        GoRoute(
          path: '/a/review/:eventId',
          builder: (_, s) => framed(
            EventReviewScreen(eventId: s.pathParameters['eventId'] ?? ''),
          ),
        ),
        GoRoute(
          path: '/a/approvals',
          builder: (_, _) => const Scaffold(body: Text('APPROVALS TAB')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider.value(value: ApprovalRepository(firestore: db)),
          Provider.value(value: StatsRepository(firestore: db)),
          Provider<LifecycleRepository?>.value(
            value: LifecycleRepository(firestore: db),
          ),
          Provider<AdminUserRepository?>.value(
            value: AdminUserRepository(
              firestore: db,
              accounts: FakeStaffAccounts(),
            ),
          ),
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

  Future<String?> status(
    WidgetTester tester,
    FakeFirebaseFirestore db,
    String id,
  ) async {
    final s = await tester.runAsync(
      () => db.doc(FirestorePaths.event(id)).get(),
    );
    return s?.data()?['status'] as String?;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('Approvals tab', () {
    testWidgets('phone: oldest first, tabs, open review', (tester) async {
      await pumpScreen(tester, const ApprovalsScreen());
      expect(find.text('Event Approvals'), findsOneWidget);
      final cards = tester
          .widgetList<ApprovalEventCard>(find.byType(ApprovalEventCard))
          .map((c) => c.event.id)
          .toList();
      expect(cards, ['e1', 'e2']);
      expect(find.textContaining('Submitted'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('History'));
      await flush(tester);
      expect(find.text('No decisions yet'), findsOneWidget);
      await tester.tap(find.text('New (2)'));
      await flush(tester);
      await tester.tap(find.text('Tech Fest 2026'));
      await flush(tester);
      expect(find.text('Validation Checks'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('empty queue → all caught up', (tester) async {
      await pumpScreen(tester, const ApprovalsScreen(), events: const []);
      expect(find.text('All caught up!'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('web: hover table with Review buttons', (tester) async {
      await pumpScreen(
        tester,
        const ApprovalsScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('Event approvals'), findsOneWidget);
      expect(find.text('Organizer'), findsOneWidget);
      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Review'), findsNWidgets(2));
      expect(find.byType(ApprovalEventCard), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Review Event', () {
    testWidgets('reject → next event → all caught up', (tester) async {
      final db = await pumpScreen(
        tester,
        const EventReviewScreen(eventId: 'e1'),
      );
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.tap(find.text('Reject'));
      await settle(tester, 8);
      expect(find.text('Reject Event'), findsOneWidget);
      await tester.tap(find.text('Submit Rejection'));
      await settle(tester, 4);
      expect(find.text('Please give a reason'), findsOneWidget);
      await tester.tap(find.text('Venue Conflict'));
      await settle(tester, 2);
      await tester.ensureVisible(find.text('Submit Rejection'));
      await tester.tap(find.text('Submit Rejection'));
      await flush(tester);
      await flush(tester);
      expect(await status(tester, db, 'e1'), 'rejected');
      expect(find.text('1 of 1'), findsOneWidget);
      expect(find.text('Art Show'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Reject'));
      await settle(tester, 8);
      await tester.tap(find.text('Policy Violation'));
      await settle(tester, 2);
      await tester.ensureVisible(find.text('Submit Rejection'));
      await tester.tap(find.text('Submit Rejection'));
      await flush(tester);
      await flush(tester);
      expect(find.text('All caught up!'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('checks panel: missing cover blocks approval', (tester) async {
      await pumpScreen(tester, const EventReviewScreen(eventId: 'e1'));
      await tester.scrollUntilVisible(
        find.text('Validation Checks'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await settle(tester, 6);
      expect(find.text('Venue available (anti-clash passed)'), findsOneWidget);
      expect(find.text('Organizer verified'), findsOneWidget);
      expect(find.text('Required fields missing'), findsOneWidget);
      expect(find.text('1 blocking'), findsOneWidget);
      final approve = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Approve & Publish'),
      );
      expect(approve.onPressed, isNull);
      expect(find.text('Organizer Information'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('started event cannot be approved', (tester) async {
      final past = DateTime.now().subtract(const Duration(hours: 1));
      await pumpScreen(
        tester,
        const EventReviewScreen(eventId: 'late'),
        events: [
          pendingEvent(
            'late',
            start: past,
            end: past.add(const Duration(hours: 3)),
          ).copyWith(coverUrl: ''),
        ],
      );
      await settle(tester, 4);
      await tester.scrollUntilVisible(
        find.text('Start time has passed'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Start time has passed'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('change request: approve cancellation', (tester) async {
      final db = await pumpScreen(
        tester,
        const EventReviewScreen(eventId: 'c1'),
        events: [cancelRequest],
      );
      await tester.tap(find.text('Approve Cancellation'));
      await settle(tester, 6);
      expect(find.text('Approve cancellation?'), findsOneWidget);
      await tester.tap(find.text('Approve Cancellation').last);
      await flush(tester);
      await flush(tester);
      expect(await status(tester, db, 'c1'), 'cancelled');
      expect(find.textContaining('Cancelled by Sara Admin'), findsOneWidget);
      expect(
        find.text('Event cancelled · 0 bookings refunded'),
        findsOneWidget,
      );
      expect(find.text('Approve Cancellation'), findsNothing);
      await finish(tester);
    });

    testWidgets('change request: decline with a reason', (tester) async {
      final db = await pumpScreen(
        tester,
        const EventReviewScreen(eventId: 'c1'),
        events: [
          changeEvent('c1', PendingChangeType.cancel).copyWith(
            coverUrl: '',
            startAt: start,
            endAt: start.add(const Duration(hours: 2)),
          ),
        ],
      );
      expect(find.text('Change Request'), findsOneWidget);
      expect(find.text('Approve Cancellation'), findsOneWidget);
      await tester.tap(find.text('Decline'));
      await settle(tester, 8);
      await tester.enterText(
        find.byType(TextField).first,
        'Tickets are already sold out',
      );
      await tester.tap(find.text('Decline Request').last);
      await flush(tester);
      await flush(tester);
      final s = await tester.runAsync(
        () => db.doc(FirestorePaths.event('c1')).get(),
      );
      expect(s?.data()?['pendingChange'], isNull);
      expect(
        find.textContaining('Tickets are already sold out'),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('web: side panel, ‹ › and arrow keys', (tester) async {
      await pumpScreen(
        tester,
        const EventReviewScreen(eventId: 'e1'),
        size: web,
        inFrame: true,
      );
      expect(find.text('Validation Checks'), findsOneWidget);
      expect(find.text('Organizer Information'), findsOneWidget);
      expect(find.byTooltip('Next (→)'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await flush(tester);
      expect(find.text('2 of 2'), findsOneWidget);
      expect(find.text('Art Show'), findsWidgets);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pumpScreen(
        tester,
        const EventReviewScreen(eventId: 'e1'),
        size: small,
      );
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Organizer Information', () {
    Future<void> pumpCard(WidgetTester tester, UserModel u) async {
      tester.view.physicalSize = small;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrganizerInfoCard(
                organizer: u,
                fallbackName: u.name,
                loading: false,
              ),
            ),
          ),
        ),
      );
      await settle(tester, 4);
    }

    test('prettyPhone', () {
      expect(OrganizerInfoCard.prettyPhone('+923001234567'), '+92 300 1234567');
      expect(OrganizerInfoCard.prettyPhone('12345'), '12345');
    });

    testWidgets('review shows the number: call, WhatsApp, copy', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpScreen(tester, const EventReviewScreen(eventId: 'e1'));
      await tester.scrollUntilVisible(
        find.text('+92 300 1234567'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await settle(tester, 6);
      expect(find.byTooltip('WhatsApp'), findsOneWidget);
      await tester.tap(find.byTooltip('Copy number'));
      await settle(tester, 4);
      expect(copied, '+923001234567');
      expect(find.text('Number copied'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('missing phone → "not added", no actions', (tester) async {
      await pumpCard(tester, approvalOrganizer.copyWith(phone: ''));
      expect(find.text('Phone number not added'), findsOneWidget);
      expect(find.byTooltip('WhatsApp'), findsNothing);
      expect(find.byTooltip('Copy email'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Admin Dashboard', () {
    testWidgets('phone: banner, KPIs, actions, activity, live', (tester) async {
      await pumpScreen(tester, const AdminDashboardScreen());
      expect(find.text('Admin Dashboard'), findsOneWidget);
      expect(find.text('2 events awaiting your approval'), findsOneWidget);
      expect(find.text('Total Users'), findsOneWidget);
      expect(find.text('Pending Approvals'), findsOneWidget);
      expect(find.text('Quick Actions'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No live events right now'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Recent Activity'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('banner opens Approvals', (tester) async {
      await pumpScreen(tester, const AdminDashboardScreen());
      await tester.tap(find.text('2 events awaiting your approval'));
      await settle(tester);
      expect(find.text('APPROVALS TAB'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone + web: no overflow', (tester) async {
      await pumpScreen(tester, const AdminDashboardScreen(), size: small);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await finish(tester);

      await pumpScreen(
        tester,
        const AdminDashboardScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.textContaining('Welcome back'), findsOneWidget);
      expect(find.text('Revenue (This Month)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
