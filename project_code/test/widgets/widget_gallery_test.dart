import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/features/dev/widget_gallery_screen.dart';

/// Renders the whole gallery on small phone / big phone / tablet in light and
/// dark mode. Any RenderFlex overflow fails the test.
void main() {
  final sizes = <String, Size>{
    'small phone': const Size(320, 640),
    'phone': const Size(390, 844),
    'tablet': const Size(820, 1180),
  };

  final cases = <(String, Size, bool, double)>[
    for (final dark in [false, true])
      for (final e in sizes.entries) (e.key, e.value, dark, 1.0),
    ('small phone big text', sizes['small phone']!, false, 1.3),
    ('phone big text', sizes['phone']!, true, 1.3),
  ];

  for (final (name, size, dark, textScale) in cases) {
    {
      testWidgets(
        'gallery renders without overflow – $name ${dark ? 'dark' : 'light'}',
        (tester) async {
          SharedPreferences.setMockInitialValues({
            'theme_mode': dark ? 'dark' : 'light',
          });
          final prefs = await SharedPreferences.getInstance();
          tester.view.physicalSize = size * 2;
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);

          final errors = <String>[];
          final oldOnError = FlutterError.onError;
          FlutterError.onError = (d) =>
              errors.add(d.toString().split('◢◤').first);

          await tester.pumpWidget(
            ChangeNotifierProvider(
              create: (_) => ThemeProvider(prefs),
              child: Builder(
                builder: (context) => MaterialApp(
                  theme: AppTheme.light(),
                  darkTheme: AppTheme.dark(),
                  themeMode: context.watch<ThemeProvider>().mode,
                  home: const WidgetGalleryScreen(),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));

          // Scroll through the whole list so every section gets built.
          final list = find.byType(Scrollable).first;
          for (var i = 0; i < 40; i++) {
            await tester.drag(list, const Offset(0, -500));
            await tester.pump(const Duration(milliseconds: 200));
          }
          FlutterError.onError = oldOnError;
          expect(errors, isEmpty, reason: errors.join('\n-----\n'));

          // Dispose (stops countdown timers).
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        },
      );
    }
  }
}
