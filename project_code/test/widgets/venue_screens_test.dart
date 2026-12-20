import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/models/venue_model.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/data/services/cloudinary_service.dart';
import 'package:unievent_360/features/venues/screens/venue_form_screen.dart';
import 'package:unievent_360/features/venues/screens/venues_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

/// M27 — Venues list + Add / Edit Venue, phone and web, fake Firestore.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Map preview tile cache (flutter_map) asks for a cache folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);
  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> flush(WidgetTester tester, [int steps = 12]) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester, steps);
  }

  Future<FakeFirebaseFirestore> pumpApp(
    WidgetTester tester, {
    Size size = phone,
    bool inFrame = false,
    bool seed = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = FakeFirebaseFirestore();
    if (seed) await tester.runAsync(() => seedVenues(db, venueWorld));
    final prefs = await SharedPreferences.getInstance();
    Widget frame(Widget w) => inFrame ? WebFrameScope(child: w) : w;
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => frame(const VenuesScreen())),
        GoRoute(
          path: '/a/venue/new',
          builder: (_, _) => frame(const VenueFormScreen()),
        ),
        GoRoute(
          path: '/a/venue/:id/edit',
          builder: (_, s) => frame(
            VenueFormScreen(
              venueId: s.pathParameters['id'],
              initial: s.extra is VenueModel ? s.extra as VenueModel : null,
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(
            value: FakeAuth()..signIn(admin),
          ),
          Provider.value(value: VenueRepository(firestore: db)),
          Provider.value(value: FakeCloudinary() as CloudinaryService),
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

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Future<Map<String, dynamic>> venueDoc(
    WidgetTester tester,
    FakeFirebaseFirestore db,
    String id,
  ) async {
    final snap = await tester.runAsync(
      () => db.doc(FirestorePaths.venue(id)).get(),
    );
    return snap!.data()!;
  }

  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  group('Venues list', () {
    testWidgets('phone: cards, totals, search and status filter', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.text('Campus Venues'), findsOneWidget);
      expect(find.text('Main Auditorium'), findsOneWidget);
      expect(find.text('CS Lab 1'), findsOneWidget);
      expect(find.text('Add Venue'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'lab');
      await settle(tester, 6);
      expect(find.text('Main Auditorium'), findsNothing);
      expect(find.text('CS Lab 1'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'zzz');
      await settle(tester, 6);
      expect(find.text('No matching venues'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await settle(tester);
      expect(find.text('Main Auditorium'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('deactivate → confirm dialog → saved + toast', (tester) async {
      final db = await pumpApp(tester);
      final deactivate = find.text('Deactivate').first; // A–Z: CS Lab 1
      await tester.ensureVisible(deactivate);
      await settle(tester, 4);
      await tester.tap(deactivate);
      await flush(tester);
      expect(find.text('Deactivate venue?'), findsOneWidget);
      await tester.tap(find.text('Deactivate').last);
      await flush(tester);
      expect((await venueDoc(tester, db, 'v2'))['isActive'], isFalse);
      expect((await venueDoc(tester, db, 'v1'))['isActive'], isTrue);
      expect(find.text('CS Lab 1 deactivated'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('empty database → empty state (debug seed)', (tester) async {
      await pumpApp(tester, seed: false);
      expect(find.text('No venues yet'), findsOneWidget);
      await tester.tap(find.text('Seed IUB venues'));
      await flush(tester, 20);
      expect(find.text('Main Auditorium'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pumpApp(tester, size: small);
      expect(find.text('Main Auditorium'), findsOneWidget);
      await tester.drag(list.first, const Offset(0, -600));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: header + grid', (tester) async {
      await pumpApp(tester, size: web, inFrame: true);
      expect(find.text('Campus venues'), findsOneWidget);
      expect(find.text('Old Room'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Venue form', () {
    testWidgets('new: empty save shows the errors', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Add Venue'));
      await flush(tester);
      expect(find.text('Add Venue'), findsWidgets);
      expect(find.text('BASIC INFO'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await settle(tester);
      expect(find.text('Venue name is required'), findsOneWidget);
      expect(find.text('Please fix the highlighted fields.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('edit: stepper + save → list updated', (tester) async {
      final db = await pumpApp(tester);
      await tester.tap(find.text('Edit').at(1)); // A–Z: CS Lab 1, Main…
      await flush(tester);
      expect(find.text('Edit Venue'), findsOneWidget);
      expect(find.text('Main Auditorium'), findsOneWidget);
      await tester.tap(find.byTooltip('Increase'));
      await settle(tester, 3);
      expect(find.text('501'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await flush(tester, 20);
      expect((await venueDoc(tester, db, 'v1'))['capacity'], 501);
      expect(find.text('Changes saved'), findsOneWidget);
      expect(find.text('Campus Venues'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('leaving with changes asks to discard', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Edit').first);
      await flush(tester);
      await tester.enterText(find.byType(TextFormField).first, 'New name');
      await settle(tester, 3);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      await nav.maybePop();
      await settle(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Discard').last);
      await settle(tester);
      expect(find.text('Campus Venues'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('opened by URL loads the venue; web 2 columns', (tester) async {
      await pumpApp(tester, size: web, inFrame: true);
      GoRouter.of(
        tester.element(find.byType(VenuesScreen)),
      ).push('/a/venue/v2/edit');
      await flush(tester, 20);
      expect(find.text('CS Lab 1'), findsWidgets);
      expect(find.text('LOCATION'), findsOneWidget);
      expect(find.text('Ctrl / ⌘ + S saves · Esc goes back'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('small phone form: no overflow', (tester) async {
      await pumpApp(tester, size: small);
      await tester.tap(find.text('Edit').first);
      await flush(tester);
      await tester.drag(list.first, const Offset(0, -2000));
      await settle(tester);
      expect(find.text('Save Changes'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
