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
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/qa_repository.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/qa/logic/qa_moderation_logic.dart';
import 'package:unievent_360/features/qa/screens/qa_moderation_screen.dart';
import 'package:unievent_360/features/qa/widgets/qa_moderation_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/feedback_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/qa_fakes.dart';
import '../helpers/user_admin_fakes.dart';

class _Online extends ConnectivityService {
  @override
  Future<bool> hasInternet() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// M23 — Q&A Moderation (phone / small + keyboard / web).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const phone = Size(390, 844);
  const small = Size(320, 640);
  const web = Size(1440, 900);
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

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

  Map<String, Map<String, dynamic>> base() => {
    'pin': questionDoc(
      at: ago(300),
      name: 'Priya Sharma',
      pinned: true,
      likes: 12,
      replyCount: 1,
      text: 'Will the session recordings be shared?',
      lastReply: replyDoc(
        text: 'Yes, within 48 hours.',
        at: ago(290),
        id: 'r0',
      ),
    ),
    'a': {
      ...questionDoc(
        at: ago(120),
        name: 'Rahul Mehta',
        likes: 8,
        reports: 2,
        reportedBy: ['x', 'y'],
        text: 'Is there a networking session?',
      ),
      'reportReasons': {'spam': 2},
    },
    'b': questionDoc(
      at: ago(60),
      name: 'Sneha Iyer',
      likes: 3,
      text: 'Can I get a refund?',
    ),
    'hid': questionDoc(
      at: ago(30),
      name: 'Amit Verma',
      hidden: true,
      text: 'Vegetarian meal options?',
    ),
  };

