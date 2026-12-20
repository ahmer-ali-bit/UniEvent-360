import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unievent_360/core/router/route_open.dart';

void main() {
  GoRouter build() => GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => Scaffold(body: shell),
        branches: [
          for (final tab in ['home', 'tickets'])
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/$tab', builder: (_, _) => Text('tab $tab')),
              ],
            ),
        ],
      ),
      GoRoute(path: '/page', builder: (_, _) => const Text('page')),
    ],
  );

  Future<GoRouter> pump(WidgetTester tester) async {
    final router = build();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  String location(GoRouter r) =>
      r.routerDelegate.currentConfiguration.uri.toString();

  testWidgets('opening the tab already on screen does not crash', (
    tester,
  ) async {
    final router = await pump(tester);
    router.open('/home');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('tab home'), findsOneWidget);
    expect(router.canPop(), isFalse);
  });

  testWidgets('opening a tab from a pushed page does not crash', (
    tester,
  ) async {
    // e.g. Notification Center (pushed) → "Welcome" → role dashboard.
    final router = await pump(tester);
    router.open('/page');
    await tester.pumpAndSettle();
    router.open('/tickets');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(location(router), '/tickets');
    expect(router.canPop(), isFalse);
  });

  testWidgets('another tab is switched to, not stacked', (tester) async {
    final router = await pump(tester);
    router.open('/tickets');
    await tester.pumpAndSettle();
    expect(location(router), '/tickets');
    expect(router.canPop(), isFalse);
  });

  testWidgets('normal pages are pushed so Back returns', (tester) async {
    final router = await pump(tester);
    router.open('/page');
    await tester.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('tab home'), findsOneWidget);
  });

  testWidgets('context.openRoute uses the same rule', (tester) async {
    final router = await pump(tester);
    tester.element(find.text('tab home')).openRoute('/home');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(router.canPop(), isFalse);
  });
}
