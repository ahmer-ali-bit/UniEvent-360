import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/certificate_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/certificates/logic/certificate_logic.dart';
import 'package:unievent_360/features/certificates/screens/certificate_screen.dart';
import 'package:unievent_360/features/certificates/screens/my_certificates_screen.dart';
import 'package:unievent_360/features/certificates/widgets/certificate_view.dart';
import 'package:unievent_360/features/certificates/widgets/certificate_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/certificate_fakes.dart';
import '../helpers/notification_fakes.dart';

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// M14 — My Certificates + Certificate Preview (phone / small / web).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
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

  Future<FakeFirebaseFirestore> seedTwo() {
    final ai = certEvent('ai', title: 'AI for Everyone', daysAgo: 6);
    final web = certEvent('web', title: 'Web Dev Bootcamp', daysAgo: 2);
    final soon = certEvent('soon', daysAgo: -2, status: EventStatus.approved);
    return seedCertificates(
      events: [ai, web, soon],
      tickets: [
        certTicket('ai_1', ai),
        certTicket('web_1', web),
        certTicket('soon_1', soon),
      ],
    );
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = phone,
    String? location,
    FakeFirebaseFirestore? db,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = db ?? (await tester.runAsync(seedTwo))!;
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: location ?? RouteNames.certificates,
      routes: [
        GoRoute(
          path: RouteNames.certificates,
          builder: (_, _) => const MyCertificatesScreen(),
        ),
        GoRoute(
          path: RouteNames.certificatePattern,
          builder: (_, s) =>
              CertificateScreen(ticketId: s.pathParameters['ticketId']!),
        ),
        GoRoute(
          path: RouteNames.studentExplore,
          builder: (_, _) => const Scaffold(body: Text('Explore page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(certStudent),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<CertificateRepository?>.value(value: certRepo(store)),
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

  group('My Certificates', () {
    testWidgets('phone: cards, count, search, open the preview', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('2 certificates earned'), findsOneWidget);
      expect(find.byType(CertificateCard), findsNWidgets(2));
      expect(find.text('Web Dev Bootcamp'), findsWidgets);
      expect(find.text('AI for Everyone'), findsWidgets);
      expect(find.byTooltip('Download PDF'), findsNWidgets(2));
      await tester.scrollUntilVisible(
        find.text('Attend events to earn certificates'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Browse Events'), findsOneWidget);

      await tester.tap(find.byTooltip('Search'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'bootcamp');
      await settle(tester, 6);
      expect(find.byType(CertificateCard), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'quantum');
      await settle(tester, 6);
      expect(find.text('No matches'), findsOneWidget);
      await tester.tap(find.byTooltip('Close search'));
      await settle(tester);
      expect(find.byType(CertificateCard), findsNWidgets(2));

      await tester.tap(find.text('Web Dev Bootcamp').last);
      await flush(tester);
      await flush(tester);
      expect(
        find.textContaining('Certificate', findRichText: true),
        findsWidgets,
      );
      expect(find.byType(CertificateView), findsOneWidget);
      expect(find.text('Download PDF'), findsOneWidget);
      await settle(tester, 30);
    });

    testWidgets('small phone: compact dates, no overflow', (tester) async {
      await pump(tester, size: small);
      expect(tester.takeException(), isNull);
      expect(find.byType(CertificateCard), findsNWidgets(2));
      expect(find.textContaining('Earned on'), findsNothing);
      await settle(tester, 30);
    });

    testWidgets('empty: the earn card leads to Explore', (tester) async {
      final db = (await tester.runAsync(seedCertificates))!;
      await pump(tester, db: db);
      expect(find.text('Attend events to earn certificates'), findsOneWidget);
      expect(find.text('0 certificates earned'), findsOneWidget);
      await tester.tap(find.text('Browse Events'));
      await settle(tester);
      expect(find.text('Explore page'), findsOneWidget);
    });

    testWidgets('web: account layout, 3 columns, search', (tester) async {
      await pump(tester, size: web);
      expect(tester.takeException(), isNull);
      expect(find.text('Certificates'), findsWidgets);
      expect(find.byType(CertificateCard), findsNWidgets(2));
      final a = tester.getTopLeft(find.byType(CertificateCard).first);
      final b = tester.getTopLeft(find.byType(CertificateCard).last);
      expect(a.dy, b.dy);
      expect(find.textContaining('Earned on'), findsNWidgets(2));
      await tester.enterText(find.byType(TextField), 'AI for');
      await settle(tester, 6);
      expect(find.byType(CertificateCard), findsOneWidget);
      await settle(tester, 30);
    });
  });

  group('Certificate Preview', () {
    testWidgets('phone: certificate, actions, details, zoom', (tester) async {
      await pump(tester, location: RouteNames.certificate('ai_1'));
      expect(tester.takeException(), isNull);
      expect(find.byType(CertificateView), findsOneWidget);
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('LinkedIn'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Certificate details'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Awarded to'), findsOneWidget);
      expect(find.text('Ahmer Ali'), findsWidgets);
      expect(find.textContaining('UE360-'), findsWidgets);

      await tester.scrollUntilVisible(
        find.byType(CertificateView),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byType(CertificateView));
      await settle(tester);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(find.byType(InteractiveViewer), findsNothing);
      await settle(tester, 30);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pump(tester, size: small, location: RouteNames.certificate('ai_1'));
      expect(tester.takeException(), isNull);
      expect(find.byType(CertificateView), findsOneWidget);
      await settle(tester, 30);
    });

    testWidgets('web: side panel with long labels + verification note', (
      tester,
    ) async {
      await pump(tester, size: web, location: RouteNames.certificate('ai_1'));
      expect(tester.takeException(), isNull);
      expect(find.text('Share Certificate'), findsOneWidget);
      expect(find.text('Add to LinkedIn'), findsOneWidget);
      expect(find.text('Certificate details'), findsOneWidget);
      expect(find.text('Verifiable'), findsOneWidget);
      final art = tester.getCenter(find.byType(CertificateView));
      final panel = tester.getCenter(find.text('Certificate details'));
      expect(panel.dx, greaterThan(art.dx));
      await settle(tester, 30);
    });

    testWidgets('event not completed yet → explained, back to the list', (
      tester,
    ) async {
      await pump(tester, location: RouteNames.certificate('soon_1'));
      final (title, _) = CertificateLogic.message(
        CertificateBlock.notCompleted,
      );
      expect(find.text(title), findsOneWidget);
      expect(find.byType(CertificateView), findsNothing);
      await tester.tap(find.text('My Certificates'));
      await flush(tester);
      await flush(tester);
      expect(find.byType(CertificateCard), findsNWidgets(2));
      await settle(tester, 30);
    });
  });
}
