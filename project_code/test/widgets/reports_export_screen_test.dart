import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/report_export_repository.dart';
import 'package:unievent_360/data/services/report_export_service.dart';
import 'package:unievent_360/features/reports/screens/reports_export_screen.dart';
import 'package:unievent_360/features/reports/widgets/export_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/export_fakes.dart';
import '../helpers/notification_fakes.dart';

/// M33 — Export Reports (phone / small / web).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  late FakeFirebaseFirestore db;
  late FakeExportService service;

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

  Future<void> pump(WidgetTester tester, {Size size = phone}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    db = (await tester.runAsync(seedExport))!;
    service = FakeExportService();
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(
          path: '/start',
          builder: (_, _) => const Scaffold(body: Text('Start page')),
          routes: [
            GoRoute(
              path: 'export',
              builder: (_, _) => const ReportsExportScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(exportSuper),
          ),
          Provider<ReportExportRepository?>.value(value: exportRepo(db)),
          Provider<ReportExportService>.value(value: service),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    router.push('/start/export');
    await settle(tester);
    await flush(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester, 4);
    await tester.tap(f);
    await settle(tester);
  }

  for (final (name, size) in [
    ('phone', phone),
    ('small phone', small),
    ('web', web),
  ]) {
    testWidgets('renders every section on $name', (tester) async {
      await pump(tester, size: size);
      expect(find.byType(ReportTypeCard), findsNWidgets(6));
      for (final label in ['REPORT TYPE', 'DATE RANGE', 'FORMAT']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Last Month'), findsOneWidget);
      expect(find.byType(FilterRow), findsNWidgets(3));
      expect(find.byType(MiniReportPage), findsOneWidget);
      expect(find.textContaining('Based on'), findsOneWidget);
      expect(find.text('Generate & Download Report'), findsOneWidget);
      if (size == web) expect(find.text('Export Reports'), findsOneWidget);
      await finish(tester);
    });
  }

  testWidgets('custom range shows From / To; audit hides unused filters', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(CustomRangeBox), findsNothing);
    await tap(tester, find.text('Custom'));
    expect(find.byType(CustomRangeBox), findsOneWidget);
    expect(find.text('From'), findsOneWidget);
    expect(find.text('To'), findsOneWidget);

    await tap(tester, find.text('Full Audit Log'));
    expect(find.text('Not used in this report'), findsNWidgets(2));
    expect(find.text('Actor'), findsOneWidget);
    expect(find.text('Full Audit Log'), findsNWidgets(3));
    await finish(tester);
  });

  testWidgets('department picker adds a chip; × removes it', (tester) async {
    await pump(tester);
    await tap(tester, find.text('All departments'));
    await tap(tester, find.text('Department of Information Technology'));
    await tap(tester, find.text('Apply (1)'));
    expect(find.text('IT Department'), findsOneWidget);
    await tap(
      tester,
      find.descendant(
        of: find.byType(FilterRow).first,
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    expect(find.text('IT Department'), findsNothing);
    await finish(tester);
  });

  testWidgets('generate: progress, share, toast, last export card', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.textContaining('Both', findRichText: true));
    await tester.ensureVisible(find.text('Generate & Download Report'));
    await settle(tester, 4);
    service.gate = Completer<void>();
    await tester.tap(find.text('Generate & Download Report'));
    await settle(tester, 4);
    await flush(tester);
    expect(find.byType(ExportProgressView), findsOneWidget);
    expect(find.textContaining('Building PDF'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester, 2);
    expect(find.byType(ExportProgressView), findsOneWidget);
    service.gate!.complete();
    await flush(tester);
    await flush(tester);
    expect(find.byType(ExportProgressView), findsNothing);
    expect(service.shared.single, hasLength(2));
    expect(find.text('Report saved to app documents'), findsOneWidget);
    expect(find.textContaining('Files ready'), findsOneWidget);
    final logs = (await tester.runAsync(
      () => db.collection(FirestorePaths.auditLogs).get(),
    ))!;
    expect(logs.docs, hasLength(4));
    await settle(tester, 50);
    await finish(tester);
  });
}
