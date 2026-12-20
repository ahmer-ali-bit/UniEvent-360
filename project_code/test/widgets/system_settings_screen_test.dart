import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/core/widgets/widgets.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';
import 'package:unievent_360/features/settings/logic/settings_logic.dart';
import 'package:unievent_360/features/settings/screens/system_settings_screen.dart';
import 'package:unievent_360/features/settings/widgets/settings_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/feedback_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/settings_fakes.dart';

class _Loading extends FakeSettings {
  _Loading(super.repo);

  @override
  bool get isLoaded => false;
}

/// M32 — System Settings (phone / small / web).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  late FakeFirebaseFirestore db;
  late FakeSettings live;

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

  Future<void> pump(
    WidgetTester tester, {
    Size size = phone,
    bool loaded = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    db = (await tester.runAsync(seedSettings))!;
    final repo = settingsRepoOf(db);
    live = loaded ? FakeSettings(repo) : _Loading(repo);
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(
          path: '/start',
          builder: (_, _) => const Scaffold(body: Text('Start page')),
          routes: [
            GoRoute(
              path: 'settings',
              builder: (_, _) => const SystemSettingsScreen(),
            ),
          ],
        ),
        GoRoute(
          path: RouteNames.superOverview,
          builder: (_, _) => const Scaffold(body: Text('Overview page')),
        ),
        GoRoute(
          path: RouteNames.systemReportsExport,
          builder: (_, _) => const Scaffold(body: Text('Export page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(settingsSuper),
          ),
          Provider<SettingsRepository>.value(value: repo),
          ChangeNotifierProvider<SettingsProvider>.value(value: live),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    router.push('/start/settings');
    await settle(tester);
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

  Finder field(SettingField f) => find.descendant(
    of: find.byWidgetPredicate((w) => w is SettingNumberField && w.field == f),
    matching: find.byType(TextField),
  );

  Future<void> type(WidgetTester tester, SettingField f, String v) async {
    await tester.ensureVisible(field(f));
    await tester.enterText(field(f), v);
    await settle(tester, 4);
  }

  Finder saveButton() => find.descendant(
    of: find.byType(SettingsSaveBar),
    matching: find.textContaining('Save'),
  );

  bool saveEnabled(WidgetTester tester) =>
      tester.widget<SettingsSaveBar>(find.byType(SettingsSaveBar)).onSave !=
      null;

  for (final (name, size) in [
    ('phone', phone),
    ('small', small),
    ('web', web),
  ]) {
    testWidgets('renders every section on $name', (tester) async {
      await pump(tester, size: size);
      expect(find.text('PAYMENT MODE'), findsOneWidget);
      expect(find.text('Changes affect the entire platform'), findsOneWidget);
      expect(
        find.textContaining('Test payments only', findRichText: true),
        findsOneWidget,
      );
      for (final t in [
        'Registration Open',
        'Maintenance Mode',
        'Critical alerts to Super Admins',
      ]) {
        await tester.scrollUntilVisible(
          find.text(t),
          200,
          scrollable: find.byType(Scrollable).first,
        );
      }
      for (final f in SettingField.values) {
        expect(field(f), findsOneWidget);
      }
      expect(saveEnabled(tester), isFalse);
      if (size == web) expect(find.text('System Settings'), findsOneWidget);
      await finish(tester);
    });
  }

  testWidgets('skeleton until the settings arrive', (tester) async {
    await pump(tester, loaded: false);
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.byType(SettingNumberField), findsNothing);
    await finish(tester);
  });

  testWidgets('Live switch needs the word + a reason, then is pending', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.text('Live Mode'));
    expect(find.text('Switch to Live payments?'), findsOneWidget);
    expect(find.text('Payout accounts needed'), findsOneWidget);

    Finder dialogField(int i) => find
        .descendant(
          of: find.byType(ModeSwitchDialog),
          matching: find.byType(TextField),
        )
        .at(i);
    bool canSwitch() =>
        tester
            .widget<AppButton>(
              find.ancestor(
                of: find.text('Switch').last,
                matching: find.byType(AppButton),
              ),
            )
            .onPressed !=
        null;

    await tester.enterText(dialogField(0), 'live');
    await settle(tester, 2);
    await tester.enterText(dialogField(1), 'Final demo');
    await settle(tester, 2);
    expect(canSwitch(), isFalse, reason: 'word must be LIVE');
    await tester.enterText(dialogField(0), 'LIVE');
    await settle(tester, 2);
    expect(canSwitch(), isTrue);
    await tester.tap(find.text('Switch').last);
    await settle(tester);

    expect(
      find.textContaining('will start after you save', findRichText: true),
      findsOneWidget,
    );
    expect(saveEnabled(tester), isTrue);

    await tap(tester, saveButton());
    expect(find.text('Review changes'), findsOneWidget);
    expect(find.text('Sandbox (test)'), findsOneWidget);
    await tester.tap(find.text('Save').last);
    await flush(tester);
    await flush(tester);
    expect(
      (await tester.runAsync(() => settingsDoc(db)))!['paymentMode'],
      'live',
    );
    final logs = (await tester.runAsync(() => settingsLogs(db)))!;
    expect(logs['paymentModeChanged']!['reason'], 'Final demo');
    await finish(tester);
  });

  testWidgets('a bad number blocks save; a good one is saved + logged', (
    tester,
  ) async {
    await pump(tester);
    await type(tester, SettingField.seatHold, '45');
    expect(find.text('Between 5 and 20'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);

    await type(tester, SettingField.seatHold, '15');
    await type(tester, SettingField.maxTickets, '3');
    expect(find.text('Save 2 changes'), findsOneWidget);

    await tap(tester, saveButton());
    expect(find.text('Seat hold during payment'), findsWidgets);
    final reason = find.descendant(
      of: find.byType(ReviewChangesDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(reason, 'Exam week');
    await settle(tester, 2);
    await tester.tap(find.text('Save').last);
    await flush(tester);
    await flush(tester);

    final app = (await tester.runAsync(() => settingsDoc(db)))!;
    expect(app['reservationHoldMinutes'], 15);
    expect(app['maxTicketsPerUserPerEvent'], 3);
    final log = (await tester.runAsync(() => settingsLogs(db)))!;
    expect(log['settingsChanged']!['newValue'], {
      'maxTicketsPerUserPerEvent': 3,
      'reservationHoldMinutes': 15,
    });
    expect(find.text('Settings saved'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('maintenance asks first; discard restores', (tester) async {
    await pump(tester, size: web);
    await tap(tester, find.text('Maintenance Mode'));
    expect(find.text('Turn on maintenance?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await settle(tester);
    expect(saveEnabled(tester), isFalse);

    await tap(tester, find.text('Maintenance Mode'));
    await tester.tap(find.text('Turn on').last);
    await settle(tester);
    await type(tester, SettingField.feedbackWindow, '20');
    expect(find.text('Save 2 changes'), findsOneWidget);

    await tap(
      tester,
      find.descendant(
        of: find.byType(SettingsSaveBar),
        matching: find.text('Discard'),
      ),
    );
    await tester.tap(find.text('Discard').last);
    await settle(tester);
    expect(saveEnabled(tester), isFalse);
    expect(
      tester
          .widget<TextField>(field(SettingField.feedbackWindow))
          .controller!
          .text,
      '7',
    );
    await finish(tester);
  });

  testWidgets('another admin saves while I edit → banner', (tester) async {
    await pump(tester);
    await type(tester, SettingField.feedbackWindow, '20');
    live.set(const AppSettings(maxTicketsPerUserPerEvent: 8));
    await settle(tester);
    expect(find.text('Updated by someone else'), findsOneWidget);
    expect(
      tester.widget<TextField>(field(SettingField.maxTickets)).controller!.text,
      '8',
    );
    await tap(tester, find.text('Discard mine'));
    expect(find.text('Updated by someone else'), findsNothing);
    expect(
      tester
          .widget<TextField>(field(SettingField.feedbackWindow))
          .controller!
          .text,
      '7',
    );
    await finish(tester);
  });

  testWidgets('leaving with unsaved edits asks first', (tester) async {
    await pump(tester);
    await type(tester, SettingField.maxTickets, '4');
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Leave').last);
    await settle(tester);
    expect(find.text('Start page'), findsOneWidget);
    final app = (await tester.runAsync(
      () => db.doc(FirestorePaths.settingsApp).get(),
    ))!;
    expect(app.data()!['maxTicketsPerUserPerEvent'], 5);
    await finish(tester);
  });

  testWidgets('Reports section opens Export Reports', (tester) async {
    await pump(tester);
    await tap(tester, find.text('Export Reports'));
    expect(find.text('Export page'), findsOneWidget);
    await finish(tester);
  });
}
