import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/features/audit/screens/audit_logs_screen.dart';
import 'package:unievent_360/providers/audit_log_provider.dart';

import '../helpers/audit_fakes.dart';

/// M30 — Audit Logs screen (phone / small / web).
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

  Future<FakeFirebaseFirestore> pump(
    WidgetTester tester, {
    Size size = phone,
    int extra = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(() async {
      final db = await seedAudit();
      if (extra > 0) await seedMany(db, extra);
      return db;
    }))!;
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          Provider<AuditRepository>.value(
            value: AuditRepository(firestore: store),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuditLogsScreen(),
        ),
      ),
    );
    await flush(tester);
    await flush(tester);
    return store;
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  /// Logs loaded in the provider (the list builds lazily).
  int loaded(WidgetTester tester) => Provider.of<AuditLogProvider>(
    tester.element(find.byType(Scaffold).first),
    listen: false,
  ).items.length;

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester, 4);
  }

  testWidgets('phone: header, banners and timeline', (tester) async {
    await pump(tester);
    expect(rich('Audit'), findsWidgets);
    expect(find.text('Logs cannot be edited or deleted'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('this month'), findsOneWidget);
    expect(find.text('Admin Promotion'), findsOneWidget);
    expect(find.text('Event Approval'), findsOneWidget);
    expect(rich('Student → Admin'), findsOneWidget);
    await scrollTo(tester, find.text('User Deactivation'));
    expect(rich('Violation of terms'), findsOneWidget);
    expect(loaded(tester), 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tap a log → details + diff, tap again → closes', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Admin Promotion'));
    await flush(tester);
    expect(find.text('Log Details'), findsOneWidget);
    expect(find.text('Changes (Diff View)'), findsOneWidget);
    expect(find.text('log-promo'), findsOneWidget);
    expect(find.text('Promotion'), findsOneWidget);
    expect(rich('iPhone 16 Pro'), findsOneWidget);
    expect(rich('Ahmer Ali (st@mail.com)'), findsOneWidget);
    expect(rich('Super Admin (sa@mail.com)'), findsOneWidget);
    expect(find.text('Student'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Admin Promotion'));
    await settle(tester);
    expect(find.text('Log Details'), findsNothing);
  });

  testWidgets('action filter narrows the list and the count', (tester) async {
    await pump(tester);
    await tester.tap(find.text('All actions'));
    await settle(tester);
    await tester.tap(find.text('Refund processed').last);
    await flush(tester);
    expect(loaded(tester), 1);
    expect(find.text('Refund Processed'), findsOneWidget);
    expect(rich('matching event'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await flush(tester);
    expect(loaded(tester), 6);
  });

  testWidgets('actor picker lists staff only', (tester) async {
    await pump(tester);
    await tester.tap(find.text('All Actors'));
    await flush(tester);
    expect(find.text('Every staff member'), findsOneWidget);
    expect(find.text('Bilal Organizer'), findsOneWidget);
    expect(find.text('Ahmer Ali'), findsNothing);
    await tester.tap(find.text('Bilal Organizer'));
    await flush(tester);
    expect(loaded(tester), 2);
  });

  testWidgets('search by name', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Search'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'sara');
    await tester.pump(const Duration(milliseconds: 500));
    await flush(tester);
    expect(loaded(tester), 1);
    expect(find.text('User Deactivation'), findsOneWidget);
    expect(rich('all dates'), findsOneWidget);

    await tester.tap(find.byTooltip('Close search'));
    await flush(tester);
    expect(loaded(tester), 6);
  });

  testWidgets('empty result → clear filters', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Search'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 500));
    await flush(tester);
    expect(find.text('No logs found'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await flush(tester);
    expect(loaded(tester), 6);
  });

  testWidgets('infinite scroll loads the next page', (tester) async {
    await pump(tester, extra: 30);
    expect(find.text('Event Approval'), findsWidgets);
    await tester.drag(find.byType(ListView).first, const Offset(0, -5000));
    await flush(tester);
    await tester.drag(find.byType(ListView).first, const Offset(0, -9000));
    await flush(tester);
    expect(rich('End of the audit trail · 36 shown'), findsOneWidget);
  });

  testWidgets('small phone: no overflow, open details', (tester) async {
    await pump(tester, size: small);
    expect(tester.takeException(), isNull);
    await scrollTo(tester, find.text('Refund Processed'));
    await tester.tap(find.text('Refund Processed'));
    await flush(tester);
    expect(find.text('Log Details'), findsOneWidget);
    await scrollTo(tester, find.text('Booking status'));
    expect(find.text('Rs. 4,500'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('web: heading, filter fields, two-column details', (
    tester,
  ) async {
    await pump(tester, size: web);
    expect(find.text('Audit Logs'), findsOneWidget);
    expect(
      find.text('Track all system activities and administrative actions'),
      findsOneWidget,
    );
    expect(find.text('Action type'), findsOneWidget);
    expect(find.text('Actor (User)'), findsOneWidget);
    expect(find.text('Date range'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    await scrollTo(tester, find.text('Settings Changed'));
    await tester.tap(find.text('Settings Changed'));
    await flush(tester);
    expect(find.text('Hold minutes'), findsOneWidget);
    expect(find.text('Old Value'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
    await settle(tester);
    await tester.tap(find.text('Export'));
    await settle(tester);
    expect(find.text('PDF report'), findsOneWidget);
    expect(find.text('CSV data'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await settle(tester);

    await tester.tap(find.text('All').first);
    await settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Payment mode changed'), findsOneWidget);
  });
}
