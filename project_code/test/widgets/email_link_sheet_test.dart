import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';
import 'package:unievent_360/features/auth/screens/reset_link_sent_screen.dart';
import 'package:unievent_360/features/auth/screens/verify_email_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';

/// "Link not working? Paste it here" on the Verify and Reset screens.
void main() {
  const verifyLink =
      'https://p.firebaseapp.com/__/auth/action'
      '?mode=verifyEmail&oobCode=V1&apiKey=&lang=en';
  const resetLink =
      'https://p.firebaseapp.com/__/auth/action'
      '?mode=resetPassword&oobCode=R1&apiKey=&lang=en';

  Future<List<String>> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final errors = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d.toString());
    addTearDown(() => FlutterError.onError = old);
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
        child: MaterialApp(theme: AppTheme.light(), home: screen),
      ),
    );
    await frames(tester);
    return errors;
  }

  Future<void> openSheet(WidgetTester tester) async {
    final button = find.text('Link not working? Paste it here');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await frames(tester);
  }

  Future<void> submit(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await frames(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets('verify: empty, wrong kind, then a real link', (tester) async {
    final errors = await pump(tester, const VerifyEmailScreen());
    await openSheet(tester);
    expect(find.text('Verify with the link'), findsOneWidget);
    expect(find.text('New password'), findsNothing);

    await submit(tester, 'Verify My Email');
    expect(find.text('Paste the link from the email'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, resetLink);
    await submit(tester, 'Verify My Email');
    expect(
      find.text('This is a password reset link, not a verification link'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField).first, verifyLink);
    await submit(tester, 'Verify My Email');
    // No Firebase in tests → the friendly "not set up" toast, sheet stays.
    expect(find.textContaining('not available in this build'), findsOneWidget);
    expect(find.text('Verify with the link'), findsOneWidget);
    expect(errors, isEmpty, reason: errors.join('\n'));
    await finish(tester);
  });

  testWidgets('reset: link + strong matching password', (tester) async {
    final errors = await pump(
      tester,
      const ResetLinkSentScreen(email: 'a@iub.edu.pk'),
    );
    await openSheet(tester);
    expect(find.text('Reset with the link'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), verifyLink);
    await tester.enterText(fields.at(1), 'weak');
    await tester.enterText(fields.at(2), 'other');
    await submit(tester, 'Save New Password');
    expect(
      find.text('This is a verification link, not a password reset link'),
      findsOneWidget,
    );
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);

    await tester.enterText(fields.at(0), 'Here it is: $resetLink');
    await tester.enterText(fields.at(1), 'New@1234');
    await tester.enterText(fields.at(2), 'New@1234');
    await submit(tester, 'Save New Password');
    expect(find.textContaining('not available in this build'), findsOneWidget);
    expect(errors, isEmpty, reason: errors.join('\n'));
    await finish(tester);
  });

  testWidgets('sheets fit a small phone with the keyboard open', (
    tester,
  ) async {
    for (final screen in const [
      VerifyEmailScreen(),
      ResetLinkSentScreen(email: 'a@iub.edu.pk'),
    ]) {
      final errors = await pump(tester, screen, size: const Size(320, 568));
      await openSheet(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await tester.tap(find.byType(TextFormField).first);
      await frames(tester);
      expect(errors, isEmpty, reason: errors.join('\n'));
      tester.view.resetViewInsets();
      await finish(tester);
    }
  });
}

Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
