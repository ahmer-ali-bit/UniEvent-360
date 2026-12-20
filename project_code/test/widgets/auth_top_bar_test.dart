import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/features/auth/widgets/auth_layout.dart';

/// The auth top bar: step capsule from the route, back button, theme switch.
void main() {
  Future<ThemeProvider> pump(WidgetTester tester, String initial) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final theme = ThemeProvider(prefs);
    tester.view.physicalSize = const Size(320, 568) * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);

    Widget page(String text, {bool back = true}) => AuthLayout(
      showBack: back,
      child: Column(
        children: [
          Text(text),
          const SizedBox(height: 1200), // long enough to scroll
        ],
      ),
    );

    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(path: '/login', builder: (_, _) => page('LOGIN', back: false)),
        GoRoute(path: '/register', builder: (_, _) => page('REGISTER')),
        GoRoute(path: '/verify-email', builder: (_, _) => page('VERIFY')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: theme,
        child: Consumer<ThemeProvider>(
          builder: (_, t, _) => MaterialApp.router(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: t.mode,
            routerConfig: router,
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return theme;
  }

  testWidgets('register shows "Step 1 of 2" capsule + back button', (
    tester,
  ) async {
    await pump(tester, '/register');
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('verify shows the final step (2/2)', (tester) async {
    await pump(tester, '/verify-email');
    expect(find.text('Verify email'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
  });

  testWidgets('login: no back/step; theme switch toggles dark', (tester) async {
    final theme = await pump(tester, '/login');
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.text('1/2'), findsNothing);

    await tester.tap(find.byTooltip('Dark mode'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(theme.mode, ThemeMode.dark);
    expect(find.byTooltip('Light mode'), findsOneWidget);
  });

  testWidgets('back button pops to the previous page', (tester) async {
    await pump(tester, '/login');
    GoRouter.of(tester.element(find.text('LOGIN'))).push('/register');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('REGISTER'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('REGISTER'), findsNothing);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('scrolling fades the mini brand into the bar', (tester) async {
    await pump(tester, '/login');
    Opacity brand() => tester.widget<Opacity>(
      find
          .ancestor(
            of: find.text('UniEvent 360'),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(brand().opacity, 0);
    await tester.drag(find.text('LOGIN'), const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 300));
    expect(brand().opacity, greaterThan(0.9));
  });
}
