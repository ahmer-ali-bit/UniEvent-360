import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/qa/logic/qa_logic.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';
import 'package:unievent_360/providers/qa_provider.dart';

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

class _Offline extends ConnectivityProvider {
  _Offline() : super(_Online());

  @override
  bool get isOnline => false;
}

void main() {
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

  Future<void> flush() async {
    for (var i = 0; i < 4; i++) {
      await pumpEventQueue();
    }
  }

  Future<QaProvider> make(
    FakeFirebaseFirestore db, {
    ConnectivityProvider? conn,
    bool staff = false,
  }) async {
    final p = QaProvider(
      auth: FakeAuth()
        ..signIn(staff ? testUser('org', UserRole.organizer) : student()),
      connectivity: conn ?? ConnectivityProvider(_Online()),
      repository: qaRepo(db),
      eventId: 'ai',
    );
    addTearDown(p.dispose);
    await p.start();
    await flush();
    return p;
  }

  Map<String, Map<String, dynamic>> base() => {
    'pin': questionDoc(
      at: ago(300),
      pinned: true,
      likes: 56,
      replyCount: 1,
      text: 'Will recordings be shared?',
      lastReply: replyDoc(text: 'Yes, within 48 hours', at: ago(200), id: 'r'),
    ),
    'a': questionDoc(at: ago(120), likes: 12, text: 'Student discount?'),
    'b': questionDoc(at: ago(60), likes: 8, text: 'Lunch provided?'),
    'hid': questionDoc(at: ago(1), hidden: true, reports: 5),
  };

  test('start: event, pinned on top, list without pinned / hidden', () async {
    final p = await make(await seedQa(questions: base()));
    expect(p.event?.title, 'AI for Tomorrow');
    expect(p.ready, isTrue);
    expect(p.pinned.map((q) => q.id), ['pin']);
    expect(p.pinned.single.lastReply?.text, 'Yes, within 48 hours');
    expect(p.questions.map((q) => q.id), ['b', 'a']);
    expect(p.block, isNull);
    expect(p.hasMore, isFalse);
  });

  test('tabs: Top by likes, Pinned shows only pinned', () async {
    final p = await make(await seedQa(questions: base()));
    p.setSort(QaSort.top);
    expect(p.ready, isFalse);
    await flush();
    expect(p.questions.map((q) => q.id), ['a', 'b']);
    p.setSort(QaSort.pinned);
    expect(p.ready, isTrue);
    expect(p.questions, isEmpty);
    expect(p.pinned, hasLength(1));
  });

  test('missing event → not-found error', () async {
    final p = QaProvider(
      auth: FakeAuth()..signIn(student()),
      connectivity: ConnectivityProvider(_Online()),
      repository: qaRepo(await seedQa()),
      eventId: 'nope',
    );
    addTearDown(p.dispose);
    await p.start();
    expect(p.error?.code, 'not-found');
    expect(p.loading, isFalse);
  });

  test('ask: NEW mark, back to Latest, empty → filled', () async {
    final db = await seedQa();
    final p = await make(db);
    expect(p.isEmpty, isTrue);
    p.setSort(QaSort.top);
    await flush();
    final q = await p.ask('Can we meet the speakers?');
    await flush();
    expect(q, isNotNull);
    expect(p.sort, QaSort.latest);
    expect(p.questions.map((e) => e.id), [q!.id]);
    expect(p.isMine(p.questions.single), isTrue);
    expect(p.posting, isFalse);
    expect(p.isEmpty, isFalse);
  });

  test('offline → network error, nothing written', () async {
    final db = await seedQa();
    final p = await make(db, conn: _Offline());
    await expectLater(
      p.ask('Can we meet the speakers?'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'network')),
    );
    expect((await db.collection('events/ai/questions').get()).docs, isEmpty);
  });

  test('staff see the block instead of the composer', () async {
    final p = await make(await seedQa(), staff: true);
    expect(p.block, QaBlock.staff);
  });

  test('like is instant, and reverted when the write fails', () async {
    final db = await seedQa(questions: base());
    final p = await make(db);
    final a = p.questions.last;
    final pending = p.toggleLike(a);
    expect(p.questions.last.likes, 13);
    expect(p.questions.last.isLikedBy('stu'), isTrue);
    await pending;
    await flush();
    expect(p.questions.last.likes, 13);
    expect(
      (await docData(db, FirestorePaths.question('ai', 'a')))['likes'],
      13,
    );

    // Gone on the server → the like is undone and the error shown.
    final b = p.questions.first;
    await db.doc(FirestorePaths.question('ai', 'b')).delete();
    await expectLater(p.toggleLike(b), throwsA(isA<AppException>()));
    expect(p.isLiking('b'), isFalse);
    expect(p.questions.where((q) => q.isLikedBy('stu')).map((q) => q.id), [
      'a',
    ]);
  });

  test('Load more raises the live limit', () async {
    final db = await seedQa(
      questions: {
        for (var i = 0; i < QaLogic.liveLimit + 1; i++)
          'q$i': questionDoc(at: ago(i + 1), text: 'Question number $i'),
      },
    );
    final p = await make(db);
    expect(p.questions, hasLength(QaLogic.liveLimit));
    expect(p.hasMore, isTrue);
    p.loadMore();
    expect(p.loadingMore, isTrue);
    await flush();
    expect(p.questions, hasLength(QaLogic.liveLimit + 1));
    expect(p.hasMore, isFalse);
    expect(p.loadingMore, isFalse);
  });

  test('replies: open loads 10, more loads the rest, close', () async {
    final db = await seedQa(
      questions: {'q': questionDoc(at: ago(100), replyCount: 12)},
      replies: {
        'q': [
          for (var i = 0; i < 12; i++)
            replyDoc(text: 'Reply $i', at: ago(90 - i)),
        ],
      },
    );
    final p = await make(db);
    final q = p.questions.single;
    await p.toggleReplies(q);
    expect(p.isExpanded('q'), isTrue);
    expect(p.replies('q'), hasLength(10));
    expect(p.moreReplies(q), isTrue);
    await p.loadMoreReplies(q);
    expect(p.replies('q'), hasLength(12));
    expect(p.moreReplies(q), isFalse);
    await p.toggleReplies(q);
    expect(p.isExpanded('q'), isFalse);
    await p.toggleReplies(q);
    expect(p.replies('q'), hasLength(12));
  });

  test('report hides at 5; delete removes my question', () async {
    final db = await seedQa(
      questions: {
        'bad': questionDoc(
          at: ago(30),
          reports: 4,
          reportedBy: ['1', '2', '3', '4'],
        ),
        'mine': questionDoc(uid: 'stu', at: ago(10), text: 'My own question'),
      },
    );
    final p = await make(db);
    final bad = p.questions.firstWhere((q) => q.id == 'bad');
    expect(await p.report(bad, ReportReason.offTopic), isTrue);
    await flush();
    expect(p.questions.map((q) => q.id), ['mine']);
    await p.delete(p.questions.single);
    await flush();
    expect(p.questions, isEmpty);
  });
}
