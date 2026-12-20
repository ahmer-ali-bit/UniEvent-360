import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/features/qa/logic/qa_moderation_logic.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';
import 'package:unievent_360/providers/qa_moderation_provider.dart';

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

  Future<QaModerationProvider> make(
    FakeFirebaseFirestore db, {
    UserModel? user,
    ConnectivityProvider? conn,
  }) async {
    final p = QaModerationProvider(
      auth: FakeAuth()..signIn(user ?? qaOrganizer()),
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
      likes: 12,
      replyCount: 1,
      lastReply: replyDoc(text: 'Yes', at: ago(200), id: 'r0'),
    ),
    'a': questionDoc(at: ago(120), likes: 8, text: 'Networking session?'),
    'b': questionDoc(at: ago(60), likes: 3, text: 'Refund possible?'),
    'hid': questionDoc(at: ago(30), hidden: true, reports: 5),
  };

  Future<FakeFirebaseFirestore> seeded() => seedQa(
    questions: base(),
    replies: {
      'pin': [replyDoc(text: 'Yes', at: ago(200))],
    },
  );

  test('owner: pinned on top, All = everything else, counts', () async {
    final p = await make(await seeded());
    expect(p.allowed, isTrue);
    expect(p.ready, isTrue);
    expect(p.pinned.map((q) => q.id), ['pin']);
    expect(p.questions.map((q) => q.id), ['hid', 'b', 'a']);
    await p.refreshCounts();
    expect(p.counts?.total, 4);
    expect(p.counts?.answered, 1);
    expect(p.counts?.unanswered, 2);
    expect(p.counts?.hidden, 1);
    expect(p.counts?.reported, 1);
  });

  test("another organizer isn't allowed (no listeners)", () async {
    final p = await make(
      await seeded(),
      user: testUser('o2', UserRole.organizer),
    );
    expect(p.loading, isFalse);
    expect(p.allowed, isFalse);
    expect(p.ready, isFalse);
    expect(p.counts, isNull);
  });

  test('admin is allowed; filters + order', () async {
    final p = await make(await seeded(), user: qaAdmin());
    p.setFilter(QaFilter.unanswered);
    expect(p.ready, isFalse);
    await flush();
    expect(p.pinned, isEmpty);
    expect(p.questions.map((q) => q.id), ['b', 'a']);
    p.setOrder(QaOrder.liked);
    await flush();
    expect(p.questions.map((q) => q.id), ['a', 'b']);
    p.setFilter(QaFilter.hidden);
    await flush();
    expect(p.questions.map((q) => q.id), ['hid']);
    p.setFilter(QaFilter.reported);
    await flush();
    expect(p.questions.map((q) => q.id), ['hid']);
  });

  test('reply: composer closes, card updates live', () async {
    final db = await seeded();
    final p = await make(db);
    final b = p.questions.firstWhere((q) => q.id == 'b');
    p.startReply(b);
    expect(p.target?.id, 'b');
    expect(await p.submit('Yes, before the event.'), isTrue);
    await flush();
    expect(p.target, isNull);
    expect(p.posting, isFalse);
    final live = p.find('b');
    expect(live?.replyCount, 1);
    expect(live?.lastReply?.text, 'Yes, before the event.');
  });

  test('edit my reply refreshes the open list; delete removes it', () async {
    final p = await make(await seeded());
    final pin = p.pinned.single;
    await p.toggleReplies(pin);
    expect(p.isExpanded('pin'), isTrue);
    final r = p.replies('pin').single;
    expect(p.canEdit(r), isTrue);
    p.startEdit(pin, r);
    expect(p.editing?.id, 'r0');
    expect(await p.submit('Yes — within 48 hours'), isTrue);
    expect(p.replies('pin').single.text, 'Yes — within 48 hours');
    expect(p.replies('pin').single.updatedAt, isNotNull);
    await p.deleteReply(pin, p.replies('pin').single);
    await flush();
    expect(p.replies('pin'), isEmpty);
    expect(p.find('pin')?.replyCount, 0);
    expect(p.find('pin')?.lastReply, isNull);
  });

  test('pin / unpin, 3-pin limit, hide unpins, clear reports', () async {
    final db = await seeded();
    final p = await make(db);
    final a = p.questions.firstWhere((q) => q.id == 'a');
    expect(p.pinBlock(a), isNull);
    await p.togglePin(a);
    await flush();
    expect(p.pinned.map((q) => q.id), containsAll(['pin', 'a']));
    final b = p.find('b')!;
    await p.togglePin(b);
    await flush();
    expect(p.pinned, hasLength(3));
    final hid = p.find('hid')!;
    expect(p.pinBlock(hid), contains('Unhide'));
    await p.toggleHidden(p.find('a')!);
    await flush();
    expect(p.find('a')?.isHidden, isTrue);
    expect(p.find('a')?.isPinned, isFalse);
    expect(p.pinned, hasLength(2));
    await p.clearReports(hid);
    await flush();
    expect(p.find('hid')?.reportCount, 0);
    expect(p.find('hid')?.isHidden, isTrue);
    expect(p.isBusy('hid'), isFalse);
  });

  test('offline: actions throw network', () async {
    final p = await make(await seeded(), conn: _Offline());
    final b = p.questions.firstWhere((q) => q.id == 'b');
    p.startReply(b);
    await expectLater(
      p.submit('Hello there'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'network')),
    );
    await expectLater(p.togglePin(b), throwsA(isA<AppException>()));
  });

  test('load more raises the limit', () async {
    final db = await seedQa(
      questions: {
        for (var i = 0; i < 25; i++) 'q$i': questionDoc(at: ago(i + 1)),
      },
    );
    final p = await make(db);
    expect(p.questions, hasLength(QaModerationLogic.pageSize));
    expect(p.hasMore, isTrue);
    p.loadMore();
    await flush();
    expect(p.questions, hasLength(25));
    expect(p.hasMore, isFalse);
  });
}
