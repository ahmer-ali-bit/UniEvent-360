import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/bookmark_repository.dart';
import 'package:unievent_360/features/bookmarks/screens/saved_events_screen.dart';
import 'package:unievent_360/features/bookmarks/widgets/bookmark_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/bookmark_provider.dart';
import 'package:unievent_360/providers/discovery_provider.dart';

import '../helpers/bookmark_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  // A FIXED clock — 10:00 today in PKT. The screen is given it (see
  // `pumpApp`), so the day, the "Today" filter and the countdowns are the
  // same no matter what time of day the suite runs.
  final live = DateUtilsX.toPkt(DateTime.now());
  final now = DateUtilsX.fromPkt(live.year, live.month, live.day, 10);
  DateTime inHours(int h) => now.add(Duration(hours: h));

  final today = disco(
    'e1',
    title: 'AI Summit',
    start: inHours(2),
    end: inHours(4),
  );
  final soon = disco('e2', title: 'Code Fest', start: inHours(24 * 3));
  final later = disco('e3', title: 'Hackathon', start: inHours(24 * 20));
  final cancelled = disco(
    'cancelled',
    title: 'Cancelled Fest',
    start: inHours(24),
    end: inHours(26),
    status: EventStatus.cancelled,
  );

  late FakeBookmarkRepository repo;

  FakeBookmarkRepository seeded() => FakeBookmarkRepository(
    initial: [
      for (final e in [today, soon, later, cancelled]) bookmarkOf(e),
    ],
    events: {
      for (final e in [today, soon, later, cancelled]) e.id: e,
    },
  );

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester,
    FakeBookmarkRepository r, {
    Size size = phone,
  }) async {
    repo = r;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      initialLocation: RouteNames.studentBookmarks,
      routes: [
        GoRoute(
          path: RouteNames.studentBookmarks,
          builder: (_, _) => SavedEventsScreen(clock: () => now),
        ),
        GoRoute(
          path: RouteNames.studentExplore,
          builder: (_, _) => stub('Explore page'),
        ),
        GoRoute(
          path: RouteNames.eventBookPattern,
          builder: (_, s) => stub(
            'Book ${s.pathParameters['id']} '
            '${(s.extra as EventModel?)?.title}',
          ),
        ),
        GoRoute(
          path: RouteNames.eventPattern,
          builder: (_, s) => stub('Event ${s.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    final auth = FakeAuth()..signIn(student());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider<BookmarkRepository?>.value(value: r),
          ChangeNotifierProvider(
            create: (_) =>
                BookmarkProvider(auth: auth, repository: r, clock: () => now),
          ),
          ChangeNotifierProvider(
            create: (_) => DiscoveryProvider(auth: auth, clock: () => now),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('phone: empty → Explore', (tester) async {
    await pumpApp(tester, FakeBookmarkRepository());
    expect(
      find.textContaining('Saved Events.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('No bookmarks yet.'), findsOneWidget);
    expect(find.text('Save events to see them here'), findsOneWidget);
    await tester.tap(find.text('Explore events'));
    await settle(tester, 6);
    expect(find.text('Explore page'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('phone: cards, chips, Book Now, past section', (tester) async {
    await pumpApp(tester, seeded());
    expect(find.text('4 saved events'), findsOneWidget);
    expect(find.text('AI Summit'), findsOneWidget);
    expect(find.text('Code Fest'), findsOneWidget);
    expect(find.text('Cancelled Fest'), findsNothing); // collapsed
    expect(find.byType(SavedEventCard), findsNWidgets(3));

    await tester.tap(find.text('Today'));
    await settle(tester, 6);
    expect(find.text('AI Summit'), findsOneWidget);
    expect(find.text('Hackathon'), findsNothing);

    await tester.tap(find.text('All'));
    await settle(tester, 6);
    await tester.tap(find.text('Book Now').first);
    await settle(tester, 6);
    expect(find.text('Book e1 AI Summit'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester, 6);

    await tester.ensureVisible(find.text('Past & unavailable'));
    await settle(tester, 4);
    await tester.tap(find.text('Past & unavailable'));
    await settle(tester, 6);
    expect(find.text('Cancelled Fest'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('phone: heart removes with Undo; swipe removes', (tester) async {
    await pumpApp(tester, seeded());
    final heart = find.descendant(
      of: find.widgetWithText(SavedEventCard, 'AI Summit'),
      matching: find.bySemanticsLabel('Like'),
    );
    await tester.tap(heart);
    await settle(tester, 8);
    expect(find.text('AI Summit'), findsNothing);
    expect(repo.removes, 1);
    expect(find.text('Removed from saved'), findsOneWidget);

    // Undo after the double-tap guard (real time).
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.tap(find.text('Undo'));
    await settle(tester, 8);
    expect(repo.adds, 1);
    expect(find.text('AI Summit'), findsOneWidget);

    await tester.drag(
      find.widgetWithText(SavedEventCard, 'Code Fest'),
      const Offset(-500, 0),
    );
    await settle(tester, 8);
    expect(find.text('Code Fest'), findsNothing);
    expect(repo.removes, 2);
    await finish(tester);
  });

  testWidgets('small phone (320): no overflow', (tester) async {
    await pumpApp(tester, seeded(), size: small);
    expect(find.byType(SavedEventCard), findsWidgets);
    await finish(tester);
  });

  testWidgets('web: grid cards, keys 1–4 switch chips', (tester) async {
    await pumpApp(tester, seeded(), size: web);
    expect(find.byType(SavedGridCard), findsNWidgets(3));
    expect(find.textContaining('Press 1–4'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await settle(tester, 6);
    expect(find.byType(SavedGridCard), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await settle(tester, 6);
    expect(find.byType(SavedGridCard), findsNWidgets(3));
    await finish(tester);
  });
}
