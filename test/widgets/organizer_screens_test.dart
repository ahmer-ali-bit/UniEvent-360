import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/organizer_repository.dart';
import 'package:unievent_360/features/users/screens/all_organizers_screen.dart';
import 'package:unievent_360/features/users/screens/user_management_screen.dart';
import 'package:unievent_360/features/users/widgets/organizer_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/organizer_fakes.dart';
import '../helpers/user_admin_fakes.dart';

/// M26 — Admin "User Search & Promote" + All Organizers, phone and web,
/// on a fake Firestore; zero overflow.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const web = Size(1440, 900);
  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Lets fake Firestore futures finish, then animations.
  Future<void> flush(WidgetTester tester, [int steps = 12]) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester, steps);
  }

  Future<FakeFirebaseFirestore> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Size size = phone,
    bool inFrame = false,
    UserModel? user,
    bool seed = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = FakeFirebaseFirestore();
    await tester.runAsync(() async {
      if (seed) {
        await seedOrganizerWorld(db);
      } else {
        await seedUsers(db, [admin]);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    final auth = FakeAuth()..signIn(user ?? admin);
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
        GoRoute(
          path: '/a/organizers',
          builder: (_, _) => const AllOrganizersScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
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
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await flush(tester);
    return db;
  }

  /// The vertical page list (not the search field / suggestion strip).
  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Future<Map<String, dynamic>?> userDoc(
    WidgetTester tester,
    FakeFirebaseFirestore db,
    String uid,
  ) async {
    final snap = await tester.runAsync(
      () => db.doc(FirestorePaths.user(uid)).get(),
    );
    return snap?.data();
  }

  group('Admin Users tab (User Search & Promote)', () {
    testWidgets('phone: cards, suggestions and the latest promotion', (
      tester,
    ) async {
      await pumpScreen(tester, const UserManagementScreen());
      expect(find.text('User Management'), findsOneWidget);
      expect(find.text('Search Results'), findsOneWidget);
      expect(find.textContaining('users found'), findsOneWidget);
      expect(find.byType(PromoteUserCard), findsWidgets);
      expect(find.text('Suggested Users'), findsOneWidget);
      expect(find.text('High event attendance'), findsWidgets);
      expect(find.text('Helped in 6 events'), findsOneWidget);
      expect(
        find.textContaining('You promoted Riya Khan (S23BSCS1M01009)'),
        findsOneWidget,
      );
      expect(find.byTooltip('All organizers'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Make Organizer → confirm → role, audit and suggestions', (
      tester,
    ) async {
      final db = await pumpScreen(tester, const UserManagementScreen());
      await tester.scrollUntilVisible(
        find.textContaining('Roll: S23BINFT1M01010'),
        300,
        scrollable: list,
      );
      await settle(tester, 3);
      final card = find.ancestor(
        of: find.textContaining('Roll: S23BINFT1M01010'),
        matching: find.byType(PromoteUserCard),
      );
      await tester.tap(
        find.descendant(of: card, matching: find.text('Make Organizer')),
      );
      await settle(tester, 6);
      expect(find.textContaining('Make 1 user an Organizer'), findsOneWidget);
      await tester.tap(find.text('Make Organizer').last);
      await flush(tester);

      final d = await userDoc(tester, db, 's0');
      expect(d?['role'], 'organizer');
      expect(d?['organizerSince'], isNotNull);
      expect(find.text('1 made Organizer'), findsOneWidget);
      await tester.drag(list, const Offset(0, 3000));
      await settle(tester);
      expect(find.textContaining('You promoted Ayesha Noor'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('role chips filter the list', (tester) async {
      await pumpScreen(tester, const UserManagementScreen());
      await tester.tap(find.text('Organizer').first);
      await flush(tester);
      expect(find.text('Suggested Users'), findsNothing);
      expect(find.text('3 users found'), findsOneWidget);
      expect(find.text('Ali Raza'), findsOneWidget);
      expect(find.text('Ayesha Noor'), findsNothing);
      await finish(tester);
    });

    testWidgets('View All shows my promotions', (tester) async {
      await pumpScreen(tester, const UserManagementScreen());
      await tester.tap(find.text('View All'));
      await flush(tester);
      expect(find.text('My Recent Promotions'), findsOneWidget);
      expect(
        find.text('You promoted Riya Khan (S23BSCS1M01009) to Organizer'),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('demoting from ⋮ lists the events that stay', (tester) async {
      final db = await pumpScreen(tester, const UserManagementScreen());
      await tester.scrollUntilVisible(
        find.textContaining('Roll: S23BSCS1M01009'),
        300,
        scrollable: list,
      );
      await settle(tester, 3);
      final card = find.ancestor(
        of: find.textContaining('Roll: S23BSCS1M01009'),
        matching: find.byType(PromoteUserCard),
      );
      await tester.tap(
        find.descendant(of: card, matching: find.byTooltip('Actions')),
      );
      await settle(tester, 4);
      await tester.tap(find.text('Demote to Student'));
      await flush(tester);
      expect(find.text('2 upcoming events stay live'), findsOneWidget);
      expect(find.textContaining('Tech Expo 2026'), findsOneWidget);
      await tester.tap(find.text('Demote').last);
      await flush(tester);
      expect((await userDoc(tester, db, 'or1'))?['role'], 'student');
      await finish(tester);
    });

    testWidgets('web: table, All Organizers button and suggestions card', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const UserManagementScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.text('All Organizers'), findsOneWidget);
      expect(find.text('Roll No. & Dept'), findsOneWidget);
      expect(find.text('Suggested Users'), findsOneWidget);
      expect(find.byType(PromoteUserCard), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Super Admin keeps the M29 layout', (tester) async {
      await pumpScreen(
        tester,
        const UserManagementScreen(),
        user: testUser('sa', UserRole.superAdmin, name: 'Ahmer Boss'),
      );
      expect(find.text('Suggested Users'), findsNothing);
      expect(find.byType(PromoteUserCard), findsNothing);
      expect(find.byTooltip('All organizers'), findsNothing);
      await finish(tester);
    });
  });

  group('AllOrganizersScreen', () {
    testWidgets('phone: summary, sort and cards', (tester) async {
      await pumpScreen(tester, const AllOrganizersScreen());
      expect(find.text('All Organizers'), findsOneWidget);
      expect(find.text('active organizers'), findsOneWidget);
      expect(
        find.textContaining(
          "They've organized 44 events with an avg. rating of 4.5",
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('24 events'), findsOneWidget);
      expect(find.text('4.6'), findsOneWidget);
      expect(find.text('Since Oct 2024'), findsOneWidget);
      expect(find.text('Deactivated'), findsOneWidget);

      // By Date Added → newest organizer (active) first.
      await tester.ensureVisible(find.text('By Date Added'));
      await settle(tester, 3);
      await tester.tap(find.text('By Date Added'));
      await settle(tester);
      final names = tester
          .widgetList<OrganizerCard>(find.byType(OrganizerCard))
          .map((c) => c.user.name)
          .toList();
      expect(names.first, 'Ali Raza');
      expect(names.last, 'Hina Shah');
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('View Events lists the organizer’s events', (tester) async {
      await pumpScreen(tester, const AllOrganizersScreen());
      await tester.tap(find.text('View Events').first);
      await flush(tester);
      expect(find.text("Riya's Events"), findsOneWidget);
      expect(find.text('Tech Expo 2026'), findsOneWidget);
      expect(find.text('Old Seminar'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Deactivate needs a reason, then shows the chip', (
      tester,
    ) async {
      final db = await pumpScreen(tester, const AllOrganizersScreen());
      final card = find.ancestor(
        of: find.text('Ali Raza'),
        matching: find.byType(OrganizerCard),
      );
      await tester.tap(
        find.descendant(of: card, matching: find.byTooltip('Actions')),
      );
      await settle(tester, 4);
      await tester.tap(find.text('Deactivate').last);
      await settle(tester, 6);
      await tester.tap(find.text('Deactivate').last);
      await settle(tester, 4);
      expect(find.textContaining('at least 5 characters'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Left the society');
      await tester.tap(find.text('Deactivate').last);
      await flush(tester);
      final d = await userDoc(tester, db, 'or2');
      expect(d?['isActive'], isFalse);
      expect(d?['statusReason'], 'Left the society');
      expect(find.text('Deactivated'), findsNWidgets(2));
      await finish(tester);
    });

    testWidgets('Demote removes the card', (tester) async {
      final db = await pumpScreen(tester, const AllOrganizersScreen());
      final card = find.ancestor(
        of: find.text('Ali Raza'),
        matching: find.byType(OrganizerCard),
      );
      await tester.tap(
        find.descendant(of: card, matching: find.byTooltip('Actions')),
      );
      await settle(tester, 4);
      await tester.tap(find.text('Demote to Student'));
      await flush(tester);
      expect(find.textContaining('stay live'), findsNothing);
      await tester.tap(find.text('Demote').last);
      await flush(tester);
      expect((await userDoc(tester, db, 'or2'))?['role'], 'student');
      expect(find.text('Ali Raza'), findsNothing);
      expect(find.text('Ali Raza demoted'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('web: grid + dialog, zero overflow', (tester) async {
      await pumpScreen(
        tester,
        const AllOrganizersScreen(),
        size: web,
        inFrame: true,
      );
      expect(find.byType(OrganizerCard), findsNWidgets(3));
      await tester.tap(find.text('View Events').first);
      await flush(tester);
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('empty state when there are no organizers', (tester) async {
      await pumpScreen(tester, const AllOrganizersScreen(), seed: false);
      expect(find.text('No organizers yet'), findsOneWidget);
      await finish(tester);
    });
  });
}
