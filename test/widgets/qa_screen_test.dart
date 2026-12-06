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
import 'package:unievent_360/features/qa/logic/qa_logic.dart';
import 'package:unievent_360/features/qa/screens/qa_screen.dart';
import 'package:unievent_360/features/qa/widgets/qa_widgets.dart';
import 'package:unievent_360/providers/auth_provider.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

import '../helpers/discovery_fakes.dart';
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

/// M12 — Event Q&A (phone / small + keyboard / web).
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
      at: ago(2880),
      name: 'Arjun Mehta',
      pinned: true,
      likes: 56,
      replyCount: 1,
      text: 'Will the session recordings be shared?',
      lastReply: replyDoc(
        text: 'Yes! Shared within 48 hours.',
        at: ago(2800),
        id: 'r0',
      ),
    ),
    'a': questionDoc(
      at: ago(120),
      name: 'Rohan Kapoor',
      likes: 12,
      replyCount: 3,
      text: 'Is there a student discount?',
      lastReply: replyDoc(text: 'Yes, 15% for groups.', at: ago(100), id: 'r2'),
    ),
    'b': questionDoc(
      at: ago(60),
      name: 'Simran Joshi',
      likes: 8,
      text: 'Will lunch be provided?',
    ),
    'mine': questionDoc(
      uid: 'stu',
      name: 'Ahmer Ali',
      at: ago(30),
      text: 'Is parking available?',
    ),
  };

  Future<FakeFirebaseFirestore> pumpQa(
    WidgetTester tester, {
    Size size = phone,
    Map<String, Map<String, dynamic>>? questions,
    Map<String, List<Map<String, dynamic>>> replies = const {},
    UserModel? user,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = (await tester.runAsync(
      () => seedQa(questions: questions ?? base(), replies: replies),
    ))!;
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: RouteNames.eventQa('ai'),
      routes: [
        GoRoute(
          path: RouteNames.eventQaPattern,
          builder: (_, s) => QaScreen(eventId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: RouteNames.eventPattern,
          builder: (_, _) => const Scaffold(body: Text('Event page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => FakeAuth()..signIn(user ?? student()),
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
    of: find.ancestor(of: find.text(text), matching: find.byType(QuestionCard)),
    matching: f,
  );

  testWidgets('phone: event card, pinned answer, cards and replies', (
    tester,
  ) async {
    await pumpQa(
      tester,
      replies: {
        'a': [
          replyDoc(text: 'First answer', at: ago(110)),
          replyDoc(text: 'Second answer', at: ago(105)),
          replyDoc(text: 'Yes, 15% for groups.', at: ago(100)),
        ],
      },
    );
    expect(find.text('AI for Tomorrow'), findsWidgets);
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('PINNED'), findsOneWidget);
    expect(find.text('Will the session recordings be shared?'), findsOneWidget);
    expect(find.textContaining('Asked by Arjun Mehta'), findsOneWidget);
    expect(find.text('Yes! Shared within 48 hours.'), findsOneWidget);
    expect(find.text('Organizer'), findsWidgets);
    expect(find.text('56'), findsOneWidget);

    await scrollTo(tester, find.text('Is there a student discount?'));
    expect(find.text('3 replies'), findsOneWidget);
    await tester.tap(find.text('View replies').last);
    await flush(tester);
    expect(find.text('First answer'), findsOneWidget);
    expect(find.text('Second answer'), findsOneWidget);
    expect(find.text('Hide replies'), findsOneWidget);
    await tester.tap(find.text('Hide replies'));
    await settle(tester);
    expect(find.text('First answer'), findsNothing);
    await settle(tester, 20);
  });

  testWidgets('like updates at once and on the server', (tester) async {
    final db = await pumpQa(tester);
    await scrollTo(tester, find.text('Will lunch be provided?'));
    expect(find.text('8'), findsOneWidget);
    await tester.tap(
      inCard('Will lunch be provided?', find.byTooltip('Like this question')),
    );
    await tester.pump();
    expect(find.text('9'), findsOneWidget);
    await flush(tester);
    final d = (await tester.runAsync(
      () => docData(db, FirestorePaths.question('ai', 'b')),
    ))!;
    expect(d['likes'], 9);
    expect(d['likedBy'], ['stu']);
    await settle(tester, 20);
  });

  testWidgets('ask: posts, NEW chip, Just posted', (tester) async {
    final db = await pumpQa(tester);
    await tester.enterText(find.byType(TextField), 'Hey');
    await tester.pump();
    final send = find.bySemanticsLabel('Send question');
    expect(send, findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'Can we connect with speakers?',
    );
    await settle(tester, 3);
    await tester.tap(find.byIcon(Icons.send_rounded));
    await flush(tester);
    await flush(tester);
    expect(find.text('Question posted'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('Just posted'), findsOneWidget);
    expect(find.text('Can we connect with speakers?'), findsOneWidget);
    final qs = (await tester.runAsync(
      () => db
          .collection('events/ai/questions')
          .where('text', isEqualTo: 'Can we connect with speakers?')
          .get(),
    ))!;
    expect(qs.docs, hasLength(1));
    await settle(tester, 30);
  });

  testWidgets('report from the menu, delete my own', (tester) async {
    final db = await pumpQa(tester);
    await scrollTo(tester, find.text('Will lunch be provided?'));
    await tester.tap(inCard('Will lunch be provided?', find.byTooltip('More')));
    await settle(tester);
    expect(find.text('Delete'), findsNothing);
    await tester.tap(find.text('Report'));
    await settle(tester);
    expect(find.text('Report question'), findsOneWidget);
    await tester.tap(find.text('Spam'));
    await flush(tester);
    expect(find.textContaining('Thanks for reporting'), findsOneWidget);
    final d = (await tester.runAsync(
      () => docData(db, FirestorePaths.question('ai', 'b')),
    ))!;
    expect(d['reportCount'], 1);
    expect(d['reportReasons'], {'spam': 1});
    await settle(tester, 30);

    await scrollTo(tester, find.text('Is parking available?'));
    await tester.tap(inCard('Is parking available?', find.byTooltip('More')));
    await settle(tester);
    expect(find.text('Report'), findsNothing);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.text('Delete question?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await flush(tester);
    expect(find.text('Is parking available?'), findsNothing);
    expect(find.text('Question deleted'), findsOneWidget);
    await settle(tester, 30);
  });

  testWidgets('tabs: Top by likes, Pinned only', (tester) async {
    await pumpQa(tester, size: const Size(390, 2000));
    await tester.tap(find.text('Top'));
    await flush(tester);
    final a = tester.getTopLeft(find.text('Is there a student discount?'));
    final b = tester.getTopLeft(find.text('Will lunch be provided?'));
    expect(a.dy < b.dy, isTrue);
    await tester.tap(find.text('Pinned'));
    await flush(tester);
    expect(find.text('Will the session recordings be shared?'), findsOneWidget);
    expect(find.text('Will lunch be provided?'), findsNothing);
    await settle(tester, 20);
  });

  testWidgets('no questions → empty state focuses the composer', (
    tester,
  ) async {
    await pumpQa(tester, questions: const {});
    expect(find.text('No questions yet'), findsOneWidget);
    await tester.tap(find.text('Ask a question'));
    await settle(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
    );
    await tester.tap(find.text('Pinned'));
    await flush(tester);
    expect(find.text('No pinned questions'), findsOneWidget);
    await settle(tester, 20);
  });

  testWidgets('organizer sees the moderation note, no composer', (
    tester,
  ) async {
    await pumpQa(tester, user: testUser('org', UserRole.organizer));
    expect(find.text(QaLogic.blockMessage(QaBlock.staff)), findsOneWidget);
    expect(find.byType(QaComposer), findsNothing);
    await settle(tester, 20);
  });

  testWidgets('small phone + keyboard, long text counter: no overflow', (
    tester,
  ) async {
    await pumpQa(tester, size: small);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.enterText(find.byType(TextField), 'x' * 260);
    await settle(tester);
    expect(find.text('260/300'), findsOneWidget);
    await scrollTo(tester, find.text('Is parking available?'));
    expect(tester.takeException(), isNull);
    await settle(tester, 20);
  });

  testWidgets('web: 2 columns, guidelines, Ctrl+Enter sends', (tester) async {
    final db = await pumpQa(tester, size: web);
    expect(find.text('Ask the organizer'), findsOneWidget);
    expect(find.text('Q&A guidelines'), findsOneWidget);
    expect(find.byType(QaEventCard), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Is there a dress code?');
    await settle(tester, 3);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await flush(tester);
    await flush(tester);
    final qs = (await tester.runAsync(
      () => db
          .collection('events/ai/questions')
          .where('text', isEqualTo: 'Is there a dress code?')
          .get(),
    ))!;
    expect(qs.docs, hasLength(1));
    expect(find.text('NEW'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settle(tester, 30);
  });

  testWidgets('View details opens the event', (tester) async {
    await pumpQa(tester);
    await tester.tap(find.text('View details'));
    await settle(tester);
    expect(find.text('Event page'), findsOneWidget);
  });
}
