import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/features/notifications/screens/notification_center_screen.dart';
import 'package:unievent_360/features/notifications/widgets/notification_bell_button.dart';
import 'package:unievent_360/features/notifications/widgets/notification_permission_prompt.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/notification_provider.dart';

import '../helpers/notification_fakes.dart';

/// M03 — Notification Center (phone + web), bell badge, permission prompt
/// (demo data: 6 items, 3 unread).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const web = Size(1440, 900);

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<NotificationProvider> pumpPage(
    WidgetTester tester,
    Widget screen, {
    Size size = phone,
    bool inFrame = false,
    FakeLocalNotifications? local,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final auth = AuthProvider(minSplash: Duration.zero)
      ..debugSignInAs(UserRole.student);
    final notifications = NotificationProvider(
      auth: auth,
      prefs: prefs,
      local: local ?? FakeLocalNotifications(ready: false),
    );
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(
          path: '/start',
          builder: (_, _) => inFrame ? WebFrameScope(child: screen) : screen,
        ),
        GoRoute(
          path: '/:a/:b',
          builder: (_, s) => Scaffold(body: Text('PAGE ${s.uri}')),
        ),
        GoRoute(
          path: '/:a',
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
          ChangeNotifierProvider.value(value: notifications),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
    return notifications;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('phone', () {
    testWidgets('design: chips, cards, swipe hint', (tester) async {
      await pumpPage(tester, const NotificationCenterScreen());
      for (final t in ['All', 'Bookings', 'Events']) {
        expect(find.text(t), findsOneWidget);
      }
      expect(find.text('Mark all read'), findsOneWidget);
      expect(find.text('Leave Now!'), findsOneWidget);
      expect(find.text('Booking Confirmed'), findsOneWidget);
      expect(find.text('Event Reminder'), findsOneWidget);
      expect(find.text('Notifications are off'), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('filter chips narrow the list', (tester) async {
      await pumpPage(tester, const NotificationCenterScreen());
      await tester.ensureVisible(find.text('Reminders'));
      await settle(tester, 4);
      await tester.tap(find.text('Reminders'));
      await settle(tester);
      expect(find.text('Leave Now!'), findsOneWidget);
      expect(find.text('Event Reminder'), findsOneWidget);
      expect(find.text('Booking Confirmed'), findsNothing);

      await tester.ensureVisible(find.text('System'));
      await settle(tester, 4);
      await tester.tap(find.text('System'));
      await settle(tester);
      expect(find.text('Your Role Changed'), findsOneWidget);
      expect(find.text('Leave Now!'), findsNothing);

      await tester.ensureVisible(find.text('Events'));
      await settle(tester, 4);
      await tester.tap(find.text('Events'));
      await settle(tester);
      expect(find.text('Event Approved'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('mark all read → toast, button disabled', (tester) async {
      final n = await pumpPage(tester, const NotificationCenterScreen());
      expect(n.unreadCount, 3);
      await tester.tap(find.text('Mark all read'));
      await settle(tester);
      expect(n.unreadCount, 0);
      expect(find.text("You're all caught up!"), findsOneWidget);
      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Mark all read'),
      );
      expect(btn.onPressed, isNull);
      await finish(tester);
    });

    testWidgets('swipe left deletes with Undo', (tester) async {
      final n = await pumpPage(tester, const NotificationCenterScreen());
      await tester.drag(find.text('Leave Now!'), const Offset(-500, 0));
      await settle(tester);
      expect(find.text('Leave Now!'), findsNothing);
      expect(find.text('Notification deleted'), findsOneWidget);
      expect(n.items, hasLength(5));

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(n.items, hasLength(6));
      expect(find.text('Leave Now!'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('tap opens the page and marks it read', (tester) async {
      final n = await pumpPage(tester, const NotificationCenterScreen());
      await tester.tap(find.text('Booking Confirmed'));
      await settle(tester);
      expect(find.text('PAGE /ticket/demo-ticket'), findsOneWidget);
      expect(n.unreadCount, 2);
      await finish(tester);
    });

    testWidgets('Clear all (confirm) → empty state', (tester) async {
      await pumpPage(tester, const NotificationCenterScreen());
      await tester.tap(find.byTooltip('More'));
      await settle(tester);
      await tester.tap(find.text('Clear all'));
      await settle(tester);
      expect(find.text('Clear all notifications?'), findsOneWidget);
      await tester.tap(find.text('Clear all').last);
      await settle(tester);
      expect(find.text('No notifications yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('permission off → banner', (tester) async {
      await pumpPage(
        tester,
        const NotificationCenterScreen(),
        local: FakeLocalNotifications(),
      );
      expect(find.text('Notifications are off'), findsOneWidget);
      expect(find.text('Turn on'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pumpPage(
        tester,
        const NotificationCenterScreen(),
        size: const Size(320, 568),
        local: FakeLocalNotifications(),
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('web', () {
    testWidgets('sidebar filters with counts + list header', (tester) async {
      final n = await pumpPage(
        tester,
        const NotificationCenterScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('All notifications'), findsOneWidget);
      expect(find.text('3 unread'), findsOneWidget);
      expect(find.text('Leave Now!'), findsOneWidget);
      // Actions live in the sidebar, not the top bar.
      expect(find.byType(TextButton), findsNothing);

      await tester.tap(find.text('Reminders'));
      await settle(tester);
      expect(find.text('Reminders notifications'), findsOneWidget);
      expect(find.text('Booking Confirmed'), findsNothing);

      await tester.tap(find.text('Mark all read'));
      await settle(tester);
      expect(n.unreadCount, 0);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('hover row → quick delete', (tester) async {
      final n = await pumpPage(
        tester,
        const NotificationCenterScreen(),
        size: web,
        inFrame: true,
      );
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.text('Leave Now!')));
      await settle(tester, 4);
      await tester.tap(find.byTooltip('Delete').first);
      await settle(tester);
      expect(n.items, hasLength(5));
      expect(find.text('Notification deleted'), findsOneWidget);
      await finish(tester);
    });
  });

  group('bell + permission prompt', () {
    testWidgets('bell shows the unread count and opens the center', (
      tester,
    ) async {
      final n = await pumpPage(
        tester,
        Scaffold(appBar: AppBar(actions: const [NotificationBellButton()])),
      );
      expect(find.text('3'), findsOneWidget);
      n.markAllRead();
      await settle(tester);
      expect(find.text('3'), findsNothing);
      await tester.tap(find.byTooltip('Notifications'));
      await settle(tester);
      expect(find.text('PAGE ${RouteNames.notifications}'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('asks once; "Not now" is remembered', (tester) async {
      await pumpPage(
        tester,
        const NotificationPermissionPrompt(child: Scaffold()),
        local: FakeLocalNotifications(),
      );
      await settle(tester);
      expect(find.text('Stay in the loop'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      expect(find.text('Stay in the loop'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(PrefKeys.notifPermissionAsked), isTrue);
      await finish(tester);
    });

    testWidgets('"Allow" grants permission', (tester) async {
      final local = FakeLocalNotifications();
      final n = await pumpPage(
        tester,
        const NotificationPermissionPrompt(child: Scaffold()),
        local: local,
      );
      await settle(tester);
      await tester.tap(find.text('Allow'));
      await settle(tester);
      expect(local.granted, isTrue);
      expect(n.permissionGranted, isTrue);
      await finish(tester);
    });
  });
}
