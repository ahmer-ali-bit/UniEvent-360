import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/features/profile/screens/edit_profile_screen.dart';
import 'package:unievent_360/features/profile/screens/interests_screen.dart';
import 'package:unievent_360/features/profile/screens/profile_screen.dart';
import 'package:unievent_360/features/profile/widgets/interest_tile.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/profile_provider.dart';

/// M02 Part 1 — Profile, Edit Profile and Interests screens with the debug
/// demo user (no Firebase). Phone + web sizes, zero overflow.
void main() {
  Future<AuthProvider> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    UserRole role = UserRole.student,
    bool signedIn = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = AuthProvider(minSplash: Duration.zero);
    if (signedIn) auth.debugSignInAs(role);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(create: (_) => ProfileProvider(auth: auth)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return auth;
  }

  /// Ends with a plain widget so repeating animations/timers stop.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('ProfileScreen', () {
    testWidgets('phone student: header, roll, stats, menu', (tester) async {
      await pumpScreen(tester, const ProfileScreen());
      expect(find.text('Ahmer Ali'), findsOneWidget);
      expect(find.text('Student'), findsOneWidget);
      expect(find.text('S23BINFT1M01017'), findsOneWidget);
      expect(find.text('Events Attended'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.text('Interest Tags'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Logout'), 200);
      expect(find.text('Logout'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('organizer: no stats, no interests', (tester) async {
      await pumpScreen(tester, const ProfileScreen(), role: UserRole.organizer);
      expect(find.text('Events Attended'), findsNothing);
      expect(find.text('Interest Tags'), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('small phone 320 px: no overflow', (tester) async {
      await pumpScreen(
        tester,
        const ProfileScreen(),
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: two-pane layout with Edit Profile button', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const ProfileScreen(),
        size: const Size(1280, 900),
        role: UserRole.admin,
      );
      expect(
        find.text('Manage your account, preferences and security'),
        findsOneWidget,
      );
      expect(find.text('SYSTEM'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('EditProfileScreen', () {
    testWidgets('missing profile shows a safe sign-in state', (tester) async {
      await pumpScreen(tester, const EditProfileScreen(), signedIn: false);
      expect(
        find.text('Please sign in again before editing your profile.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('locked fields, Save enables after a change', (tester) async {
      await pumpScreen(tester, const EditProfileScreen());
      expect(find.textContaining('Full Name', findRichText: true), findsOne);
      expect(find.text('Roll Number'), findsOneWidget);

      // Save (app bar) disabled at first.
      final save = find.widgetWithText(TextButton, 'Save');
      expect(tester.widget<TextButton>(save).onPressed, isNull);

      await tester.enterText(find.byType(TextFormField).first, 'Ahmer Abid');
      await tester.pump();
      expect(tester.widget<TextButton>(save).onPressed, isNotNull);
      // Phone is required (demo user has none yet).
      await tester.enterText(find.byType(TextFormField).at(1), '3001234567');
      await tester.pump();

      // Demo user cannot save → friendly toast, no crash.
      await tester.tap(save);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.text('Sign in with a real account to save changes.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: live preview updates while typing', (tester) async {
      await pumpScreen(
        tester,
        const EditProfileScreen(),
        size: const Size(1280, 900),
      );
      expect(find.text('LIVE PREVIEW'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'New Name');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('New Name'), findsNWidgets(2)); // field + preview
      expect(find.text('Unsaved'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('InterestsScreen', () {
    testWidgets('select tiles, counter + search', (tester) async {
      await pumpScreen(tester, const InterestsScreen());
      expect(find.text('0 selected'), findsOneWidget);
      expect(find.textContaining('Pick at least 3'), findsOneWidget);

      await tester.tap(find.text('Technology'));
      await tester.tap(find.text('Sports'));
      await tester.tap(find.text('Arts'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('3 selected'), findsOneWidget);
      expect(find.textContaining('Pick at least 3'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'mus');
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(InterestTile), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: 6 columns, no overflow', (tester) async {
      await pumpScreen(
        tester,
        const InterestsScreen(),
        size: const Size(1280, 900),
      );
      expect(find.byType(InterestTile), findsWidgets);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
