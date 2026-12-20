import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unievent_360/core/constants/pref_keys.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';
import 'package:unievent_360/features/auth/screens/blocked_screen.dart';
import 'package:unievent_360/features/auth/screens/complete_profile_screen.dart';
import 'package:unievent_360/features/auth/screens/forgot_password_screen.dart';
import 'package:unievent_360/features/auth/screens/login_screen.dart';
import 'package:unievent_360/features/auth/screens/onboarding_screen.dart';
import 'package:unievent_360/features/auth/screens/register_screen.dart';
import 'package:unievent_360/features/auth/screens/reset_link_sent_screen.dart';
import 'package:unievent_360/features/auth/screens/verify_email_screen.dart';
import 'package:unievent_360/features/shell/boot_splash_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';

/// Every M01 screen on small phone / phone / keyboard open / tablet / web,
/// light + dark + big text. Any overflow or exception fails the test.
void main() {
  final screens = <String, Widget Function()>{
    'splash': () => const BootSplashScreen(),
    'onboarding': () => const OnboardingScreen(),
    'login': () => const LoginScreen(),
    'register': () => const RegisterScreen(),
    'verify': () => const VerifyEmailScreen(),
    'forgot': () => const ForgotPasswordScreen(initialEmail: 'a@iub.edu.pk'),
    'reset sent': () => const ResetLinkSentScreen(email: 'a@iub.edu.pk'),
    'complete profile': () => const CompleteProfileScreen(),
    'blocked': () => const BlockedScreen(),
  };

  // (name, logical size, dark, text scale, keyboard height)
  final cases = <(String, Size, bool, double, double)>[
    ('small phone', const Size(320, 568), false, 1.0, 0),
    ('small phone big text', const Size(320, 568), true, 1.3, 0),
    ('phone + keyboard', const Size(390, 844), false, 1.0, 336),
    ('tablet', const Size(820, 1180), true, 1.0, 0),
    ('web', const Size(1440, 900), false, 1.0, 0),
    ('short web window', const Size(1100, 620), true, 1.0, 0),
  ];

  for (final s in screens.entries) {
    for (final (name, size, dark, scale, keyboard) in cases) {
      testWidgets('${s.key} – $name', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.view.reset);

        final errors = <String>[];
        final old = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d.toString());

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<SharedPreferences>.value(value: prefs),
              ChangeNotifierProvider(
                create: (_) => AuthProvider(minSplash: Duration.zero),
              ),
              ChangeNotifierProvider(
                create: (_) => SettingsProvider(
                  SettingsRepository(audit: AuditRepository()),
                  enabled: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: dark ? ThemeMode.dark : ThemeMode.light,
              home: s.value(),
            ),
          ),
        );
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        FlutterError.onError = old;
        expect(errors, isEmpty, reason: errors.join('\n-----\n'));

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }

  group('interactions (small phone, big text)', () {
    Future<(SharedPreferences, List<String>)> pumpRouter(
      WidgetTester tester,
      String initial,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(320, 568) * 2;
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.reset);
      final errors = <String>[];
      FlutterError.onError = (d) => errors.add(d.toString());
      final router = GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(
            path: '/onboarding',
            builder: (_, _) => const OnboardingScreen(),
          ),
          GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
          GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN PAGE')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<SharedPreferences>.value(value: prefs),
            ChangeNotifierProvider(
              create: (_) => AuthProvider(minSplash: Duration.zero),
            ),
            ChangeNotifierProvider(
              create: (_) => SettingsProvider(
                SettingsRepository(audit: AuditRepository()),
                enabled: false,
              ),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      return (prefs, errors);
    }

    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('onboarding: Next → Next → Get Started saves the flag', (
      tester,
    ) async {
      final onError = FlutterError.onError;
      final (prefs, errors) = await pumpRouter(tester, '/onboarding');
      await tester.tap(find.text('Next'));
      await frames(tester);
      await tester.tap(find.text('Next'));
      await frames(tester);
      expect(find.text('Get Started'), findsOneWidget);
      await tester.tap(find.text('Get Started'));
      await frames(tester);
      expect(prefs.getBool(PrefKeys.onboardingDone), isTrue);
      expect(find.text('LOGIN PAGE'), findsOneWidget);
      FlutterError.onError = onError;
      expect(errors, isEmpty, reason: errors.join('\n-----\n'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('register: email roll detection + checklist + errors fit', (
      tester,
    ) async {
      final onError = FlutterError.onError;
      final (_, errors) = await pumpRouter(tester, '/register');
      final fields = find.byType(EditableText);
      // Email → roll number + department detected (no roll field anymore).
      await tester.enterText(fields.at(1), 's23binft1m01017@iub.edu.pk');
      await frames(tester);
      expect(find.text('S23BINFT1M01017'), findsOneWidget);
      expect(find.text('BS Information Technology'), findsOneWidget);
      // Non-IUB email → not allowed.
      await tester.enterText(fields.at(1), 'someone@gmail.com');
      await frames(tester);
      expect(find.textContaining('Only IUB university emails'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);
      // IUB email without a roll number → red error.
      await tester.enterText(fields.at(1), 'teacher@iub.edu.pk');
      await frames(tester);
      expect(find.textContaining('Use your student email'), findsOneWidget);
      await tester.enterText(fields.at(1), 's23binft1m01017@iub.edu.pk');
      await frames(tester);
      await tester.enterText(fields.at(3), 'abc');
      await frames(tester);
      // Submit empty-ish form → every error message must still fit.
      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await frames(tester);
      await tester.pump(const Duration(seconds: 4)); // toast goes away
      FlutterError.onError = onError;
      expect(errors, isEmpty, reason: errors.join('\n-----\n'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
