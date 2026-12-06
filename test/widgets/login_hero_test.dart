import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/features/auth/widgets/login_hero.dart';

void main() {
  test('greeting follows the hour', () {
    String g(int h) => LoginHero.greetingFor(DateTime(2026, 1, 1, h)).$1;
    expect(g(6), 'Good morning');
    expect(g(13), 'Good afternoon');
    expect(g(18), 'Good evening');
    expect(g(23), 'Good night');
    expect(g(3), 'Good night');
  });

  for (final width in [300.0, 390.0, 600.0]) {
    testWidgets('hero fits at $width px (big text) + logo spins', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 400) * 2;
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: LoginHero(now: DateTime(2026, 1, 1, 19)),
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Good evening'), findsOneWidget);
      expect(find.text('UniEvent 360'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.bySemanticsLabel('UniEvent 360 logo'));
      await tester.pump(const Duration(milliseconds: 800));
      expect(tester.takeException(), isNull);

      // Remove the looping hero so no animation is left running.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
