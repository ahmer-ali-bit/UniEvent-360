import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/widgets/clean_header.dart';

void main() {
  Widget page() => const Scaffold(
    body: CleanHeader(
      main: 'User',
      soft: 'Management',
      subtitle: 'Search, filter and manage every account',
      actions: [Icon(Icons.notifications_none_rounded)],
    ),
  );

  testWidgets('root page: title, subtitle, actions, no Back', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: page()));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('User Management'), findsOneWidget);
    expect(find.text('Search, filter and manage every account'), findsOne);
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pushed page: Back pops', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        navigatorKey: key,
        home: const Scaffold(body: Text('HOME')),
      ),
    );
    key.currentState!.push(MaterialPageRoute<void>(builder: (_) => page()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('User Management'), findsNothing);
  });
}
