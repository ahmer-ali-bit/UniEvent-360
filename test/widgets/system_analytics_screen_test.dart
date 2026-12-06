import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/models/system_analytics_models.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/analytics_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';
import 'package:unievent_360/data/repositories/system_analytics_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/analytics/screens/system_analytics_screen.dart';
import 'package:unievent_360/features/analytics/widgets/system_analytics_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/system_analytics_fakes.dart';
import '../helpers/user_admin_fakes.dart';

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// Quota fails the way a denied read / missing index does in production.
class _DeniedQuota extends SystemAnalyticsRepository {
  _DeniedQuota({super.firestore, super.clock});

  @override
  Future<QuotaSnapshot> quota({bool force = false}) => Future.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );
}

/// M31 — System Analytics (phone / small / web, every tab).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  Future<void> settle(WidgetTester tester, [int steps = 14]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> flush(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await settle(tester);
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = phone,
    String location = RouteNames.systemAnalytics,
    bool firebase = true,
    bool brokenQuota = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final FakeFirebaseFirestore store = (await tester.runAsync(seedSystem))!;
    final prefs = await SharedPreferences.getInstance();
    Widget page(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.systemAnalytics,
          builder: (_, s) =>
              SystemAnalyticsScreen(initialTab: s.uri.queryParameters['tab']),
        ),
        GoRoute(
          path: RouteNames.adminReviewPattern,
          builder: (_, s) => page('Review ${s.pathParameters['eventId']}'),
        ),
        GoRoute(
          path: RouteNames.superOverview,
          builder: (_, _) => page('Overview page'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) =>
                FakeAuth()..signIn(testUser('sa', UserRole.superAdmin)),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<SystemAnalyticsRepository?>.value(
            value: !firebase
                ? null
                : brokenQuota
                ? _DeniedQuota(firestore: store, clock: () => systemNow)
                : systemRepo(store),
          ),
          Provider<AnalyticsRepository?>.value(
            value: firebase
                ? AnalyticsRepository(firestore: store, clock: () => systemNow)
                : null,
          ),
          Provider<AdminUserRepository?>.value(
            value: firebase
                ? AdminUserRepository(firestore: store, clock: () => systemNow)
                : null,
          ),
          Provider<StatsRepository>.value(
            value: StatsRepository(firestore: store),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await flush(tester);
    await flush(tester);
  }

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester, 8);
  }

  Finder tab(String label) =>
      find.descendant(of: find.byType(SysTabBar), matching: find.text(label));

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.ensureVisible(tab(label));
    await settle(tester, 4);
    await tester.tap(tab(label));
    await flush(tester);
    await flush(tester);
  }

  group('Overview', () {
    testWidgets('a failing block tells which query failed (QA-B1)', (
      tester,
    ) async {
      await pump(tester, brokenQuota: true);
      // The page still renders; only the broken block is called out.
      expect(find.text('System Analytics'), findsOneWidget);
      expect(find.byType(SysKpiCard), findsNWidgets(4));
      expect(find.text('One section could not load'), findsOneWidget);
      expect(
        find.textContaining('Firebase usage · permission-denied'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('phone: KPIs, chart, departments, leaders, quota', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('System Analytics'), findsOneWidget);
      expect(find.text('This Month'), findsWidgets);
      expect(find.byType(SysKpiCard), findsNWidgets(4));
      expect(find.text('Rs. 3,200'), findsOneWidget);
      expect(find.text('DAU'), findsOneWidget);
      expect(find.text('33% of 6 users'), findsOneWidget);
      await scrollTo(tester, find.text('Monthly Revenue Trend'));
      expect(find.byType(MonthlyTrendChart), findsOneWidget);
      await scrollTo(tester, find.text('Events by Category'));
      expect(find.text('Users by Department'), findsOneWidget);
      expect(find.text('2 (67%)'), findsOneWidget);
      await scrollTo(tester, find.text('Top 3 Attendees'));
      expect(find.text('Bilal Organizer'), findsWidgets);
      expect(find.text('Event e1'), findsOneWidget);
      expect(find.text('Ali Raza'), findsOneWidget);
      await scrollTo(tester, find.text('View Firebase details'));
      expect(find.text('Within free tier limits'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('small phone: KPIs in one column, no overflow', (tester) async {
      await pump(tester, size: small);
      final kpis = find.byType(SysKpiCard);
      expect(
        tester.getTopLeft(kpis.at(0)).dx,
        tester.getTopLeft(kpis.at(1)).dx,
      );
      await scrollTo(tester, find.text('View Firebase details'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('web: heading, range, export, one KPI row', (tester) async {
      await pump(tester, size: web);
      expect(
        find.text('Real-time insights and system performance overview'),
        findsOneWidget,
      );
      expect(find.text('Export'), findsOneWidget);
      final kpis = find.byType(SysKpiCard);
      expect(
        tester.getTopLeft(kpis.at(0)).dy,
        tester.getTopLeft(kpis.at(3)).dy,
      );
      await scrollTo(tester, find.text('Top 3 Attendees'));
      expect(
        tester.getTopLeft(find.text('Top 3 Organizers')).dy,
        tester.getTopLeft(find.text('Top 3 Attendees')).dy,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('line ↔ bar chart switch', (tester) async {
      await pump(tester, size: web);
      await scrollTo(tester, find.text('Monthly Revenue Trend'));
      await tester.tap(find.byTooltip('Bar chart'));
      await settle(tester);
      expect(
        tester.widget<MonthlyTrendChart>(find.byType(MonthlyTrendChart)).bars,
        isTrue,
      );
    });

    testWidgets('View all → every department in a sheet', (tester) async {
      await pump(tester);
      await scrollTo(tester, find.text('View all'));
      await tester.tap(find.text('View all'));
      await settle(tester);
      expect(find.text('Users by department'), findsOneWidget);
      expect(find.text('Computer Science'), findsWidgets);
    });

    testWidgets('top event opens its review', (tester) async {
      await pump(tester);
      await scrollTo(tester, find.text('Event e1'));
      await tester.tap(find.text('Event e1'));
      await flush(tester);
      expect(find.text('Review e1'), findsOneWidget);
    });

    testWidgets('export sheet offers PDF + CSV', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Export'));
      await settle(tester);
      expect(find.text('PDF summary'), findsOneWidget);
      expect(find.text('CSV (12 months)'), findsOneWidget);
    });

    testWidgets('View Firebase details switches tab', (tester) async {
      await pump(tester);
      await scrollTo(tester, find.text('View Firebase details'));
      await tester.tap(find.text('View Firebase details'));
      await flush(tester);
      expect(find.byType(QuotaStatusCard), findsOneWidget);
    });

    testWidgets('back goes to the Super Admin home', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Back'));
      await flush(tester);
      expect(find.text('Overview page'), findsOneWidget);
    });
  });

  group('tabs', () {
    for (final (label, size) in [
      ('phone', phone),
      ('small', small),
      ('web', web),
    ]) {
      testWidgets('$label: Users, Events, Revenue, Firebase', (tester) async {
        await pump(tester, size: size);

        await openTab(tester, 'Users');
        expect(find.text('Total Users'), findsOneWidget);
        await scrollTo(tester, find.text('Registrations per Month'));
        expect(find.text('Users by Role'), findsOneWidget);
        await scrollTo(tester, find.text('Top 3 Attendees'));
        expect(tester.takeException(), isNull);

        await openTab(tester, 'Events');
        expect(find.text('Events Held'), findsOneWidget);
        await scrollTo(tester, find.text('Events by Level'));
        expect(find.text('Events by Status'), findsOneWidget);
        await scrollTo(tester, find.text('Top 3 Events (by Revenue)'));
        expect(tester.takeException(), isNull);

        await openTab(tester, 'Revenue');
        expect(find.text('Live (Online)'), findsOneWidget);
        await scrollTo(tester, find.text('All-time Totals'));
        expect(find.text('Revenue Mix'), findsOneWidget);
        await scrollTo(tester, find.text('Top 3 Organizers'));
        expect(tester.takeException(), isNull);

        await openTab(tester, 'Firebase');
        expect(find.byType(QuotaStatusCard), findsOneWidget);
        expect(find.text('Estimates, not live usage'), findsOneWidget);
        await scrollTo(tester, find.text('Documents per Collection'));
        await scrollTo(tester, find.text('Open Firebase Console'));
        expect(find.text('How these estimates work'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('?tab=firebase opens the Firebase tab', (tester) async {
      await pump(
        tester,
        location: '${RouteNames.systemAnalytics}?tab=firebase',
      );
      expect(find.byType(QuotaStatusCard), findsOneWidget);
      expect(find.text('Spark Plan Usage'), findsOneWidget);
    });

    testWidgets('estimate notes expand', (tester) async {
      await pump(
        tester,
        location: '${RouteNames.systemAnalytics}?tab=firebase',
      );
      await scrollTo(tester, find.text('How these estimates work'));
      await tester.tap(find.text('How these estimates work'));
      await settle(tester);
      expect(find.textContaining('Writes = sign-ups'), findsOneWidget);
    });
  });

  testWidgets('without Firebase → error state', (tester) async {
    await pump(tester, firebase: false);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
