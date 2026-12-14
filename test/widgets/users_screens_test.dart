import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/app_chip.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';
import 'package:unievent_360/features/auth/screens/blocked_screen.dart';
import 'package:unievent_360/features/auth/screens/set_password_screen.dart';
import 'package:unievent_360/features/users/screens/super_overview_screen.dart';
import 'package:unievent_360/features/users/screens/user_management_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

/// M29 — User Management, Overview, Set Password and Blocked reason.
/// Phone + web sizes on a fake Firestore; zero overflow.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const web = Size(1440, 900);
  final sa = testUser(
    'sa',
    UserRole.superAdmin,
    name: 'Ahmer Boss',
    created: DateTime.utc(2026, 10, 9),
  );

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<FakeFirebaseFirestore> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Size size = phone,
    bool inFrame = false,
    UserModel? user,
    AuthProvider? auth,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = FakeFirebaseFirestore();
    await tester.runAsync(
      () => seedUsers(db, [
        sa,
        testUser('ad', UserRole.admin, name: 'Sara Admin'),
        testUser('or', UserRole.organizer, name: 'Omar Organizer'),
        for (var i = 0; i < 6; i++)
          testUser(
            's$i',
            UserRole.student,
            name: 'Student Number $i',
            roll: 'S23BINFT1M0101$i',
            created: DateTime.utc(2026, 10, 2, i),
          ),
      ]),
    );
    final prefs = await SharedPreferences.getInstance();
    final a = auth ?? (FakeAuth()..signIn(user ?? sa));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => inFrame ? WebFrameScope(child: screen) : screen,
        ),
        GoRoute(
          path: '/system/user/:uid/activity',
          builder: (_, s) => Scaffold(body: Text('PAGE ${s.uri}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: a),
          Provider<AdminUserRepository?>.value(
            value: AdminUserRepository(
              firestore: db,
              accounts: FakeStaffAccounts(),
            ),
          ),
          Provider.value(value: StatsRepository(firestore: db)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester);
    return db;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('UserManagementScreen', () {
    testWidgets('phone: list, total, role filter', (tester) async {
      await pumpScreen(tester, const UserManagementScreen());
      expect(find.text('User Management'), findsOneWidget);
      expect(find.text('total users'), findsOneWidget);
      expect(find.text('Ahmer Boss'), findsOneWidget);
      expect(find.text('Add Staff'), findsOneWidget);

      final chip = find.widgetWithText(SelectableChip, 'Organizer');
      await tester.ensureVisible(chip);
      await settle(tester, 3);
      await tester.tap(chip);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(find.text('Omar Organizer'), findsOneWidget);
      expect(find.text('Ahmer Boss'), findsNothing);
      expect(find.text('matching users'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('phone: select → promote FAB → confirm', (tester) async {
      final db = await pumpScreen(tester, const UserManagementScreen());
      await tester.longPress(find.text('Student Number 5'));
      await settle(tester, 4);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Promote to Admin (1)'), findsOneWidget);

      await tester.tap(find.text('Promote to Admin (1)'));
      await settle(tester, 6);
      expect(find.text('Confirm Promotion'), findsOneWidget);
      await tester.tap(find.text('Confirm Promotion'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(find.text('1 promoted'), findsOneWidget);
      final d = await tester.runAsync(() => db.doc('users/s5').get());
      expect(d!.data()!['role'], 'admin');
      await finish(tester);
    });

    testWidgets('deactivate needs a reason', (tester) async {
      await pumpScreen(tester, const UserManagementScreen());
      await tester.tap(find.byTooltip('Actions').at(1));
      await settle(tester, 4);
      await tester.tap(find.text('Deactivate'));
      await settle(tester, 6);
      expect(find.text('Deactivate Account'), findsOneWidget);
      await tester.tap(find.text('Deactivate').last);
      await settle(tester, 3);
      expect(find.textContaining('at least 5 characters'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('phone: create staff account → credentials', (tester) async {
      await pumpScreen(tester, const UserManagementScreen());
      await tester.tap(find.text('Add Staff'));
      await settle(tester, 8);
      expect(find.text('Create Staff Account'), findsOneWidget);
      expect(find.text('Admin'), findsWidgets);

      await tester.tap(find.byIcon(Icons.admin_panel_settings_rounded).last);
      await settle(tester, 4);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Sana Ahmed');
      await tester.enterText(fields.at(1), 's23binft1m01099@iub.edu.pk');
      await tester.enterText(fields.at(2), '3001234567');
      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await settle(tester, 4);
      expect(find.textContaining('Student emails can only'), findsOneWidget);

      // Organizer: a student's roll email is fine.
      await tester.ensureVisible(find.byIcon(Icons.event_note_rounded).last);
      await tester.tap(find.byIcon(Icons.event_note_rounded).last);
      await settle(tester, 4);
      expect(find.text('From the roll number'), findsOneWidget);
      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester, 12);
      expect(find.text('Organizer account created'), findsOneWidget);
      expect(find.text('s23binft1m01099@iub.edu.pk'), findsWidgets);
      await finish(tester);
    });

    testWidgets('web: table + activity side panel', (tester) async {
      await pumpScreen(
        tester,
        const UserManagementScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('Roll No. & Dept'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('S23BINFT1M01015'), findsOneWidget);

      await tester.ensureVisible(find.text('Omar Organizer'));
      await settle(tester, 3);
      await tester.tap(find.text('Omar Organizer'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(find.text('User Activity'), findsOneWidget);
      expect(find.text('TIMELINE'), findsOneWidget);
      expect(find.text('Registered on UniEvent 360'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Admin cannot promote to Admin', (tester) async {
      await pumpScreen(
        tester,
        const UserManagementScreen(),
        user: testUser('ad', UserRole.admin, name: 'Sara Admin'),
      );
      await tester.longPress(find.text('Student Number 5'));
      await settle(tester, 4);
      expect(find.textContaining('Promote to Admin'), findsNothing);
      await finish(tester);
    });

    testWidgets('demo preview shows a friendly notice', (tester) async {
      await pumpScreen(
        tester,
        const UserManagementScreen(),
        auth: AuthProvider(minSplash: Duration.zero)
          ..debugSignInAs(UserRole.superAdmin),
      );
      expect(find.text('Not available in preview'), findsOneWidget);
      await finish(tester);
    });
  });

  group('SuperOverviewScreen', () {
    for (final (label, size, frame) in [
      ('phone', phone, false),
      ('web', web, true),
    ]) {
      testWidgets('$label: every card', (tester) async {
        await pumpScreen(
          tester,
          const SuperOverviewScreen(),
          size: size,
          inFrame: frame,
        );
        // Above the fold on both sizes: the hero and the pipeline.
        expect(find.text('SYSTEM HEALTH'), findsOneWidget);
        expect(find.text('All systems healthy'), findsOneWidget);
        expect(find.text('No incidents'), findsOneWidget);

        // Metric labels are upper-case in the hero.
        for (final label in ['USERS', 'EVENTS', 'REVENUE', 'TO REVIEW']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }

        // The workflow strip is the operator's queue view, and it always
        // shows the full pipeline even when the counts are not measured.
        expect(find.text('Event Workflow'), findsOneWidget);
        expect(find.text('Waiting approval'), findsOneWidget);
        expect(find.text('Live now'), findsOneWidget);
        expect(find.text('Support queue'), findsOneWidget);

        // The header is the first child of the lazy list, so check its avatar
        // before scrolling away (a scrolled-off child is disposed).
        expect(
          find.byTooltip('My profile'),
          frame ? findsNothing : findsOneWidget,
        );

        // Everything below is built lazily, so scroll each block into view
        // instead of assuming the viewport fits it. Scroll down only, in page
        // order: alerts, roles, then the audit log and the actions.
        await tester.scrollUntilVisible(
          find.text('Critical Alerts'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await settle(tester, 4);
        expect(find.textContaining('All clear'), findsOneWidget);

        // Role Distribution sits below the pipeline, so a phone only builds it
        // once it is scrolled into view (the page is a lazy ListView).
        await tester.scrollUntilVisible(
          find.text('Role Distribution'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await settle(tester, 4);
        expect(find.text('Role Distribution'), findsOneWidget);
        expect(find.text('Users'), findsWidgets);

        await tester.scrollUntilVisible(
          find.text('Recent Audit Logs'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await settle(tester, 4);

        // The actions and the Firebase strip are the last blocks of the page.
        await tester.scrollUntilVisible(
          find.text('Firebase Spark'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await settle(tester, 4);
        expect(find.text('Quick Actions'), findsOneWidget);
        expect(find.text('Create Admin'), findsOneWidget);
        // Firebase is a strip on this page, not a card.
        expect(find.text('Firebase Spark'), findsOneWidget);
        expect(find.textContaining('Writes'), findsWidgets);
        await finish(tester);
      });
    }
  });

  group('auth screens', () {
    testWidgets('Set Password validates the form', (tester) async {
      await pumpScreen(tester, const SetPasswordScreen());
      expect(find.text('Set your password.'), findsOneWidget);
      await tester.ensureVisible(find.text('Save & Continue'));
      await tester.tap(find.text('Save & Continue'));
      await settle(tester, 4);
      expect(find.text('Please enter the temporary password'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Blocked shows the deactivation reason', (tester) async {
      final blocked = UserModel.fromMap({
        ...testUser('x', UserRole.student).toMap(),
        'isActive': false,
        'statusReason': 'Fake bookings reported',
      }, 'x');
      await pumpScreen(tester, const BlockedScreen(), user: blocked);
      expect(find.text('Fake bookings reported'), findsOneWidget);
      await finish(tester);
    });
  });
}
