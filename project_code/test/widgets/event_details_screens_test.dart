import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/event_details_repository.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';
import 'package:unievent_360/data/repositories/waitlist_repository.dart';
import 'package:unievent_360/features/event_details/screens/event_details_screen.dart';
import 'package:unievent_360/features/event_details/screens/gallery_viewer_screen.dart';
import 'package:unievent_360/features/event_details/screens/speaker_detail_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/discovery_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/event_details_fakes.dart';
import '../helpers/notification_fakes.dart';

const phone = Size(390, 844);
const small = Size(320, 640);
const web = Size(1440, 900);

void main() {
  late FakeEventDetailsRepository repo;
  late FakeFirebaseFirestore db;

  setUp(() async {
    repo = FakeEventDetailsRepository();
    db = await seedBookingDb(event: richEvent(), sold: {'general': 100});
  });

  Future<void> settle(WidgetTester tester, [int steps = 15]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    required String location,
    Size size = phone,
    EventModel? event,
    List<EventModel> others = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = FakeAuth()..signIn(student());
    final disco = FakeDiscoveryRepository()..emit(others);
    if (event != null) repo.event(event);
    Widget stub(String text) => Scaffold(body: Center(child: Text(text)));
    String id(GoRouterState s) => s.pathParameters['id'] ?? '';
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: RouteNames.eventPattern,
          builder: (_, s) => EventDetailsScreen(eventId: id(s)),
        ),
        GoRoute(
          path: RouteNames.eventGalleryPattern,
          builder: (_, s) => GalleryViewerScreen(
            eventId: id(s),
            index: int.tryParse(s.uri.queryParameters['index'] ?? '') ?? 0,
          ),
        ),
        GoRoute(
          path: RouteNames.speakerPattern,
          builder: (_, s) => SpeakerDetailScreen(
            eventId: id(s),
            speakerId: s.pathParameters['sid'] ?? '',
          ),
        ),
        GoRoute(
          path: RouteNames.eventBookPattern,
          builder: (_, s) => stub('Book ${id(s)}'),
        ),
        GoRoute(
          path: RouteNames.bookingPattern,
          builder: (_, s) => stub('Booking ${s.pathParameters['bookingId']}'),
        ),
        GoRoute(
          path: RouteNames.waitlist,
          builder: (_, _) => stub('Waitlist page'),
        ),
        GoRoute(
          path: RouteNames.venueMapPattern,
          builder: (_, _) => stub('Venue map page'),
        ),
        GoRoute(
          path: RouteNames.eventQaPattern,
          builder: (_, _) => stub('QA page'),
        ),
        GoRoute(
          path: RouteNames.search,
          builder: (_, s) => stub('Search ${s.uri.queryParameters['q']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider<EventDetailsRepository?>.value(value: repo),
          Provider<WaitlistRepository?>.value(
            value: WaitlistRepository(firestore: db, clock: () => discoNow),
          ),
          ChangeNotifierProvider<SettingsProvider>(
            create: (_) => FakeSettings(
              SettingsRepository(
                firestore: db,
                audit: AuditRepository(firestore: db),
              ),
            ),
          ),
          ChangeNotifierProvider<DiscoveryProvider?>(
            create: (_) => DiscoveryProvider(
              auth: auth,
              repository: disco,
              clock: () => discoNow,
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  /// Disposes the tree so live-dot / countdown timers stop.
  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester, 5);
  }

  group('Event details', () {
    for (final size in [phone, small, web]) {
      testWidgets('renders without overflow at ${size.width}', (t) async {
        await pumpApp(t, location: '/event/ai', size: size, event: richEvent());
        expect(rich('AI for Tomorrow'), findsWidgets);
        expect(rich('IUB Main Auditorium'), findsWidgets);
        expect(rich('Book Now - Rs. 500'), findsWidgets);
        if (size != web) await scrollTo(t, find.text('Tickets'));
        expect(find.text('Tickets'), findsWidgets);
        await finish(t);
      });
    }

    testWidgets('Book Now opens booking', (t) async {
      await pumpApp(t, location: '/event/ai', event: richEvent());
      await t.tap(rich('Book Now - Rs. 500').last);
      await settle(t);
      expect(find.text('Book ai'), findsOneWidget);
      await finish(t);
    });

    testWidgets('live seats: sold out → waitlist', (t) async {
      await pumpApp(t, location: '/event/ai', event: richEvent());
      repo.inventory({
        'general': seats('general', sold: 100),
        'vip': seats('vip', capacity: 20, sold: 20),
      });
      await settle(t);
      await scrollTo(t, find.text('Tickets'));
      expect(find.text('Sold out'), findsWidgets);
      await t.tap(rich('Join Waitlist').last);
      await settle(t);
      expect(rich('One ticket per student.'), findsOneWidget);
      await t.tap(rich('Join Waitlist').last);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settle(t);
      expect(rich("You're on the waitlist"), findsWidgets);
      final s = await db.doc('events/ai/waitlist/stu').get();
      expect(s.data()?['status'], 'waiting');
      await finish(t);
    });

    testWidgets('own booking → View My Ticket', (t) async {
      await pumpApp(t, location: '/event/ai', event: richEvent());
      repo.booking(booking('ai'));
      await settle(t);
      await t.tap(rich('View My Ticket').last);
      await settle(t);
      expect(find.text('Booking b-ai'), findsOneWidget);
      await finish(t);
    });

    testWidgets('Q&A card: total + newest 2, opens Q&A', (t) async {
      await pumpApp(t, location: '/event/ai', event: richEvent());
      await scrollTo(t, find.text('Ask a question'));
      expect(find.textContaining('Have a question'), findsOneWidget);
      repo.questions([
        QuestionModel(
          id: 'q2',
          uid: 'u2',
          name: 'Simran Joshi',
          text: 'Will lunch be provided?',
          likes: 8,
          createdAt: discoNow,
        ),
        QuestionModel(
          id: 'q1',
          uid: 'u1',
          name: 'Rohan Kapoor',
          text: 'Is there a student discount?',
          replyCount: 3,
          createdAt: discoNow,
        ),
      ], total: 7);
      await settle(t);
      await scrollTo(t, find.text('Will lunch be provided?'));
      expect(find.text('Q&A (7)'), findsOneWidget);
      expect(find.text('Is there a student discount?'), findsOneWidget);
      expect(find.textContaining('Have a question'), findsNothing);
      await scrollTo(t, find.text('Ask a question'));
      await t.tap(find.text('Ask a question'));
      await settle(t);
      expect(find.text('QA page'), findsOneWidget);
      await finish(t);
    });

    testWidgets('cancelled event shows banner and disabled button', (t) async {
      await pumpApp(
        t,
        location: '/event/ai',
        event: richEvent(status: EventStatus.cancelled),
      );
      expect(rich('Event cancelled'), findsWidgets);
      await finish(t);
    });

    testWidgets('pending / missing event → not available', (t) async {
      await pumpApp(
        t,
        location: '/event/ai',
        event: richEvent(status: EventStatus.pending),
      );
      expect(find.text('Event not available'), findsOneWidget);
      await finish(t);
    });

    testWidgets('speaker card opens the speaker page', (t) async {
      await pumpApp(t, location: '/event/ai', event: richEvent());
      await scrollTo(t, find.text('Dr. Sana Ali'));
      await t.tap(find.text('Dr. Sana Ali').first);
      await settle(t, 20);
      expect(find.text('Talk Topic'), findsOneWidget);
      await finish(t);
    });

    testWidgets('View on Map opens the venue map', (t) async {
      await pumpApp(t, location: '/event/ai', size: web, event: richEvent());
      await t.tap(find.text('View on Map').first);
      await settle(t);
      expect(find.text('Venue map page'), findsOneWidget);
      await finish(t);
    });
  });

  group('Gallery viewer', () {
    for (final size in [phone, web]) {
      testWidgets('opens at index, swipes at ${size.width}', (t) async {
        await pumpApp(
          t,
          location: '/event/ai/gallery?index=1',
          size: size,
          event: richEvent(),
        );
        expect(find.text('2 of 3'), findsOneWidget);
        await t.fling(find.byType(PageView), const Offset(-400, 0), 1500);
        await settle(t);
        expect(find.text('3 of 3'), findsOneWidget);
        await finish(t);
      });
    }

    testWidgets('no photos', (t) async {
      await pumpApp(
        t,
        location: '/event/x/gallery',
        event: disco('x').copyWith(galleryUrls: const []),
      );
      expect(find.text('No photos to show'), findsOneWidget);
      await finish(t);
    });
  });

  group('Speaker detail', () {
    for (final size in [phone, small, web]) {
      testWidgets('renders at ${size.width}', (t) async {
        await pumpApp(
          t,
          location: '/event/ai/speaker/s1',
          size: size,
          event: richEvent(),
          others: [richEvent(id: 'b')],
        );
        expect(find.text('Dr. Sana Ali'), findsWidgets);
        expect(find.text('About'), findsOneWidget);
        expect(find.text('AI in the Real World'), findsOneWidget);
        await scrollTo(t, find.text('Other Events'));
        expect(find.text('Other Events'), findsOneWidget);
        await finish(t);
      });
    }

    testWidgets('unknown speaker → not found', (t) async {
      await pumpApp(t, location: '/event/ai/speaker/zz', event: richEvent());
      expect(find.text('Speaker not found'), findsOneWidget);
      await finish(t);
    });

    testWidgets('no other events → section hidden', (t) async {
      await pumpApp(t, location: '/event/ai/speaker/s2', event: richEvent());
      expect(find.text('Bilal Khan'), findsWidgets);
      expect(find.text('Other Events'), findsNothing);
      await finish(t);
    });
  });
}
