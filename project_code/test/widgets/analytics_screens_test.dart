import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/repositories/analytics_repository.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/analytics/logic/analytics_logic.dart';
import 'package:unievent_360/features/analytics/screens/admin_analytics_screen.dart';
import 'package:unievent_360/features/analytics/screens/admin_report_screen.dart';
import 'package:unievent_360/features/analytics/widgets/analytics_widgets.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/analytics_fakes.dart';
import '../helpers/approval_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/tap_safely.dart';
import '../helpers/test_clock.dart';

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// M28 — Admin Analytics + Report Detail (phone / small / web).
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
    String location = RouteNames.adminAnalytics,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final FakeFirebaseFirestore store = (await tester.runAsync(seedAnalytics))!;
    final prefs = await SharedPreferences.getInstance();
    Widget page(String text) => Scaffold(body: Center(child: Text(text)));
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.adminAnalytics,
          builder: (_, _) => const AdminAnalyticsScreen(),
        ),
        GoRoute(
          path: RouteNames.adminReportPattern,
          builder: (_, s) => AdminReportScreen(
            metric: ReportMetric.fromName(s.pathParameters['metric']),
          ),
        ),
        GoRoute(
          path: RouteNames.adminApprovals,
          builder: (_, _) => page('Approvals page'),
        ),
        GoRoute(
          path: RouteNames.adminReviewPattern,
          builder: (_, s) => page('Review ${s.pathParameters['eventId']}'),
        ),
        GoRoute(
          path: RouteNames.adminQaPattern,
          builder: (_, s) => page('QA ${s.pathParameters['eventId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(approvalAdmin),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<AnalyticsRepository?>.value(value: analyticsRepo(store)),
          Provider<ApprovalRepository>.value(
            value: ApprovalRepository(firestore: store),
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

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  Finder tab(String label) =>
      find.descendant(of: find.byType(MetricTabs), matching: find.text(label));

  group('Analytics', () {
    testWidgets('phone: KPIs, growth, departments, live, pending', (
      tester,
    ) async {
      await pump(tester);
      expect(rich('Analytics'), findsWidgets);
      expect(find.text('This Month'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('Rs. 3.2K'), findsOneWidget);
      expect(find.text('4.3 ★'), findsOneWidget);
      expect(rich('↑ 75%'), findsOneWidget);
      expect(rich('↑ 300%'), findsOneWidget);
      expect(
        rich(
          AnalyticsLogic.versus(
            ReportPeriod.of(ReportRange.thisMonth, analyticsNow).previous,
          ),
        ),
        findsWidgets,
      );
      await scrollTo(tester, find.text('Events by Department'));
      expect(find.text('User Growth'), findsOneWidget);
      await scrollTo(tester, find.text('Faculty'));
      expect(find.text('IT'), findsOneWidget);
      expect(find.text('CS'), findsOneWidget);
      await scrollTo(tester, find.text('Event live'));
      expect(find.text('30 / 200'), findsOneWidget);
      expect(find.text('15%'), findsOneWidget);
      await scrollTo(tester, find.text('Flagged Q&A questions'));
      expect(find.text('New events & change requests'), findsOneWidget);
      expect(find.text('Processed today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pump(tester, size: small);
      expect(find.byType(AnalyticsKpi), findsNWidgets(4));
      await scrollTo(tester, find.text('Flagged Q&A questions'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('web: one KPI row, app bar with range + export', (
      tester,
    ) async {
      await pump(tester, size: web);
      expect(find.text('Analytics'), findsWidgets);
      expect(find.text('University-wide • This Month'), findsOneWidget);
      expect(find.byTooltip('Export PDF'), findsOneWidget);
      final kpis = find.byType(AnalyticsKpi);
      expect(
        tester.getTopLeft(kpis.at(0)).dy,
        tester.getTopLeft(kpis.at(3)).dy,
      );
      expect(find.text('Pending Items'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Reports → flagged questions sheet → Q&A moderation', (
      tester,
    ) async {
      await pump(tester);
      await scrollTo(tester, find.text('Flagged Q&A questions'));
      await tester.tap(find.text('Flagged Q&A questions'));
      await flush(tester);
      expect(find.text('Reported questions'), findsOneWidget);
      expect(find.text('Question q3'), findsOneWidget);
      expect(find.text('5 reports'), findsOneWidget);
      expect(find.text('Auto-hidden'), findsOneWidget);
      await tester.tap(find.text('Question q3'));
      await flush(tester);
      expect(find.text('QA e2'), findsOneWidget);
    });

    testWidgets('live row opens the event review', (tester) async {
      await pump(tester);
      await scrollTo(tester, find.text('Event live'));
      await tester.tap(find.text('Event live'));
      await flush(tester);
      expect(find.text('Review live'), findsOneWidget);
    });

    testWidgets('Approvals tile goes to the approvals tab', (tester) async {
      await pump(tester);
      await scrollTo(tester, find.text('Flagged Q&A questions'));
      await tester.tap(find.text('New events & change requests'));
      await flush(tester);
      expect(find.text('Approvals page'), findsOneWidget);
    });

    testWidgets('a KPI opens its Report Detail tab', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Total Revenue'));
      await flush(tester);
      await flush(tester);
      expect(find.text('Revenue Overview (Rs.)'), findsOneWidget);
    });
  });

  group('Report Detail', () {
    testWidgets('phone: revenue chart, table, insights, export', (
      tester,
    ) async {
      await pump(tester, location: RouteNames.adminReport('revenue'));
      expect(rich('Detail'), findsWidgets);
      expect(find.text('Revenue Overview (Rs.)'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(
        find.text(
          AnalyticsWindow.of(AnalyticsSpan.last6, analyticsNow).dates,
        ),
        findsOneWidget,
      );
      expect(find.text('Rs. 3.8K'), findsOneWidget);
      await scrollTo(tester, find.text('Month'));
      final octLabel = DateFormat('MMM').format(
        DateUtilsX.toPkt(AnalyticsWindow.of(AnalyticsSpan.last6, analyticsNow).lastDay),
      );
      expect(find.text(octLabel), findsWidgets);
      await scrollTo(tester, find.text('Export Report'));
      expect(rich('Workshop category grew by '), findsOneWidget);
      expect(rich('Peak month: $octLabel with '), findsOneWidget);
      expect(find.text('PDF Report'), findsOneWidget);
      expect(find.text('CSV Data'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tabs switch the chart and insights', (tester) async {
      await pump(tester, location: RouteNames.adminReport('revenue'));
      await tester.tap(tab('Users'));
      await settle(tester);
      expect(find.text('User Growth'), findsOneWidget);
      await tester.tap(tab('Attendance'));
      await settle(tester);
      expect(find.text('Attendance Rate (%)'), findsOneWidget);
      await scrollTo(tester, find.text('Export Report'));
            final sepLabel = DateFormat('MMM').format(
        DateUtilsX.toPkt(
          DateTime.utc(2026, 9, 25).add(monthShift),
        ),
      );
      expect(rich('Best attendance: $sepLabel at '), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await settle(tester);
      await tester.tap(tab('Events'));
      await settle(tester);
      expect(find.text('Events Overview'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('range + granularity menus reload the table', (tester) async {
      await pump(tester, location: RouteNames.adminReport('events'));
      await tester.tap(find.text('Monthly'));
      await settle(tester);
      await tapTextSafely(tester, 'Weekly');
      await flush(tester);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Week'), findsOneWidget);

      await tester.tap(
        find.text(AnalyticsWindow.of(AnalyticsSpan.last6, analyticsNow).dates),
      );
      await settle(tester);
      await tapTextSafely(tester, 'This month');
      await flush(tester);
      expect(
        find.text(
          AnalyticsWindow.of(AnalyticsSpan.thisMonth, analyticsNow).dates,
        ),
        findsOneWidget,
      );
      expect(find.text('Daily'), findsOneWidget);
      expect(find.text('Day'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('small phone + web: no overflow', (tester) async {
      await pump(
        tester,
        size: small,
        location: RouteNames.adminReport('revenue'),
      );
      await scrollTo(tester, find.text('Export Report'));
      expect(tester.takeException(), isNull);

      await pump(tester, size: web, location: RouteNames.adminReport('users'));
      expect(find.text('Report Detail'), findsOneWidget);
      expect(find.text('University-wide • Last 6 months'), findsOneWidget);
      expect(find.text('Insights'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
