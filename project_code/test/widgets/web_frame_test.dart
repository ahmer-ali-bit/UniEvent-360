import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/app.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/features/shell/web_frame.dart';

/// Web layout: pushed pages (Settings, Edit Profile, …) stay INSIDE the
/// web frame on wide screens, but stay full screen on phones.
void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({PrefKeys.onboardingDone: true});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> settle(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Boots the real app (no Firebase) and signs in as a student.
  Future<GoRouter Function()> bootStudent(
    WidgetTester tester,
    Size size,
  ) async {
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
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.ensureVisible(find.text('Developer preview'));
    await tester.tap(find.text('Developer preview'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text('Student'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Student'));
    await settle(tester);
    return () => GoRouter.of(tester.element(find.byType(Scaffold).first));
  }

  testWidgets('web: Settings opens inside the frame; back returns', (
    tester,
  ) async {
    final router = await bootStudent(tester, const Size(1440, 900));
    expect(find.byType(WebFrame), findsOneWidget);

    router().push('/settings');
    await settle(tester);
    // Students get the website navbar; back button sits in the page bar.
    expect(find.text('MENU'), findsNothing);
    expect(find.text('Explore'), findsWidgets);
    expect(find.byTooltip('Back  (Esc)'), findsOneWidget);
    expect(find.text('Event Reminders'), findsOneWidget);
    // The mobile app bar back arrow is hidden on web.
    expect(find.byTooltip('Back'), findsNothing);

    await tester.tap(find.byTooltip('Back  (Esc)'));
    await settle(tester);
    expect(find.text('No upcoming events'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('web: Esc goes back, Save moves into the top bar', (
    tester,
  ) async {
    final router = await bootStudent(tester, const Size(1440, 900));
    router().push('/profile/edit');
    await settle(tester);
    expect(find.text('Save'), findsOneWidget); // in the top bar

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('No upcoming events'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone: Settings stays a full-screen mobile page', (
    tester,
  ) async {
    final router = await bootStudent(tester, const Size(390, 844));
    router().push('/settings');
    await settle(tester);
    expect(find.byType(WebFrame), findsNothing);
    expect(find.text('MENU'), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