  Future<FakeFirebaseFirestore> pumpMod(
    WidgetTester tester, {
    Size size = phone,
    Map<String, Map<String, dynamic>>? questions,
    UserModel? user,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = (await tester.runAsync(
      () => seedQa(
        questions: questions ?? base(),
        replies: {
          'pin': [replyDoc(text: 'Yes, within 48 hours.', at: ago(290))],
        },
      ),
    ))!;
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: RouteNames.organizerQa('ai'),
      routes: [
        GoRoute(
          path: RouteNames.organizerQaPattern,
          builder: (_, s) =>
              QaModerationScreen(eventId: s.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(user ?? qaOrganizer()),
          ),
          ChangeNotifierProvider(
            create: (_) => ConnectivityProvider(_Online()),
          ),
          Provider<QaRepository?>.value(value: qaRepo(db)),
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

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester, 4);
  }

  Finder inCard(String text, Finder f) => find.descendant(
    of: find.ancestor(
      of: find.text(text),
      matching: find.byType(QaModQuestionCard),
    ),
    matching: f,
  );

  Future<Map<String, dynamic>> doc(
    WidgetTester tester,
    FakeFirebaseFirestore db,
    String qid,
  ) async => (await tester.runAsync(
    () => docData(db, FirestorePaths.question('ai', qid)),
  ))!;

  testWidgets('phone: stats, pinned card, chips, reply tile', (tester) async {
    await pumpMod(tester);
    expect(find.textContaining('Moderation', findRichText: true), findsWidgets);
    expect(find.text('AI for Tomorrow'), findsOneWidget);
    expect(find.text('Questions'), findsOneWidget);
    expect(find.text('Answered'), findsOneWidget);
    expect(find.text('PINNED'), findsOneWidget);
    expect(find.text('Will the session recordings be shared?'), findsOneWidget);
    expect(find.text('Yes, within 48 hours.'), findsOneWidget);
    expect(find.text('Organizer'), findsWidgets);
    expect(
      inCard('Priya Sharma', find.byTooltip('Edit reply')),
      findsOneWidget,
    );
    await scrollTo(tester, find.text('Can I get a refund?'));
    expect(inCard('Sneha Iyer', find.text('Needs reply')), findsOneWidget);
    await scrollTo(tester, find.text('Vegetarian meal options?'));
    expect(inCard('Amit Verma', find.text('Hidden')), findsOneWidget);
    expect(inCard('Amit Verma', find.text('Unhide')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settle(tester, 20);
  });

  testWidgets('reply: composer slides up, posts as Organizer', (tester) async {
    final db = await pumpMod(tester);
    await scrollTo(tester, find.text('Can I get a refund?'));
    await tester.tap(inCard('Sneha Iyer', find.text('Reply')));
    await settle(tester);
    expect(find.textContaining('Replying to:', findRichText: true), findsOne);
    expect(find.text('0/2000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Yes, until 3 days before.');
    await settle(tester, 3);
    expect(find.text('25/2000'), findsOneWidget);
    await tester.tap(find.text('Post Reply as Organizer'));
    await flush(tester);
    await flush(tester);
    final b = await doc(tester, db, 'b');
    expect(b['replyCount'], 1);
    expect((b['lastReply'] as Map)['text'], 'Yes, until 3 days before.');
    expect(find.text('Post Reply as Organizer'), findsNothing);
    expect(find.text('Reply posted'), findsOneWidget);
    await settle(tester, 30);
  });

  testWidgets('edit my reply → Save Changes → (edited)', (tester) async {
    final db = await pumpMod(tester);
    await tester.tap(inCard('Priya Sharma', find.byTooltip('Edit reply')));
    await settle(tester);
    expect(
      find.textContaining('Editing reply to:', findRichText: true),
      findsOne,
    );
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Yes, within 24 hours.');
    await settle(tester, 3);
    await tester.tap(find.text('Save Changes'));
    await flush(tester);
    await flush(tester);
    final last = (await doc(tester, db, 'pin'))['lastReply'] as Map;
    expect(last['text'], 'Yes, within 24 hours.');
    expect(find.text('Yes, within 24 hours.'), findsOneWidget);
    expect(find.text('(edited)'), findsOneWidget);
    await settle(tester, 30);
  });

  testWidgets('hide / unhide and pin limit', (tester) async {
    final db = await pumpMod(
      tester,
      questions: {
        ...base(),
        'p2': questionDoc(at: ago(400), pinned: true, text: 'Pinned two?'),
        'p3': questionDoc(at: ago(500), pinned: true, text: 'Pinned three?'),
      },
    );
    await scrollTo(tester, find.text('Can I get a refund?'));
    await tester.tap(inCard('Sneha Iyer', find.text('Pin')));
    await settle(tester, 4);
    expect(find.textContaining('up to 3'), findsOneWidget);
    await settle(tester, 40);
    await tester.tap(inCard('Sneha Iyer', find.text('Hide')));
    await flush(tester);
    expect((await doc(tester, db, 'b'))['isHidden'], isTrue);
    expect(inCard('Sneha Iyer', find.text('Unhide')), findsOneWidget);
    await tester.tap(inCard('Sneha Iyer', find.text('Unhide')));
    await flush(tester);
    expect((await doc(tester, db, 'b'))['isHidden'], isFalse);
    await settle(tester, 40);
  });

  testWidgets('reports sheet → Clear reports', (tester) async {
    final db = await pumpMod(tester);
    await scrollTo(tester, find.text('Is there a networking session?'));
    await tester.tap(inCard('Rahul Mehta', find.text('Report (2)')));
    await settle(tester);
    expect(find.text('Spam'), findsOneWidget);
    expect(find.textContaining('2 of 5 reports'), findsOneWidget);
    await tester.tap(find.text('Clear reports').last);
    await flush(tester);
    final a = await doc(tester, db, 'a');
    expect(a['reportCount'], 0);
    expect(a['reportedBy'], isEmpty);
    expect(find.text('Report (2)'), findsNothing);
    await settle(tester, 40);
  });

  testWidgets('filter pills + sort menu', (tester) async {
    await pumpMod(tester);
    await tester.tap(find.text('Unanswered'));
    await flush(tester);
    expect(find.text('Can I get a refund?'), findsOneWidget);
    expect(find.text('Will the session recordings be shared?'), findsNothing);
    expect(find.text('Vegetarian meal options?'), findsNothing);
    await tester.tap(find.text('Newest first'));
    await settle(tester, 4);
    await tester.tap(find.byType(CheckedPopupMenuItem<QaOrder>).last);
    await flush(tester);
    expect(find.text('Most liked'), findsOneWidget);
    await tester.tap(find.text('Hidden').first);
    await flush(tester);
    expect(find.text('Vegetarian meal options?'), findsOneWidget);
    expect(find.text('Can I get a refund?'), findsNothing);
    await settle(tester, 20);
  });

  testWidgets("another organizer sees 'Not your event'", (tester) async {
    await pumpMod(tester, user: testUser('o2', UserRole.organizer));
    expect(find.text('Not your event'), findsOneWidget);
    expect(find.byType(QaModQuestionCard), findsNothing);
    await settle(tester, 20);
  });

  testWidgets('small phone + keyboard + composer: no overflow', (tester) async {
    await pumpMod(tester, size: small);
    expect(tester.takeException(), isNull);
    await scrollTo(tester, find.text('Can I get a refund?'));
    await tester.tap(inCard('Sneha Iyer', find.byTooltip('Reply')));
    await settle(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.enterText(find.byType(TextField), 'x' * 300);
    await settle(tester);
    expect(find.text('300/2000'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settle(tester, 20);
  });

  testWidgets('web: reply panel, Ctrl+Enter posts, Esc closes', (tester) async {
    final db = await pumpMod(tester, size: web, user: qaAdmin());
    expect(find.byType(QaStatTile), findsNWidgets(4));
    expect(find.byTooltip('Moderation guide'), findsOneWidget);
    await tester.ensureVisible(inCard('Sneha Iyer', find.text('Reply')));
    await settle(tester, 4);
    await tester.tap(inCard('Sneha Iyer', find.text('Reply')));
    await settle(tester);
    expect(find.text('Post Reply as Admin'), findsOneWidget);
    expect(find.textContaining('Ctrl / Cmd + Enter'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Refunds open till Friday.');
    await settle(tester, 3);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await flush(tester);
    await flush(tester);
    expect((await doc(tester, db, 'b'))['replyCount'], 1);
    expect(find.text('Post Reply as Admin'), findsNothing);
    await settle(tester, 50); // toast gone
    await tester.ensureVisible(inCard('Rahul Mehta', find.text('Reply')));
    await settle(tester, 4);
    await tester.tap(inCard('Rahul Mehta', find.text('Reply')));
    await settle(tester);
    expect(find.text('Post Reply as Admin'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Post Reply as Admin'), findsNothing);
    expect(tester.takeException(), isNull);
    await settle(tester, 30);
  });
}
