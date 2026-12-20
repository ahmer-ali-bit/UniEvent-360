import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/repositories/demo_support_backend.dart';
import 'package:unievent_360/features/support/screens/contact_support_screen.dart';
import 'package:unievent_360/features/support/screens/help_support_screen.dart';
import 'package:unievent_360/features/support/screens/live_chat_screen.dart';
import 'package:unievent_360/features/support/screens/report_issue_screen.dart';
import 'package:unievent_360/features/support/screens/support_inbox_screen.dart';
import 'package:unievent_360/features/support/screens/support_thread_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/support_provider.dart';

/// M02 Part 3 — Help & Support, Contact, Live Chat, Report an Issue and
/// the admin Support Inbox (phone + web), on the in-memory demo desk.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'UniEvent 360',
      packageName: 'com.example.unievent_360',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  const phone = Size(390, 844);
  const web = Size(1440, 900);

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpPage(
    WidgetTester tester,
    String path,
    Widget screen, {
    Size size = phone,
    UserRole role = UserRole.student,
    bool inFrame = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final auth = AuthProvider(minSplash: Duration.zero)..debugSignInAs(role);
    final router = GoRouter(
      initialLocation: path,
      routes: [
        GoRoute(
          path: path,
          builder: (_, _) => inFrame ? WebFrameScope(child: screen) : screen,
        ),
        GoRoute(
          path: '/system/support/:id',
          builder: (_, s) => Scaffold(body: Text('PAGE ${s.uri}')),
        ),
        GoRoute(
          path: '/help/:any',
          builder: (_, s) => Scaffold(body: Text('PAGE ${s.uri}')),
        ),
        GoRoute(
          path: '/:any',
          builder: (_, s) => Scaffold(body: Text('PAGE ${s.uri}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(
            create: (_) =>
                SupportProvider(auth: auth, demo: DemoSupportBackend()),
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

  /// Scrolls the main (vertical) list until [target] is on screen.
  Future<void> scrollTo(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await settle(tester, 3);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('Help & Support', () {
    testWidgets('phone: greeting, FAQ unfolds, contact options', (
      tester,
    ) async {
      await pumpPage(tester, RouteNames.help, const HelpSupportScreen());
      expect(find.textContaining('Hi Ahmer!'), findsOneWidget);
      expect(find.text('Frequently Asked Questions'), findsOneWidget);
      expect(find.textContaining('refunded automatically'), findsNothing);

      await tester.tap(find.text('Can I get a refund?'));
      await settle(tester);
      expect(find.textContaining('refunded automatically'), findsOneWidget);
      expect(find.text('Still stuck? Contact us'), findsOneWidget);

      await scrollTo(tester, find.text('Report an Issue'));
      for (final t in ['Live Chat', 'Email Us', 'Call Us', 'Report an Issue']) {
        expect(find.text(t), findsOneWidget);
      }
      await tester.tap(find.text('Live Chat'));
      await settle(tester);
      expect(find.text('PAGE ${RouteNames.helpChat}'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('search with no match offers Live Chat', (tester) async {
      await pumpPage(tester, RouteNames.help, const HelpSupportScreen());
      await tester.enterText(find.byType(TextField).first, 'zzzz');
      await settle(tester, 6);
      expect(find.text('No answers for "zzzz"'), findsOneWidget);
      expect(find.text('Ask support'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('staff see Support Inbox instead of Live Chat', (tester) async {
      await pumpPage(
        tester,
        RouteNames.help,
        const HelpSupportScreen(),
        role: UserRole.admin,
      );
      await scrollTo(tester, find.text('Support Inbox'));
      expect(find.text('Live Chat'), findsNothing);
      await finish(tester);
    });

    testWidgets('web: hero search, FAQ panel and contact grid', (tester) async {
      await pumpPage(
        tester,
        RouteNames.help,
        const HelpSupportScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('Frequently asked'), findsOneWidget);
      expect(find.text('Contact support'), findsAtLeast(1));
      expect(find.text('Help & Support'), findsAtLeast(1)); // sub-menu
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  testWidgets('Contact Support lists the 4 ways', (tester) async {
    await pumpPage(
      tester,
      RouteNames.helpContact,
      const ContactSupportScreen(),
    );
    expect(find.text("Choose how you'd like to reach us"), findsOneWidget);
    for (final t in [
      'Live Chat',
      'Email Support',
      'Call Support',
      'Report an Issue',
    ]) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('We typically reply within a few hours'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  group('Live Chat', () {
    testWidgets('send → bubble, typing dots, demo agent replies', (
      tester,
    ) async {
      await pumpPage(tester, RouteNames.helpChat, const LiveChatScreen());
      expect(find.textContaining('How can we help you today?'), findsOneWidget);
      expect(find.text('I want a refund'), findsOneWidget); // quick topic

      await tester.enterText(find.byType(TextField), 'Hello there');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await settle(tester, 5);
      expect(find.text('Hello there'), findsOneWidget);
      expect(find.text('I want a refund'), findsNothing); // topics gone
      expect(find.bySemanticsLabel('Support is typing'), findsOneWidget);

      await settle(tester, 15);
      expect(
        find.textContaining('A support team member will look'),
        findsOneWidget,
      );
      expect(find.textContaining('from support is helping you'), findsOne);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('📎 menu: photo, location, report — Cancel closes', (
      tester,
    ) async {
      await pumpPage(tester, RouteNames.helpChat, const LiveChatScreen());
      await tester.tap(find.byTooltip('Attach photo or location'));
      await settle(tester, 5);
      expect(find.text('Photo Library'), findsOneWidget);
      expect(find.text('Location'), findsOneWidget);
      expect(find.text('Report an issue'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester, 5);
      expect(find.text('Photo Library'), findsNothing);
      await finish(tester);
    });

    testWidgets('web: chat card + side panel', (tester) async {
      await pumpPage(
        tester,
        RouteNames.helpChat,
        const LiveChatScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('SUPPORT DESK'), findsOneWidget);
      expect(find.text('OTHER WAYS'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Report an Issue', () {
    testWidgets('validates, then sends with a celebration', (tester) async {
      await pumpPage(tester, RouteNames.helpReport, const ReportIssueScreen());
      await scrollTo(tester, find.text('Send Report'));
      await tester.tap(find.text('Send Report'));
      await settle(tester, 5);
      expect(find.text('Please describe the problem'), findsOneWidget);

      await tester.tap(find.text('Payment'));
      await tester.enterText(
        find.byType(TextFormField),
        'The payment page froze after I tapped Pay.',
      );
      await tester.tap(find.text('Send Report'));
      // PackageInfo's cached future lives outside the fake clock → let the
      // real event loop run once, then advance the fake one.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await settle(tester, 4);
      }
      expect(find.text('Report sent!'), findsOneWidget);
      expect(find.text('Open Live Chat'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: category grid + details section', (tester) async {
      await pumpPage(
        tester,
        RouteNames.helpReport,
        const ReportIssueScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Booking / ticket'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Support Inbox (admin)', () {
    testWidgets('phone: filters + opens a conversation page', (tester) async {
      await pumpPage(
        tester,
        RouteNames.systemSupport,
        const SupportInboxScreen(),
        role: UserRole.admin,
      );
      expect(find.text('Hamza Tariq'), findsOneWidget);
      expect(find.text('Open (2)'), findsOneWidget);
      expect(find.text('Bilal Ahmed'), findsNothing); // resolved
      expect(find.text('2 unread messages'), findsOneWidget);

      await tester.tap(find.text('Resolved (1)'));
      await settle(tester);
      expect(find.text('Bilal Ahmed'), findsOneWidget);

      await tester.tap(find.text('All (3)'));
      await settle(tester);
      await tester.tap(find.text('Hamza Tariq'));
      await settle(tester);
      expect(
        find.text('PAGE ${RouteNames.systemSupportChat('demo-chat-1')}'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: master-detail, reply and resolve', (tester) async {
      await pumpPage(
        tester,
        RouteNames.systemSupport,
        const SupportInboxScreen(),
        role: UserRole.admin,
        size: web,
        inFrame: true,
      );
      expect(find.text('Pick a conversation'), findsOneWidget);
      await tester.tap(find.text('Hamza Tariq'));
      await settle(tester);
      expect(find.textContaining('payment failed'), findsAtLeast(1));
      expect(find.text('Resolve'), findsOneWidget);
      expect(find.text('USER'), findsNothing);
      expect(find.text('EMAIL'), findsOneWidget); // details pane ≥ 1320

      await tester.enterText(find.byType(TextField).last, 'Checking now');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await settle(tester, 5);
      expect(find.text('Checking now'), findsOneWidget);

      await tester.tap(find.text('Resolve'));
      await settle(tester);
      expect(find.text('Marked as resolved by Ahmer Ali'), findsOneWidget);
      expect(find.text('Reopen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('phone thread page shows the chat + resolve icon', (
      tester,
    ) async {
      await pumpPage(
        tester,
        RouteNames.systemSupportChat('demo-chat-2'),
        const SupportThreadScreen(chatId: 'demo-chat-2'),
        role: UserRole.admin,
      );
      expect(find.text('Ayesha Khan'), findsOneWidget);
      expect(find.text('Great, thank you!'), findsOneWidget);
      expect(find.byTooltip('Mark as resolved'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
