import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/data/services/geocoding_service.dart';
import 'package:unievent_360/data/services/location_service.dart';
import 'package:unievent_360/data/services/route_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';
import 'package:unievent_360/features/maps/screens/map_picker_screen.dart';
import 'package:unievent_360/features/maps/screens/venue_map_screen.dart';
import 'package:unievent_360/features/maps/widgets/leave_now_banner.dart';
import 'package:unievent_360/features/maps/widgets/place_widgets.dart';
import 'package:unievent_360/features/maps/widgets/route_widgets.dart';
import 'package:unievent_360/features/maps/widgets/venue_info_panel.dart';
import 'package:unievent_360/providers/auth_provider.dart';

import '../helpers/osrm_fake.dart';

/// M04 — Leave Now banner, venue panel, Venue Map + Map Picker screens.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const web = Size(1280, 800);
  final photonNearby = jsonEncode({
    'features': [
      for (final (name, value, lng) in [
        ('Shahi Cafe', 'cafe', 71.7650),
        ('Campus Book Shop', 'books', 71.7655),
      ])
        {
          'properties': {
            'name': name,
            'osm_key': value == 'cafe' ? 'amenity' : 'shop',
            'osm_value': value,
            'countrycode': 'PK',
          },
          'geometry': {
            'coordinates': [lng, 29.3792],
          },
        },
    ],
  });

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> pumpBox(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
    await settle(tester, 10);
  }

  group('LeaveNowBanner', () {
    final start = DateTime(2026, 10, 20, 15);

    testWidgets('urgent: "Leave Now! Event in 1 hr"', (tester) async {
      var closed = false;
      await pumpBox(
        tester,
        LeaveNowBanner(
          startAt: start,
          travel: const Duration(minutes: 55),
          clock: () => DateTime(2026, 10, 20, 14),
          onClose: () => closed = true,
        ),
      );
      expect(find.text('Leave Now! Event in 1 hr'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss'));
      expect(closed, isTrue);
      await finish(tester);
    });

    testWidgets('early: shows the leave-by time', (tester) async {
      await pumpBox(
        tester,
        LeaveNowBanner(
          startAt: start,
          travel: const Duration(minutes: 25),
          clock: () => DateTime(2026, 10, 20, 12),
        ),
      );
      expect(
        find.textContaining(RegExp(r'^Leave by 2:25\sPM · Event in 3 hr$')),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('hidden outside the 3 h window', (tester) async {
      await pumpBox(
        tester,
        LeaveNowBanner(startAt: start, clock: () => DateTime(2026, 10, 20, 9)),
      );
      expect(find.textContaining('Event in'), findsNothing);
      await finish(tester);
    });
  });

  group('VenueInfoPanel', () {
    const est = TravelEstimate(
      distanceKm: 2.3,
      duration: Duration(minutes: 15),
    );

    testWidgets('design: name, distance, ETA, chips, both buttons', (
      tester,
    ) async {
      var directions = 0, calls = 0;
      await pumpBox(
        tester,
        VenueInfoPanel(
          venue: DemoVenues.auditorium,
          estimate: est,
          access: LocationAccess.granted,
          onDirections: () => directions++,
          onCall: () => calls++,
          onLocationAction: () {},
        ),
      );
      expect(find.text('IUB Main Auditorium'), findsOneWidget);
      expect(find.text('Faculty of Computing, IUB Bahawalpur'), findsOneWidget);
      expect(find.text('2.3 km away'), findsOneWidget);
      expect(find.text('~15 min by car'), findsOneWidget);
      for (final f in ['Wi-Fi', 'AC', 'Parking', 'Projector']) {
        expect(find.text(f), findsOneWidget);
      }
      await tester.tap(find.text('Get Directions'));
      await tester.tap(find.text('Call Venue'));
      expect((directions, calls), (1, 1));
      expect(find.text('About this venue'), findsOneWidget);
      expect(find.text('800 seats'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('no phone → no Call button; denied → enable chip', (
      tester,
    ) async {
      var asked = 0;
      await pumpBox(
        tester,
        VenueInfoPanel(
          venue: DemoVenues.auditorium,
          access: LocationAccess.denied,
          onDirections: () {},
          onLocationAction: () => asked++,
          showDetails: false,
        ),
      );
      expect(find.text('Call Venue'), findsNothing);
      expect(find.text('About this venue'), findsNothing);
      await tester.tap(find.text('Enable location for distance & ETA'));
      expect(asked, 1);
      await finish(tester);
    });

    testWidgets('locating shows a hint, approx. ETA is labelled', (
      tester,
    ) async {
      await pumpBox(
        tester,
        VenueInfoPanel(
          venue: DemoVenues.auditorium,
          locating: true,
          onDirections: () {},
          onLocationAction: () {},
        ),
      );
      expect(find.text('Finding your location…'), findsOneWidget);
      await pumpBox(
        tester,
        VenueInfoPanel(
          venue: DemoVenues.auditorium,
          estimate: const TravelEstimate(
            distanceKm: 6.4,
            duration: Duration(minutes: 15),
            approximate: true,
          ),
          onDirections: () {},
          onLocationAction: () {},
        ),
      );
      expect(find.text('~15 min by car (approx.)'), findsOneWidget);
      await finish(tester);
    });
  });

  group('routes', () {
    final pts = straightRoute();
    final plan = RouteService.parse(jsonDecode(osrmJson(pts)), TravelMode.car)!;

    testWidgets('panel: modes, Start, Steps, Maps app', (tester) async {
      var started = 0, steps = 0, maps = 0;
      TravelMode? picked;
      await pumpBox(
        tester,
        VenueInfoPanel(
          venue: DemoVenues.auditorium,
          estimate: plan.estimate,
          mode: TravelMode.car,
          access: LocationAccess.granted,
          modeSelector: TravelModeSelector(
            selected: TravelMode.car,
            estimateFor: (m) => m == TravelMode.walk ? null : plan.estimate,
            isRouting: (m) => m == TravelMode.cycle,
            isAvailable: (m) => m != TravelMode.walk,
            onSelected: (m) => picked = m,
          ),
          onStart: () => started++,
          onSteps: () => steps++,
          onDirections: () => maps++,
          onLocationAction: () {},
        ),
      );
      expect(find.text('10 min'), findsNWidgets(2));
      expect(find.text('Too far'), findsOneWidget);
      expect(find.text('~10 min by car'), findsOneWidget);
      expect(find.text('Get Directions'), findsNothing);
      await tester.tap(find.text('Start'));
      await tester.tap(find.text('Steps'));
      await tester.tap(find.text('Open in Maps app'));
      await tester.tap(find.byTooltip('Cycle'));
      await tester.tap(find.byTooltip('Walk — too far'));
      expect((started, steps, maps, picked), (1, 1, 1, TravelMode.cycle));
      await finish(tester);
    });

    testWidgets('steps list + instruction card + summary + arrived', (
      tester,
    ) async {
      var ended = 0, done = 0;
      await pumpBox(
        tester,
        Column(
          children: [
            NavInstructionCard(
              index: 1,
              step: plan.steps[1],
              toStepM: 347,
              then: plan.steps[2],
            ),
            NavSummaryBar(
              remaining: const Duration(minutes: 8),
              remainingM: 3200,
              arrivalAt: DateTime(2026, 10, 20, 17, 47),
              onEnd: () => ended++,
            ),
            RouteStepsList(steps: plan.steps, current: 1),
            ArrivedCard(venueName: 'IUB Main Auditorium', onDone: () => done++),
          ],
        ),
      );
      expect(find.text('350 m'), findsOneWidget);
      expect(find.text('Turn left onto Canal Road'), findsNWidgets(2));
      expect(find.text('Then'), findsOneWidget);
      expect(find.text('8 min'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'3\.2 km · Arrive 5:47\sPM')),
        findsOneWidget,
      );
      expect(find.text('Head out on University Road'), findsOneWidget);
      expect(find.text('You have arrived'), findsOneWidget);
      await tester.tap(find.text('End'));
      await tester.tap(find.text('Done'));
      expect((ended, done), (1, 1));
      await finish(tester);
    });
  });

  group('screens', () {
    // Location on; permission not granted unless [granted].
    const geo = MethodChannel('flutter.baseflow.com/geolocator');
    const updates = EventChannel('flutter.baseflow.com/geolocator_updates');
    final pts = straightRoute();
    var granted = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    setUp(() {
      granted = false;
      messenger.setMockMethodCallHandler(geo, (call) async {
        return switch (call.method) {
          'isLocationServiceEnabled' => true,
          'checkPermission' || 'requestPermission' => granted ? 2 : 0,
          'getCurrentPosition' => {
            'latitude': pts.first.latitude,
            'longitude': pts.first.longitude,
            'timestamp': 0,
            'accuracy': 5.0,
          },
          _ => null,
        };
      });
      messenger.setMockStreamHandler(
        updates,
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(geo, null);
      messenger.setMockStreamHandler(updates, null);
    });

    Future<void> pumpScreen(
      WidgetTester tester,
      Widget screen, {
      Size size = phone,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final prefs = await SharedPreferences.getInstance();
      final auth = AuthProvider(minSplash: Duration.zero)
        ..debugSignInAs(UserRole.student);
      final router = GoRouter(
        initialLocation: '/m',
        routes: [GoRoute(path: '/m', builder: (_, _) => screen)],
      );
      addTearDown(router.dispose);
      final client = MockClient(
        (req) async => switch (req.url.host) {
          'routing.openstreetmap.de' => http.Response(osrmJson(pts), 200),
          'photon.komoot.io' => http.Response(photonNearby, 200),
          _ => http.Response(jsonEncode([]), 200),
        },
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<SharedPreferences>.value(value: prefs),
            ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
            ChangeNotifierProvider.value(value: auth),
            Provider(create: (_) => VenueRepository()),
            Provider(create: (_) => RouteService(client: client)),
            Provider(create: (_) => GeocodingService(client: client)),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await settle(tester, 15);
    }

    testWidgets('Venue Map (phone): top bar, sheet, recenter', (tester) async {
      await pumpScreen(
        tester,
        const VenueMapScreen(venueId: DemoVenues.auditoriumId),
      );
      expect(find.text('IUB Main Auditorium'), findsWidgets);
      expect(find.byTooltip('Share location'), findsOneWidget);
      expect(find.text('Get Directions'), findsOneWidget);
      expect(find.text('Call Venue'), findsOneWidget);
      expect(find.byTooltip('My location'), findsOneWidget);
      expect(find.byTooltip('Satellite view'), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      // Permission not granted → the alternative flow chip.
      expect(find.text('Enable location for distance & ETA'), findsOneWidget);
      await tester.tap(find.byTooltip('Satellite view'));
      await settle(tester, 3);
      expect(find.byTooltip('Map view'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Venue Map (web): map + side panel + shortcuts', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const VenueMapScreen(venueId: DemoVenues.auditoriumId),
        size: web,
      );
      expect(find.text('Copy location link'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('KEYBOARD SHORTCUTS'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await settle(tester, 4);
      expect(find.text('About this venue'), findsOneWidget);
      expect(find.byTooltip('Zoom in (+)'), findsOneWidget);
      expect(find.text('Get Directions'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('phone: route → Start → navigation → End', (tester) async {
      granted = true;
      await pumpScreen(
        tester,
        const VenueMapScreen(venueId: DemoVenues.auditoriumId),
      );
      await settle(tester, 15);
      expect(find.byTooltip('Car'), findsOneWidget);
      expect(find.text('~10 min by car'), findsOneWidget);
      expect(find.text('Open in Maps app'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await settle(tester);
      expect(find.text('Turn left onto Canal Road'), findsOneWidget);
      expect(find.text('2.0 km'), findsOneWidget);
      expect(find.text('Then'), findsOneWidget);
      expect(find.text('10 min'), findsOneWidget);
      expect(find.text('Simulate drive'), findsOneWidget);
      expect(find.byTooltip('Share location'), findsNothing);
      await tester.tap(find.byTooltip('Mute voice (M)'));
      await settle(tester, 3);
      expect(find.byTooltip('Unmute voice (M)'), findsOneWidget);
      await tester.tap(find.byTooltip('Steps'));
      await settle(tester);
      expect(find.text('Route steps'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await settle(tester);
      await tester.tap(find.text('End'));
      await settle(tester);
      expect(find.byTooltip('Share location'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('web: steps in panel, N starts, Esc ends', (tester) async {
      granted = true;
      await pumpScreen(
        tester,
        const VenueMapScreen(venueId: DemoVenues.auditoriumId),
        size: web,
      );
      await settle(tester, 15);
      expect(find.text('ROUTE · 3 STEPS'), findsOneWidget);
      expect(find.text('Steps'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await settle(tester);
      expect(find.text('STEPS'), findsOneWidget);
      expect(find.text('End'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('ROUTE · 3 STEPS'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('load error → Retry', (tester) async {
      await pumpScreen(tester, const VenueMapScreen(venueId: 'demo-none'));
      // Firestore is not configured in tests → error state with Retry.
      expect(find.text('Retry'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Map Picker: search box, address card, confirm', (
      tester,
    ) async {
      await pumpScreen(tester, const MapPickerScreen());
      expect(find.text('Search a place, shop or coordinates'), findsOneWidget);
      expect(find.text('SELECTED LOCATION'), findsOneWidget);
      expect(find.text('Confirm location'), findsOneWidget);
      expect(find.text('29.37900, 71.76470'), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Map Picker: nearby chips + map dots pick a place', (
      tester,
    ) async {
      await pumpScreen(tester, const MapPickerScreen());
      expect(find.text('NEARBY PLACES · TAP TO USE'), findsOneWidget);
      expect(find.byType(PoiMarker), findsNWidgets(2));
      final chip = find.descendant(
        of: find.byType(NearbyStrip),
        matching: find.text('Campus Book Shop'),
      );
      expect(chip, findsOneWidget);
      await tester.tap(chip);
      await settle(tester, 40);
      // Name is now the title of the selected location.
      expect(
        find.descendant(
          of: find.byType(NearbyStrip),
          matching: find.text('Campus Book Shop'),
        ),
        findsOneWidget,
      );
      expect(find.text('Campus Book Shop'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Map Picker: focus shows IUB picks; tap flies there', (
      tester,
    ) async {
      await pumpScreen(tester, const MapPickerScreen());
      await tester.tap(find.byType(TextField));
      await settle(tester);
      expect(find.text('IUB CAMPUSES'), findsOneWidget);
      expect(find.byType(PlaceSuggestions), findsOneWidget);
      await tester.tap(find.text('IUB Abbasia Campus'));
      await settle(tester, 20);
      expect(find.byType(PlaceSuggestions), findsNothing);
      expect(find.text('IUB Abbasia Campus'), findsOneWidget);
      expect(find.text('29.39830, 71.69102'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('Map Picker (web): floating panels, no overflow', (
      tester,
    ) async {
      await pumpScreen(tester, const MapPickerScreen(), size: web);
      expect(find.byTooltip('Zoom in'), findsOneWidget);
      expect(find.text('NEARBY PLACES · TAP TO USE'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
