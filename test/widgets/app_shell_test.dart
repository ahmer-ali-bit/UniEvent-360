import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/app.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/widgets.dart';
import 'package:unievent_360/features/shell/boot_splash_screen.dart';
import 'package:unievent_360/features/shell/web_frame.dart';

/// Boots the real app (without Firebase) and walks through the shells.
void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({PrefKeys.onboardingDone: true});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> boot(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<SharedPreferences>.value(value: prefs),
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
        ],
        child: const UniEventApp(),
      ),
    );
    await tester.pump();
    expect(find.byType(BootSplashScreen), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900)); // auth stub finishes
    await tester.pump(const Duration(milliseconds: 600)); // page transition
    expect(find.text('Welcome back.'), findsOneWidget);
    // Role chips live in the collapsed debug "Developer preview" section.
    await tester.ensureVisible(find.text('Developer preview'));
    await tester.tap(find.text('Developer preview'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text('Super Admin'));
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Final opacity of the tab that contains [text] (0 = hidden).
  double shown(WidgetTester tester, String text) => tester
      .widgetList<FadeTransition>(
        find.ancestor(
          of: find.text(text),
          matching: find.byType(FadeTransition),
        ),
      )
      .fold(1.0, (v, f) => v * f.opacity.value);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('phone: splash → login → student shell → tab switch', (
    tester,
  ) async {
    await boot(tester, const Size(390, 844));
    await tester.tap(find.text('Student'));
    await settle(tester);
    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.text('No upcoming events'), findsOneWidget);

    await tester.tap(find.byTooltip('Saved')); // inactive tabs are icon-only
    await settle(tester);
    expect(find.text('No bookmarks yet.'), findsOneWidget);
    expect(shown(tester, 'No bookmarks yet.'), 1);
    expect(shown(tester, 'No upcoming events'), 0);

    // Going back to a lower tab must hide the old one (it used to stay on top).
    await tester.tap(find.byTooltip('Home'));
    await settle(tester);
    expect(shown(tester, 'No upcoming events'), 1);
    expect(shown(tester, 'No bookmarks yet.'), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet: navigation rail for volunteer', (tester) async {
    await boot(tester, const Size(800, 1100));
    await tester.tap(find.text('Volunteer'));
    await settle(tester);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Scanner unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow desktop auto-collapses dashboard sidebar', (
    tester,
  ) async {
    WebFrame.sidebarCollapsed.value = null;
    addTearDown(() => WebFrame.sidebarCollapsed.value = null);
    await boot(tester, const Size(1100, 900));
    await tester.tap(find.text('Admin'));
    await settle(tester);

    expect(find.byTooltip('Expand sidebar (Ctrl+B)'), findsOneWidget);
    expect(find.text('MENU'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Expand sidebar (Ctrl+B)'));
    await settle(tester);
    expect(find.text('MENU'), findsOneWidget);
    expect(find.byTooltip('Collapse sidebar (Ctrl+B)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('web: sidebar + top bar for super admin, then sign out', (
    tester,
  ) async {
    await boot(tester, const Size(1440, 900));
    await tester.tap(find.text('Super Admin'));
    await settle(tester);
    expect(find.text('MENU'), findsOneWidget);
    expect(find.text('Preview mode'), findsOneWidget);
    expect(find.text('Quick Actions'), findsOneWidget);

    await tester.tap(find.text('Audit'));
    await settle(tester);
    expect(find.text('Audit Logs'), findsWidgets);
    expect(find.text('Logs cannot be edited or deleted'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign out'));
    await settle(tester);
    expect(find.text('Welcome back.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('web: admin sidebar shows SYSTEM links that open system pages', (
    tester,
  ) async {
    await boot(tester, const Size(1440, 900));
    await tester.tap(find.text('Admin'));
    await settle(tester);
    expect(find.text('SYSTEM'), findsOneWidget);
    await tester.tap(find.text('System settings'));
    await settle(tester);
    expect(find.text('PAYMENT MODE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
