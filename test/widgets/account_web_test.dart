import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/features/profile/screens/delete_account_screen.dart';
import 'package:unievent_360/features/profile/screens/edit_profile_screen.dart';
import 'package:unievent_360/features/profile/screens/interests_screen.dart';
import 'package:unievent_360/features/profile/widgets/interest_tile.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/profile_provider.dart';

/// Web Polish W5 — Edit Profile, Interests and Delete Account inside the
/// web "Account center" (sub-menu, sections, unsaved-changes guard).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpPage(
    WidgetTester tester,
    String path,
    Widget screen, {
    Size size = const Size(1280, 900),
    UserRole role = UserRole.student,
    bool inFrame = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final auth = AuthProvider(minSplash: Duration.zero)..debugSignInAs(role);
    final router = GoRouter(
      initialLocation: path,
      routes: [
        GoRoute(
          path: path,
          builder: (_, _) => inFrame ? WebFrameScope(child: screen) : screen,
        ),
        GoRoute(
          path: '/:any',
          builder: (_, s) => Scaffold(body: Text('PAGE ${s.uri}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(create: (_) => ProfileProvider(auth: auth)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('Edit profile (web)', () {
    testWidgets('sections, save bar slides in, Discard resets', (tester) async {
      await pumpPage(tester, RouteNames.editProfile, const EditProfileScreen());
      expect(find.text('Public profile'), findsAtLeast(1));
      expect(find.text('Profile photo'), findsOneWidget);
      expect(find.text('University account'), findsOneWidget);
      expect(find.text('Roll number'), findsOneWidget);

      AnimatedSlide bar() => tester.widget<AnimatedSlide>(
        find.ancestor(
          of: find.text('You have unsaved changes'),
          matching: find.byType(AnimatedSlide),
        ),
      );
      expect(bar().offset, isNot(Offset.zero)); // hidden

      await tester.enterText(find.byType(TextFormField).first, 'New Name');
      await settle(tester);
      expect(bar().offset, Offset.zero); // visible
      expect(find.text('Unsaved'), findsOneWidget);

      await tester.tap(find.text('Discard'));
      await settle(tester);
      expect(find.text('New Name'), findsNothing);
      expect(bar().offset, isNot(Offset.zero));
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('sub-menu asks before leaving with unsaved edits', (
      tester,
    ) async {
      await pumpPage(tester, RouteNames.editProfile, const EditProfileScreen());
      await tester.enterText(find.byType(TextFormField).first, 'New Name');
      await settle(tester);

      await tester.tap(find.text('Password'));
      await settle(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await settle(tester);
      expect(find.text('New Name'), findsNWidgets(2)); // still here

      await tester.tap(find.text('Password'));
      await settle(tester);
      await tester.tap(find.text('Discard').last); // the dialog's button
      await settle(tester);
      expect(find.text('PAGE ${RouteNames.changePassword}'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('inside the web frame at 760 px → still the web page', (
      tester,
    ) async {
      await pumpPage(
        tester,
        RouteNames.editProfile,
        const EditProfileScreen(),
        size: const Size(760, 800),
        inFrame: true,
      );
      expect(find.text('LIVE PREVIEW'), findsOneWidget);
      expect(find.text('Profile photo'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Interests (web)', () {
    testWidgets('chips appear and can be removed; goal text updates', (
      tester,
    ) async {
      await pumpPage(tester, RouteNames.interests, const InterestsScreen());
      expect(find.text('Your picks'), findsOneWidget);
      expect(find.textContaining('Nothing picked yet'), findsOneWidget);
      expect(find.byType(InterestTile), findsWidgets);

      await tester.tap(find.text('Technology'));
      await settle(tester);
      expect(find.byTooltip('Remove Technology'), findsOneWidget);
      expect(
        find.text('Pick 2 more for better recommendations.'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Remove Technology'));
      await settle(tester);
      expect(find.byTooltip('Remove Technology'), findsNothing);
      expect(find.textContaining('Nothing picked yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('search filters the grid', (tester) async {
      await pumpPage(tester, RouteNames.interests, const InterestsScreen());
      await tester.enterText(find.byType(TextField).first, 'mus');
      await settle(tester);
      expect(find.byType(InterestTile), findsOneWidget);
      await finish(tester);
    });
  });

  group('Delete account (web)', () {
    testWidgets('banner, list, step tracker, alternatives', (tester) async {
      await pumpPage(
        tester,
        RouteNames.deleteAccount,
        const DeleteAccountScreen(),
      );
      expect(find.text('This action cannot be undone'), findsOneWidget);
      expect(find.text('This will permanently delete:'), findsOneWidget);
      expect(find.text('Verify password'), findsOneWidget);
      expect(find.text('Need a break instead?'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'Secret@123');
      await settle(tester);
      await tester.tap(find.text('Continue'));
      await settle(tester);
      expect(
        find.text('Sign in with a real account to save changes.'),
        findsOneWidget,
      );
      expect(find.text('Are you sure?'), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('super admin → protected row in the account center', (
      tester,
    ) async {
      await pumpPage(
        tester,
        RouteNames.deleteAccount,
        const DeleteAccountScreen(),
        role: UserRole.superAdmin,
      );
      expect(find.text('Protected account'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await finish(tester);
    });
  });
}

/// Short frame loop (no pumpAndSettle — some animations repeat).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
