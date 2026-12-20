import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/widgets.dart';
import 'package:unievent_360/features/discovery/logic/search_filter_state.dart';
import 'package:unievent_360/features/discovery/screens/search_screen.dart';
import 'package:unievent_360/features/discovery/screens/student_home_screen.dart';
import 'package:unievent_360/features/discovery/widgets/filter_panel.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/discovery_provider.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';

/// M05 — Student Home, Explore and Search (phone + web).
void main() {
  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  final events = [
    disco(
      'ai',
      title: 'AI & ML Workshop',
      tags: ['ai_ml'],
      start: nov(6),
      bookings: 30,
    ),
    disco(
      'hack',
      title: 'Hackathon Kickoff',
      category: 'hackathon',
      start: nov(3, 15),
      bookmarks: 2,
    ),
    disco(
      'night',
      title: 'Cultural Night',
      category: 'cultural',
      start: nov(20),
      free: true,
    ),
    disco(
      'fair',
      title: 'IT Career Fair',
      level: EventLevel.department,
      dept: 'IT',
      faculty: 'FOC',
      start: nov(7),
    ),
    disco('fest', title: 'Spring Fest', start: nov(25)),
  ];

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    required String location,
    Size size = phone,
    List<String> tags = const ['ai_ml'],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = FakeAuth()..signIn(student(tags: tags));
    final repo = FakeDiscoveryRepository()..emit(events);
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.studentHome,
          builder: (_, _) => const StudentHomeScreen(),
        ),
        GoRoute(
          path: RouteNames.studentExplore,
          builder: (_, _) => const SearchScreen(explore: true),
        ),
        GoRoute(
          path: RouteNames.search,
          builder: (_, s) => SearchScreen(
            query: s.uri.queryParameters['q'] ?? '',
            preset: DiscoveryPreset.parse(s.uri.queryParameters['preset']),
            category: s.uri.queryParameters['cat'],
          ),
        ),
        GoRoute(
          path: RouteNames.eventPattern,
          builder: (_, s) => stub('Event ${s.pathParameters['id']}'),
        ),
        GoRoute(
          path: RouteNames.interests,
          builder: (_, _) => stub('Interests page'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(
            create: (_) => DiscoveryProvider(
              auth: auth,
              repository: repo,
              clock: () => discoNow,
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester, 20);
  }

  /// Disposes the tree so carousel / countdown timers stop.
  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(f, 300, scrollable: vertical.first);
    await settle(tester, 6);
  }

  Future<void> expectCount(WidgetTester tester, int n) async {
    await settle(tester, 15);
    expect(rich('$n ${n == 1 ? 'event' : 'events'} found'), findsOneWidget);
  }

  group('Home', () {
    testWidgets('phone: greeting, every section, search + See all', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.studentHome);
      expect(find.text('Ahmer'), findsOneWidget);
      expect(find.text('Good morning'), findsOneWidget);
      for (final title in [
        'For You',
        'Trending Now',
        'Happening Today',
        'This Week',
        'Coming Soon',
        'Your Department (IT)',
        'Recommended for You',
      ]) {
        await scrollTo(tester, rich(title).first);
        expect(rich(title), findsWidgets);
      }

      await tester.drag(vertical.first, const Offset(0, 4000));
      await settle(tester);
      await tester.tap(find.byType(AppSearchBar));
      await settle(tester);
      expect(find.byType(SearchScreen), findsOneWidget);
      await expectCount(tester, 5);

      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.text('See all').first);
      await settle(tester);
      expect(find.widgetWithText(InputChip, 'For You'), findsOneWidget);
      await expectCount(tester, 1);
      await finish(tester);
    });

    testWidgets('small phone without interests: pick card, no overflow', (
      tester,
    ) async {
      await pumpApp(
        tester,
        location: RouteNames.studentHome,
        size: small,
        tags: const [],
      );
      expect(find.text('Pick your interests'), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await tester.drag(vertical.first, const Offset(0, -500));
        await settle(tester, 4);
      }
      expect(rich('Recommended for You'), findsWidgets);
      final card = find.text('Hackathon Kickoff').first;
      await tester.ensureVisible(card);
      await settle(tester, 4);
      await tester.tap(card);
      await settle(tester);
      expect(find.text('Event hack'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('web: featured carousel, side rail, category tiles', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.studentHome, size: web);
      expect(find.text('Explore all events'), findsOneWidget);
      expect(find.text('At a glance'), findsOneWidget);
      expect(find.text('Today on campus'), findsOneWidget);
      expect(find.text('View details'), findsWidgets);
      await settle(tester, 70); // carousel auto-advances safely

      await tester.tap(find.byTooltip('Browse Hackathon events'));
      await settle(tester);
      expect(find.byType(SearchScreen), findsOneWidget);
      await expectCount(tester, 1);
      await finish(tester);
    });
  });

  group('Search / Explore', () {
    testWidgets('phone search: filter sheet, chips, clear, query, open', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.search);
      await expectCount(tester, 5);

      await tester.tap(find.byTooltip('Filters'));
      await settle(tester);
      final sheet = find.byType(BottomSheet);
      await tester.tap(
        find.descendant(of: sheet, matching: find.text('Free')).first,
      );
      await settle(tester, 4);
      expect(find.text('Apply Filters (1 event)'), findsOneWidget);
      await tester.tap(find.text('Apply Filters (1 event)'));
      await settle(tester);
      await expectCount(tester, 1);
      expect(find.widgetWithText(InputChip, 'Free'), findsOneWidget);

      await tester.tap(find.text('Clear all'));
      await expectCount(tester, 5);

      await tester.enterText(find.byType(TextField), 'hack');
      await expectCount(tester, 1);
      await tester.tap(find.text('Hackathon Kickoff'));
      await settle(tester);
      expect(find.text('Event hack'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('phone explore: categories, sort, no back button', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.studentExplore);
      expect(rich('Explore events.'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      await expectCount(tester, 5);

      final pills = find.byType(PillChipBar<String>);
      await tester.tap(
        find.descendant(of: pills, matching: find.text('Workshop')),
      );
      await expectCount(tester, 3);
      await tester.tap(find.descendant(of: pills, matching: find.text('All')));
      await expectCount(tester, 5);

      await tester.tap(find.byTooltip('Sort results'));
      await settle(tester);
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<SortOption>, 'Popularity'),
      );
      await settle(tester);
      expect(find.text('Popularity'), findsOneWidget);

      await tester.tap(find.byTooltip('Map view'));
      await settle(tester);
      expect(find.byTooltip('List view'), findsOneWidget);
      await tester.tap(find.byTooltip('List view'));
      await settle(tester);
      expect(find.text('AI & ML Workshop'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone search with keyboard: no overflow', (
      tester,
    ) async {
      await pumpApp(tester, location: RouteNames.search, size: small);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester, 15);
      expect(find.text('No events found'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('web: live filter panel, reset, list view', (tester) async {
      await pumpApp(tester, location: RouteNames.search, size: web);
      final panel = find.byType(FilterPanel);
      expect(panel, findsOneWidget);
      await expectCount(tester, 5);

      await tester.tap(
        find.descendant(of: panel, matching: find.text('Free')).first,
      );
      await expectCount(tester, 1);
      await tester.tap(find.text('Reset'));
      await expectCount(tester, 5);

      await tester.tap(find.byTooltip('List view'));
      await settle(tester);
      expect(find.text('Spring Fest'), findsOneWidget);
      await finish(tester);
    });
  });
}
