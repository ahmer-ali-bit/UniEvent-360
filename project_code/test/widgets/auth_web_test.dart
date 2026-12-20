import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/features/auth/widgets/auth_layout.dart';

/// Web auth frame: navbar call-to-action, pitch column, back + step.
void main() {
  const pitch = 'Every campus event, one tap away.';

  Future<void> pump(WidgetTester tester, Size size, String initial) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, _) => const AuthLayout(child: Text('LOGIN')),
        ),
        GoRoute(
          path: '/register',
          builder: (_, _) =>
              const AuthLayout(showBack: true, child: Text('REGISTER')),
        ),
        GoRoute(
          path: '/verify-email',
          builder: (_, _) =>
              const AuthLayout(canPop: false, child: Text('VERIFY')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('login → "Create account" → register → "Log in" pops back', (
    tester,
  ) async {
    await pump(tester, const Size(1280, 800), '/login');
    expect(find.text(pitch), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.text('New to UniEvent 360?'), findsOneWidget);

    await tester.tap(find.text('Create account'));
    await settle(tester);
    expect(find.text('REGISTER'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Step 1 of 2')), findsOneWidget);

    await tester.tap(find.text('Log in'));
    await settle(tester);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('tablet: form only, no pitch column', (tester) async {
    await pump(tester, const Size(700, 1000), '/login');
    expect(find.text('LOGIN'), findsOneWidget);
    expect(find.text(pitch), findsNothing);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('locked step (verify) has no navbar action', (tester) async {
    await pump(tester, const Size(1280, 800), '/verify-email');
    expect(find.text('VERIFY'), findsOneWidget);
    expect(find.text('Log in'), findsNothing);
    expect(find.text('Create account'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Step 2 of 2')), findsOneWidget);
  });
}
