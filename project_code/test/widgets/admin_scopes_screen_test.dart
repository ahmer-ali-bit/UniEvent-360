import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/organizer_repository.dart';
import 'package:unievent_360/features/users/screens/admin_scopes_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/tap_safely.dart';
import '../helpers/user_admin_fakes.dart';

/// Admin Scopes (Super Admin) on phone, small phone and web.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> flush(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester);
  }

  Future<FakeFirebaseFirestore> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool web = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = FakeFirebaseFirestore();
    await tester.runAsync(
      () => seedUsers(db, [
        approvalSuper,
        testUser('ad', UserRole.admin, name: 'Sara Admin'),
        withScope(testUser('ad3', UserRole.admin, name: 'Zara Khan')),
        approvalOrganizer,
      ]),
    );
    final prefs = await SharedPreferences.getInstance();
    const screen = AdminScopesScreen();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(
            value: FakeAuth()..signIn(approvalSuper),
          ),
          Provider<AdminUserRepository?>.value(
            value: AdminUserRepository(
              firestore: db,
              accounts: FakeStaffAccounts(),
            ),
          ),
          Provider<OrganizerRepository?>.value(
            value: OrganizerRepository(firestore: db),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: web ? const WebFrameScope(child: screen) : screen,
        ),
      ),
    );
    await flush(tester);
    await flush(tester);
    return db;
  }

  testWidgets('phone: KPIs, not-set first, set a scope', (tester) async {
    final db = await pump(tester);
    expect(find.text('Admin Scopes'), findsOneWidget);
    expect(find.text('Scope not set'), findsOneWidget);
    expect(find.text('1 organizer'), findsOneWidget);
    await tester.tap(find.text('Set scope'));
    await settle(tester);
    expect(find.text('Save scope'), findsOneWidget);
    await tester.tap(find.text('Faculty').last);
    await settle(tester);
    await tapTextSafely(tester, 'Select faculty');
    await settle(tester);
    await tester.tap(find.text('Faculty of Computing').last);
    await settle(tester);
    expect(find.textContaining('Faculty admin'), findsOneWidget);
    await tester.tap(find.text('Save scope'));
    await flush(tester);
    final d = await tester.runAsync(
      () => db.doc(FirestorePaths.user('ad3')).get(),
    );
    expect(d!.data()!['scopeCode'], 'FOC');
    expect(find.text('Scope not set'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small phone + web: no overflow', (tester) async {
    await pump(tester, size: const Size(320, 640));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await settle(tester);
    expect(tester.takeException(), isNull);

    await pump(tester, size: const Size(1440, 900), web: true);
    expect(find.text('Admin scopes'), findsOneWidget);
    expect(find.text('Change scope'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
