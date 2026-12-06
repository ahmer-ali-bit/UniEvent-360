import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/report_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';
import 'package:unievent_360/features/reports/screens/event_report_screen.dart';
import 'package:unievent_360/features/reports/screens/reports_screen.dart';
import 'package:unievent_360/features/reports/widgets/report_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/inventory_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/report_fakes.dart';

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// M24 — Reports tab + Event Report (phone / small / web).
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
    String location = RouteNames.organizerReports,
    FakeFirebaseFirestore? db,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = db ?? (await tester.runAsync(seedReports))!;
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.organizerReports,
          builder: (_, _) => const ReportsScreen(),
        ),
        GoRoute(
          path: RouteNames.organizerReportPattern,
          builder: (_, s) =>
              EventReportScreen(eventId: s.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(staff),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<ReportRepository?>.value(value: reportRepo(store)),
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

  group('Reports tab', () {
    testWidgets('phone: KPIs, chart and performance rows', (tester) async {
      await pump(tester);
      expect(
        find.textContaining('Analytics', findRichText: true),
        findsWidgets,
      );
      expect(find.text('This Month'), findsOneWidget);
      expect(find.text('Rs. 3,800'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('4.5 ★'), findsWidgets);
      expect(find.text('Revenue Overview (This Month)'), findsOneWidget);
      expect(find.byType(ReportLineChart), findsOneWidget);
      await scrollTo(tester, find.text('AI Innovation Summit'));
      expect(find.text('Web Dev Bootcamp'), findsOneWidget);
      expect(find.text('Rs. 3.2K'), findsOneWidget);
      expect(find.text('View All'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('range menu switches to the last 30 days', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(RangeButton));
      await settle(tester, 6);
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<ReportRange>, 'Last 30 days'),
      );
      await flush(tester);
      await flush(tester);
      expect(find.text('Rs. 4,300'), findsOneWidget);
      expect(find.text('Revenue Overview (Last 30 days)'), findsOneWidget);
      await scrollTo(tester, find.text('September Meetup'));
      expect(find.text('September Meetup'), findsOneWidget);
    });

    testWidgets('row opens the event report', (tester) async {
      await pump(tester);
      await scrollTo(tester, find.text('AI Innovation Summit'));
      await tester.tap(find.text('AI Innovation Summit'));
      await flush(tester);
      await flush(tester);
      expect(find.byType(EventReportScreen), findsOneWidget);
      expect(find.text('Bookings Breakdown'), findsOneWidget);
    });

    testWidgets('empty organizer: empty chart + no events', (tester) async {
      await pump(tester, db: FakeFirebaseFirestore());
      expect(find.text('Rs. 0'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.text('No revenue in this period yet'), findsOneWidget);
      await scrollTo(tester, find.text('No events in this period'));
      expect(find.text('No events in this period'), findsOneWidget);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pump(tester, size: small);
      expect(tester.takeException(), isNull);
      await scrollTo(tester, find.text('AI Innovation Summit'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('web: header actions, KPI row and table', (tester) async {
      await pump(tester, size: web);
      expect(find.text('Reports & Analytics'), findsOneWidget);
      expect(find.text('Export PDF'), findsOneWidget);
      expect(find.text('Rs. 3,800'), findsOneWidget);
      expect(find.text('EVENT'), findsOneWidget);
      expect(find.text('Rs. 3,200'), findsOneWidget);
      expect(find.text('View Details ›'), findsNWidgets(2));
      await tester.tap(find.text('Web Dev Bootcamp'));
      await flush(tester);
      await flush(tester);
      expect(find.byType(EventReportScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Event report', () {
    String loc(String id) => RouteNames.organizerReport(id);

    testWidgets('phone: every section with its numbers', (tester) async {
      await pump(tester, location: loc('ai'));
      expect(find.text('AI Innovation Summit'), findsWidgets);
      expect(find.text('Ticketed'), findsOneWidget);
      expect(find.text('Rs. 3,200'), findsWidgets);
      expect(find.text('Bookings Breakdown'), findsOneWidget);
      expect(find.text('3 (50%)'), findsOneWidget);
      await scrollTo(tester, find.text('Cash'));
      expect(find.text('Rs. 2,000'), findsOneWidget);
      await scrollTo(tester, find.text('4 / 6'));
      expect(find.text('3 (75%)'), findsOneWidget);
      await scrollTo(tester, find.text('10 AM – 11 AM'));
      await scrollTo(tester, find.text('Great talks and smooth entry.'));
      await scrollTo(tester, find.text('Conversion'));
      expect(find.text('33%'), findsOneWidget);
      await scrollTo(tester, find.text('Hamza • Gate 1'));
      expect(find.text('Ayesha • Gate 2'), findsOneWidget);
      expect(find.textContaining('Zain'), findsNothing);
      await scrollTo(tester, find.text('Export Full Report (PDF)'));
      expect(find.text('Amount returned'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('event with no scans shows empty states', (tester) async {
      await pump(tester, location: loc('sep'));
      await scrollTo(tester, find.text('No gate scans yet'));
      await scrollTo(
        tester,
        find.text('Entry times appear after scanning starts'),
      );
      await scrollTo(tester, find.text('No feedback yet'));
      await scrollTo(tester, find.text('No volunteer scans yet'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('another organizer\'s event is blocked', (tester) async {
      await pump(tester, location: loc('other'));
      expect(find.text('Not your event'), findsOneWidget);
      expect(find.text('Back to Reports'), findsOneWidget);
      expect(find.text('Bookings Breakdown'), findsNothing);
    });

    testWidgets('missing event', (tester) async {
      await pump(tester, location: loc('nope'));
      expect(find.text('Event not found'), findsOneWidget);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pump(tester, size: small, location: loc('ai'));
      expect(tester.takeException(), isNull);
      await scrollTo(tester, find.text('Export Full Report (PDF)'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('web: two columns and the export button', (tester) async {
      await pump(tester, size: web, location: loc('ai'));
      expect(find.text('AI Innovation Summit Report'), findsOneWidget);
      expect(find.text('Export Full Report (PDF)'), findsOneWidget);
      expect(find.text('Bookings Breakdown'), findsOneWidget);
      expect(find.text('Revenue'), findsWidgets);
      expect(find.text('Feedback'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
