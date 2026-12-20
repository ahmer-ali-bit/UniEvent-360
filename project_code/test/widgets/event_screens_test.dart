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
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/core/widgets/web_frame_scope.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/data/services/cloudinary_service.dart';
import 'package:unievent_360/features/events/screens/drafts_screen.dart';
import 'package:unievent_360/features/events/screens/event_form_screen.dart';
import 'package:unievent_360/features/events/screens/event_preview_screen.dart';
import 'package:unievent_360/features/events/screens/organizer_dashboard_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

/// M18 — Organizer Dashboard, Create / Edit wizard, Preview and Drafts,
/// phone + web, on fake Firestore.
void main() {
  setUpAll(FakeFirebaseFirestore.new);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);
  final org = testUser('org', UserRole.organizer, name: 'Ali Organizer');

  // Real clock: widget code uses DateTime.now(). No cover URLs: network
  // images would open the image cache database (not available in tests).
  final soon = DateTime.now().add(const Duration(days: 3));
  final world = [
    for (final e in [
      testEvent(
        'live',
        title: 'AI Innovation Summit',
        status: EventStatus.approved,
        start: soon,
        end: soon.add(const Duration(hours: 3)),
      ),
      testEvent(
        'pen',
        title: 'Robotics Expo 2026',
        status: EventStatus.pending,
        start: soon,
        end: soon.add(const Duration(hours: 2)),
      ),
      testEvent('dr', title: 'Career Fair Draft', draftStep: 2),
    ])
      e.copyWith(coverUrl: ''),
  ];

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
    required String at,
    Size size = phone,
    bool inFrame = false,
    bool seed = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = FakeFirebaseFirestore();
    await tester.runAsync(() async {
      await seedVenues(db, venueWorld);
      if (seed) await seedEvents(db, world);
    });
    final prefs = await SharedPreferences.getInstance();
    Widget frame(Widget w) => inFrame ? WebFrameScope(child: w) : w;
    final router = GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(
          path: RouteNames.organizerDashboard,
          builder: (_, _) => frame(const OrganizerDashboardScreen()),
        ),
        GoRoute(
          path: RouteNames.organizerCreate,
          builder: (_, _) => frame(const CreateEventTab()),
        ),
        GoRoute(
          path: RouteNames.organizerDrafts,
          builder: (_, _) => frame(const DraftsScreen()),
        ),
        GoRoute(
          path: RouteNames.organizerEditEventPattern,
          builder: (_, s) => frame(
            EventFormScreen(
              eventId: s.pathParameters['id'],
              initial: s.extra is EventModel ? s.extra as EventModel : null,
            ),
          ),
        ),
        GoRoute(
          path: RouteNames.organizerPreviewPattern,
          builder: (_, s) => frame(
            EventPreviewScreen(
              eventId: s.pathParameters['id']!,
              args: s.extra is EventPreviewArgs
                  ? s.extra as EventPreviewArgs
                  : null,
            ),
          ),
        ),
        GoRoute(
          path: RouteNames.organizerReportPattern,
          builder: (_, _) => const Scaffold(body: Text('Report page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(
            value: FakeAuth()..signIn(org),
          ),
          Provider.value(value: EventRepository(firestore: db)),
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
    await flush(tester);
    return db;
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  group('Organizer Dashboard', () {
    testWidgets('phone: overview, quick actions, tabs, cards', (tester) async {
      await pumpApp(tester, at: RouteNames.organizerDashboard);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Total Events'), findsOneWidget);
      expect(find.text('Issue Walk-in Ticket'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('AI Innovation Summit'),
        300,
        scrollable: list.first,
      );
      expect(find.text('Robotics Expo 2026'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Pending').last,
        -200,
        scrollable: list.first,
      );
      await tester.tap(find.text('Pending').last);
      await flush(tester);
      await tester.scrollUntilVisible(
        find.text('Robotics Expo 2026'),
        300,
        scrollable: list.first,
      );
      expect(find.text('Awaiting admin review'), findsWidgets);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: KPI cards and events table', (tester) async {
      await pumpApp(
        tester,
        at: RouteNames.organizerDashboard,
        size: web,
        inFrame: true,
      );
      expect(find.text('Drafts'), findsWidgets);
      expect(find.text('Booked'), findsOneWidget);
      expect(find.text('AI Innovation Summit'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('small phone: no overflow', (tester) async {
      await pumpApp(tester, at: RouteNames.organizerDashboard, size: small);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  group('Create / Edit wizard', () {
    testWidgets('phone: Next shows the error, title field works', (
      tester,
    ) async {
      await pumpApp(tester, at: RouteNames.organizerCreate);
      expect(find.text('Step 1: Basic Information'), findsOneWidget);
      expect(find.text('Next: Media & Speakers'), findsOneWidget);

      await tester.tap(find.text('Next: Media & Speakers'));
      await flush(tester);
      expect(find.text('Event title is required'), findsWidgets);

      await tester.enterText(find.byType(TextField).first, 'AI Summit 2026');
      await settle(tester);
      expect(find.text('AI Summit 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('small phone with keyboard: no overflow', (tester) async {
      await pumpApp(tester, at: RouteNames.organizerCreate, size: small);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: step rail + live preview', (tester) async {
      await pumpApp(
        tester,
        at: RouteNames.organizerCreate,
        size: web,
        inFrame: true,
      );
      for (final t in [
        'Basic Information',
        'Media & Speakers',
        'Tickets & Pricing',
        'Settings & Submit',
      ]) {
        expect(find.text(t), findsWidgets);
      }
      expect(find.text('LIVE PREVIEW'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    for (final (name, size) in [('small phone', small), ('web', web)]) {
      testWidgets('$name: outside venue shows name + map picker', (
        tester,
      ) async {
        await pumpApp(
          tester,
          at: RouteNames.organizerCreate,
          size: size,
          inFrame: size == web,
        );
        final other = find.text('Outside university');
        await tester.ensureVisible(other);
        await tester.tap(other);
        await flush(tester);
        expect(find.textContaining('Venue name', findRichText: true), findsOne);
        expect(find.text('Pick on Map'), findsOneWidget);
        expect(find.textContaining('not checked for time clashes'), findsOne);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Inside university'));
        await flush(tester);
        expect(find.text('Choose a campus location from map'), findsOneWidget);
        expect(find.text('Pick on Map'), findsNothing);
        await finish(tester);
      });
    }

    testWidgets('resumed draft opens at its next step', (tester) async {
      await pumpApp(tester, at: RouteNames.organizerEditEvent('dr'));
      expect(find.text('Edit Draft'), findsWidgets);
      expect(find.text('Step 3: Tickets & Pricing'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('small phone: every step fits', (tester) async {
      await pumpApp(
        tester,
        at: RouteNames.organizerEditEvent('dr'),
        size: small,
      );
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Back').last);
        await flush(tester);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Step 1: Basic Information'), findsOneWidget);
      await finish(tester);
    });

    testWidgets("someone else's event is not found", (tester) async {
      final db = await pumpApp(tester, at: RouteNames.organizerCreate);
      await tester.runAsync(
        () => db
            .doc(FirestorePaths.event('x'))
            .set(testEvent('x', organizerId: 'other').toMap()),
      );
      GoRouter.of(
        tester.element(find.byType(Scaffold).first),
      ).go(RouteNames.organizerEditEvent('x'));
      await flush(tester);
      await flush(tester);
      expect(find.text('Event not found'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Preview', () {
    testWidgets('loads the event by id and shows Edit', (tester) async {
      await pumpApp(tester, at: RouteNames.organizerPreview('dr'));
      expect(find.text('Career Fair Draft'), findsWidgets);
      expect(find.text('This is how students will see your event'), findsOne);
      expect(find.text('Edit'), findsWidgets);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });

  testWidgets('web preview: event page + Edit', (tester) async {
    await pumpApp(
      tester,
      at: RouteNames.organizerPreview('live'),
      size: web,
      inFrame: true,
    );
    expect(find.text('AI Innovation Summit'), findsWidgets);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  group('Drafts', () {
    testWidgets('resume + delete with confirm', (tester) async {
      final db = await pumpApp(tester, at: RouteNames.organizerDrafts);
      expect(find.text('My Drafts'), findsWidgets);
      expect(find.text('Career Fair Draft'), findsOneWidget);
      expect(find.text('Resume Editing'), findsOneWidget);

      await tester.tap(find.text('Delete Draft'));
      await settle(tester);
      await tester.tap(find.text('Delete').last);
      await flush(tester);
      await flush(tester);
      expect(find.text('Career Fair Draft'), findsNothing);
      final snap = await tester.runAsync(
        () => db.doc(FirestorePaths.event('dr')).get(),
      );
      expect(snap!.exists, isFalse);
      await finish(tester);
    });

    testWidgets('empty state on web', (tester) async {
      await pumpApp(
        tester,
        at: RouteNames.organizerDrafts,
        size: web,
        inFrame: true,
        seed: false,
      );
      expect(find.text('No saved drafts'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
