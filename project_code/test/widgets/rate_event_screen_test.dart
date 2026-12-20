import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/core/theme/theme_provider.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/feedback_repository.dart';
import 'package:unievent_360/data/repositories/ticket_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/feedback/screens/rate_event_screen.dart';
import 'package:unievent_360/features/tickets/screens/my_tickets_screen.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';
import 'package:unievent_360/providers/settings_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/feedback_fakes.dart';
import '../helpers/notification_fakes.dart';

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// M11 — Rate Event (phone / small + keyboard / web) and the My Tickets
/// "Rate" entry point.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);

  // The screens use the real clock → dates relative to now.
  final now = DateTime.now();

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

  /// Lazy list → scroll the target into view, then tap it.
  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester, 4);
    await tester.tap(f);
    await settle(tester);
  }

  Future<FakeFirebaseFirestore> pumpApp(
    WidgetTester tester, {
    String? location,
    Size size = phone,
    List<TicketStatus> seats = const [TicketStatus.used, TicketStatus.active],
    Map<String, dynamic>? rated,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = (await tester.runAsync(() async {
      final db = await seedFeedback(now: now, seats: seats);
      await db.doc(FirestorePaths.event('ai')).update({'coverUrl': ''});
      if (rated != null) {
        await db.doc(FirestorePaths.feedback('ai', 'stu')).set(rated);
      }
      return db;
    }))!;
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: location ?? RouteNames.feedback('ai'),
      routes: [
        GoRoute(
          path: RouteNames.feedbackPattern,
          builder: (_, s) => RateEventScreen(
            eventId: s.pathParameters['eventId']!,
            initial: switch (s.extra) {
              final EventModel e => e,
              _ => null,
            },
          ),
        ),
        GoRoute(
          path: RouteNames.studentTickets,
          builder: (_, _) => const MyTicketsScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(student()),
          ),
          ChangeNotifierProvider<SettingsProvider>(
            create: (_) => FakeSettings(settingsRepoOf(db)),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<FeedbackRepository?>.value(value: feedbackRepo(db, now)),
          Provider<TicketRepository?>.value(
            value: TicketRepository(firestore: db, clock: () => now),
          ),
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

  testWidgets('phone: emoji + stars in sync, submit saves the rating', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    expect(find.text('How was your experience?'), findsOneWidget);
    expect(find.textContaining('Attended on'), findsOneWidget);
    expect(find.text('Tap a star to rate'), findsOneWidget);
    for (final e in ['😡', '😞', '😐', '😊', '😍']) {
      expect(find.text(e), findsOneWidget);
    }

    await tester.tap(find.text('😊'));
    await settle(tester);
    expect(find.text('Good'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.star_rounded).at(4));
    await settle(tester);
    expect(find.text('Excellent'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Brilliant sessions');
    await tapOn(tester, find.text('Networking'));
    await tapOn(tester, find.text('Submit Feedback'));
    await flush(tester);
    expect(find.text('Thank you!'), findsOneWidget);

    final fb = (await tester.runAsync(
      () => docData(db, FirestorePaths.feedback('ai', 'stu')),
    ))!;
    expect(fb['rating'], 5);
    expect(fb['review'], 'Brilliant sessions');
    expect(fb['quickTags'], ['Networking']);

    await tester.tap(find.text('Done'));
    await flush(tester);
    expect(find.byType(MyTicketsScreen), findsOneWidget);
    await settle(tester, 20);
  });

  testWidgets('edit mode: prefilled, Update after a change', (tester) async {
    await pumpApp(
      tester,
      rated: {
        'uid': 'stu',
        'name': 'Ahmer Ali',
        'rating': 3,
        'ticketId': 'x',
        'review': 'Okay event',
        'quickTags': ['On Time'],
        'createdAt': now.subtract(const Duration(hours: 5)),
      },
    );
    expect(find.text('Okay'), findsOneWidget);
    expect(find.text('Okay event'), findsOneWidget);
    expect(find.textContaining('You rated this event on'), findsOneWidget);
    await tapOn(tester, find.text('Update Feedback'));
    expect(find.text('Feedback updated!'), findsNothing);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 900));
    await settle(tester, 4);
    await tester.tap(find.text('😍'));
    await settle(tester);
    await tapOn(tester, find.text('Update Feedback'));
    await flush(tester);
    expect(find.text('Feedback updated!'), findsOneWidget);
    await settle(tester, 20);
  });

  testWidgets('not attended: reason, no form', (tester) async {
    await pumpApp(tester, seats: const [TicketStatus.active]);
    expect(find.text('Attendees only'), findsOneWidget);
    expect(find.textContaining('scanned at the gate'), findsOneWidget);
    expect(find.text('Submit Feedback'), findsNothing);
  });

  testWidgets('small phone + keyboard: no overflow', (tester) async {
    await pumpApp(tester, size: small);
    await tapOn(tester, find.text('😐'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await settle(tester, 4);
    expect(find.text('Okay'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.showKeyboard(find.byType(TextField));
    await settle(tester);
    await tapOn(tester, find.text('Submit Feedback'));
    await flush(tester);
    expect(find.text('Thank you!'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settle(tester, 20);
  });

  testWidgets('web: event summary beside the form', (tester) async {
    await pumpApp(tester, size: web);
    expect(find.text('10 ratings so far'), findsOneWidget);
    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('Submit Feedback'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Tickets: Rate chip on the attended event', (tester) async {
    await pumpApp(tester, location: RouteNames.studentTickets);
    await tester.tap(find.text('Past').first);
    await flush(tester);
    await flush(tester);
    expect(find.text('Rate'), findsOneWidget);
    await tester.tap(find.text('Rate'));
    await flush(tester);
    await flush(tester);
    expect(find.text('How was your experience?'), findsOneWidget);
    await settle(tester, 20);
  });
}
