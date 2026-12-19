import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/features/auth/widgets/morph_submit_button.dart';
import 'package:unievent_360/features/profile/screens/change_password_screen.dart';
import 'package:unievent_360/features/profile/screens/delete_account_screen.dart';
import 'package:unievent_360/features/profile/screens/settings_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/profile_provider.dart';

/// M02 Part 2 — Settings, Change Password and Delete Account with the
/// debug demo user (no Firebase). Phone + web sizes, zero overflow.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'UniEvent 360',
      packageName: 'com.example.unievent_360',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Future<ThemeProvider> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    UserRole role = UserRole.student,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final theme = ThemeProvider(prefs);
    final auth = AuthProvider(minSplash: Duration.zero)..debugSignInAs(role);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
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
          ChangeNotifierProvider.value(value: theme),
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
    return theme;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('SettingsScreen', () {
    testWidgets('phone: sections, toggles, version', (tester) async {
      await pumpScreen(tester, const SettingsScreen());
      expect(find.text('NOTIFICATIONS'), findsOneWidget);
      expect(find.text('Event Reminders'), findsOneWidget);
      expect(find.text('Leave Now Alerts'), findsOneWidget);
      expect(find.byType(Switch), findsAtLeast(4));
      await tester.scrollUntilVisible(find.text('Delete Account'), 200);
      expect(find.text('Show Profile to Others'), findsNothing);
      expect(find.text('Change Password'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Version 1.0.0 (Build 1)'),
        200,
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('profile visibility setting remains for non-students', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const SettingsScreen(),
        role: UserRole.organizer,
      );
      expect(find.text('Show Profile to Others'), findsOneWidget);
      await finish(tester);

      await pumpScreen(
        tester,
        const SettingsScreen(),
        size: const Size(1280, 900),
        role: UserRole.organizer,
      );
      expect(find.text('Show Profile to Others'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('demo user: toggle flips, then reverts with a toast', (
      tester,
    ) async {
      await pumpScreen(tester, const SettingsScreen());
      Switch promo() => tester.widget<Switch>(find.byType(Switch).at(2));
      expect(promo().value, isFalse);
      await tester.tap(find.text('Promotional'));
      await tester.pump();
      expect(promo().value, isTrue); // optimistic
      await tester.pump(const Duration(milliseconds: 700)); // debounce
      await tester.pump(const Duration(milliseconds: 300));
      expect(promo().value, isFalse); // reverted
      expect(
        find.text('Sign in with a real account to save changes.'),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('theme selector switches to dark', (tester) async {
      final theme = await pumpScreen(tester, const SettingsScreen());
      await tester.scrollUntilVisible(find.text('Dark'), 200);
      await tester.tap(find.text('Dark'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(theme.mode, ThemeMode.dark);
      await finish(tester);
    });

    testWidgets('super admin: delete is replaced by "Protected"', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const SettingsScreen(),
        role: UserRole.superAdmin,
      );
      await tester.scrollUntilVisible(find.text('Protected account'), 200);
      expect(find.text('Delete Account'), findsNothing);
      await finish(tester);
    });

    testWidgets('320 px phone and 1280 px web: no overflow', (tester) async {
      await pumpScreen(
        tester,
        const SettingsScreen(),
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
      await pumpScreen(
        tester,
        const SettingsScreen(),
        size: const Size(1280, 900),
      );
      expect(find.text('Data & Privacy'), findsOneWidget);
      expect(find.text('Show Profile to Others'), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Data & Privacy opens a dialog on web', (tester) async {
      await pumpScreen(
        tester,
        const SettingsScreen(),
        size: const Size(1280, 900),
      );
      await tester.tap(find.text('Data & Privacy'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Copy my data'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('ChangePasswordScreen', () {
    testWidgets('button enables only when everything is valid', (tester) async {
      await pumpScreen(tester, const ChangePasswordScreen());
      MorphSubmitButton btn() =>
          tester.widget<MorphSubmitButton>(find.byType(MorphSubmitButton));
      expect(btn().onPressed, isNull);
      expect(find.text('Password must contain:'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Old@1234');
      await tester.enterText(fields.at(1), 'New@12345');
      await tester.enterText(fields.at(2), 'New@1234');
      await tester.pump();
      expect(btn().onPressed, isNull); // confirm doesn't match

      await tester.enterText(fields.at(2), 'New@12345');
      await tester.pump(const Duration(milliseconds: 600));
      expect(btn().onPressed, isNotNull);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('demo user: submit shows the friendly toast', (tester) async {
      await pumpScreen(tester, const ChangePasswordScreen());
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Old@1234');
      await tester.enterText(fields.at(1), 'New@12345');
      await tester.enterText(fields.at(2), 'New@12345');
      await tester.pump();
      await tester.ensureVisible(find.byType(MorphSubmitButton));
      await tester.tap(find.byType(MorphSubmitButton));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.text('Sign in with a real account to save changes.'),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('320 px phone, keyboard open, and web: no overflow', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const ChangePasswordScreen(),
        size: const Size(320, 640),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await finish(tester);
      await pumpScreen(
        tester,
        const ChangePasswordScreen(),
        size: const Size(1280, 900),
      );
      expect(find.text('Update your password'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('DeleteAccountScreen', () {
    testWidgets('step 1: list + password; demo user gets a toast', (
      tester,
    ) async {
      await pumpScreen(tester, const DeleteAccountScreen());
      expect(find.text('This action cannot be undone'), findsOneWidget);
      expect(find.text('Your certificates'), findsOneWidget);
      MorphSubmitButton btn() =>
          tester.widget<MorphSubmitButton>(find.byType(MorphSubmitButton));
      expect(btn().onPressed, isNull);

      await tester.enterText(find.byType(TextFormField), 'Secret@123');
      await tester.pump();
      expect(btn().onPressed, isNotNull);
      await tester.ensureVisible(find.byType(MorphSubmitButton));
      await tester.tap(find.byType(MorphSubmitButton));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.text('Sign in with a real account to save changes.'),
        findsOneWidget,
      );
      expect(find.text('Are you sure?'), findsNothing);
      await finish(tester);
    });

    testWidgets('super admin sees the protected view', (tester) async {
      await pumpScreen(
        tester,
        const DeleteAccountScreen(),
        role: UserRole.superAdmin,
      );
      expect(find.text('Protected account'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await finish(tester);
    });

    testWidgets('320 px phone and web two-pane: no overflow', (tester) async {
      await pumpScreen(
        tester,
        const DeleteAccountScreen(),
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
      await pumpScreen(
        tester,
        const DeleteAccountScreen(),
        size: const Size(1280, 900),
      );
      expect(find.text('This will permanently delete:'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
