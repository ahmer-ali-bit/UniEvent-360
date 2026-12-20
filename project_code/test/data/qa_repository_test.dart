import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/features/qa/logic/qa_logic.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/feedback_fakes.dart';
import '../helpers/qa_fakes.dart';
import '../helpers/user_admin_fakes.dart';

Matcher _validation(String part) => isA<AppException>()
    .having((e) => e.code, 'code', 'validation')
    .having((e) => e.message, 'message', contains(part));

void main() {
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
  final counterPath = FirestorePaths.qaUser('ai', 'stu');

  group('ask', () {
    test('question + counter + notification in one go', () async {
      final db = await seedQa();
      final q = await qaRepo(db).ask(
        user: student(),
        event: qaEvent(),
        text: '  Will lunch be provided?  ',
      );
      expect(q.text, 'Will lunch be provided?');
      final doc = await docData(db, FirestorePaths.question('ai', q.id));
      expect(doc['uid'], 'stu');
      expect(doc['name'], 'Ahmer Ali');
      expect(doc['likes'], 0);
      expect(doc['isHidden'], isFalse);
      expect(doc['lastReply'], isNull);
      final c = await docData(db, counterPath);
      expect(c['count'], 1);
      expect(c['lastQuestionId'], q.id);
      final notes = await db
          .collection(FirestorePaths.notifications)
          .where('userId', isEqualTo: 'org')
          .get();
      expect(notes.docs, hasLength(1));
      final n = notes.docs.single.data();
      expect(n['type'], 'newQuestion');
      expect(n['route'], '/o/event/ai/qa');
      expect(n['data'], {'eventId': 'ai', 'questionId': q.id});
      expect(n['createdBy'], 'stu');
    });

    test('2nd in the window: +1, same start', () async {
      final db = await seedQa();
      final start = Timestamp.fromDate(ago(20));
      await db.doc(counterPath).set({
        'count': 2,
        'windowStart': start,
        'lastAskedAt': start,
        'lastQuestionId': 'x',
      });
      await qaRepo(
        db,
      ).ask(user: student(), event: qaEvent(), text: 'Any parking nearby?');
      final c = await docData(db, counterPath);
      expect(c['count'], 3);
      expect(c['windowStart'], start);
    });

    test('limit reached → wait message; expired window → reset', () async {
      final db = await seedQa();
      await db.doc(counterPath).set({
        'count': 5,
        'windowStart': Timestamp.fromDate(ago(50)),
        'lastQuestionId': 'x',
      });
      await expectLater(
        qaRepo(
          db,
        ).ask(user: student(), event: qaEvent(), text: 'Any parking nearby?'),
        throwsA(_validation('Try again in')),
      );
      await db.doc(counterPath).update({
        'windowStart': Timestamp.fromDate(ago(61)),
      });
      await qaRepo(
        db,
      ).ask(user: student(), event: qaEvent(), text: 'Any parking nearby?');
      expect((await docData(db, counterPath))['count'], 1);
    });

    test('staff, closed events and bad text are refused', () async {
      final db = await seedQa();
      final repo = qaRepo(db);
      await expectLater(
        repo.ask(
          user: testUser('o', UserRole.organizer),
          event: qaEvent(),
          text: 'Hello there',
        ),
        throwsA(_validation('Q&A Moderation')),
      );
      await expectLater(
        repo.ask(
          user: student(),
          event: qaEvent(status: EventStatus.cancelled),
          text: 'Hello there',
        ),
        throwsA(_validation('closed')),
      );
      await expectLater(
        repo.ask(user: student(), event: qaEvent(), text: 'Hey'),
        throwsA(_validation('at least 5')),
      );
      expect((await db.collection('events/ai/questions').get()).docs, isEmpty);
    });

    test('no notification when the event has no organizer', () async {
      final e = qaEvent().copyWith(organizerId: '');
      final db = await seedQa(event: e);
      await qaRepo(db).ask(user: student(), event: e, text: 'Hello there');
      expect(
        (await db.collection(FirestorePaths.notifications).get()).docs,
        isEmpty,
      );
    });
  });

  test('lists: latest / top hide hidden ones, pinned only pinned', () async {
    final db = await seedQa(
      questions: {
        'old': questionDoc(at: ago(90), likes: 9, text: 'Old but popular?'),
        'new': questionDoc(at: ago(5), likes: 1, text: 'Brand new question'),
        'hid': questionDoc(at: ago(1), hidden: true, reports: 5),
        'pin': questionDoc(at: ago(30), pinned: true, likes: 4),
      },
    );
    final repo = qaRepo(db);
    final latest = await repo
        .watchQuestions('ai', sort: QaSort.latest, limit: 30)
        .first;
    expect(latest.map((q) => q.id), ['new', 'pin', 'old']);
    final top = await repo
        .watchQuestions('ai', sort: QaSort.top, limit: 30)
        .first;
    expect(top.map((q) => q.id), ['old', 'pin', 'new']);
    final pinned = await repo
        .watchQuestions('ai', sort: QaSort.pinned, limit: 3)
        .first;
    expect(pinned.map((q) => q.id), ['pin']);
    final two = await repo
        .watchQuestions('ai', sort: QaSort.latest, limit: 2)
        .first;
    expect(two, hasLength(2));
  });

  test('replies: oldest first, pages of 10', () async {
    final db = await seedQa(
      questions: {'q': questionDoc(at: ago(100), replyCount: 12)},
      replies: {
        'q': [
          for (var i = 0; i < 12; i++)
            replyDoc(text: 'Reply $i', at: ago(90 - i)),
        ],
      },
    );
    final repo = qaRepo(db);
    final first = await repo.replies('ai', 'q');
    expect(first, hasLength(10));
    expect(first.first.text, 'Reply 0');
    final next = await repo.replies('ai', 'q', after: first.last.createdAt);
    expect(next.map((r) => r.text), ['Reply 10', 'Reply 11']);
  });

  test('like then unlike', () async {
    final db = await seedQa(
      questions: {
        'q': questionDoc(at: ago(9), likes: 1, likedBy: ['x']),
      },
    );
    final repo = qaRepo(db);
    final path = FirestorePaths.question('ai', 'q');
    expect(await repo.toggleLike(eventId: 'ai', qid: 'q', uid: 'stu'), isTrue);
    var d = await docData(db, path);
    expect(d['likes'], 2);
    expect(d['likedBy'], ['x', 'stu']);
    expect(await repo.toggleLike(eventId: 'ai', qid: 'q', uid: 'stu'), isFalse);
    d = await docData(db, path);
    expect(d['likes'], 1);
    expect(d['likedBy'], ['x']);
    await expectLater(
      repo.toggleLike(eventId: 'ai', qid: 'nope', uid: 'stu'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'not-found')),
    );
  });

  test('report: reason counted, once, the 5th hides', () async {
    final db = await seedQa(
      questions: {
        'q': questionDoc(at: ago(9), reports: 3, reportedBy: ['a', 'b', 'c']),
      },
    );
    final repo = qaRepo(db);
    final path = FirestorePaths.question('ai', 'q');
    expect(
      await repo.report(
        eventId: 'ai',
        qid: 'q',
        uid: 'stu',
        reason: ReportReason.spam,
      ),
      isFalse,
    );
    var d = await docData(db, path);
    expect(d['reportCount'], 4);
    expect(d['reportReasons'], {'spam': 1});
    expect(d['isHidden'], isFalse);
    await expectLater(
      repo.report(
        eventId: 'ai',
        qid: 'q',
        uid: 'stu',
        reason: ReportReason.spam,
      ),
      throwsA(_validation('already reported')),
    );
    await expectLater(
      repo.report(
        eventId: 'ai',
        qid: 'q',
        uid: 'u1',
        reason: ReportReason.spam,
      ),
      throwsA(_validation('own question')),
    );
    expect(
      await repo.report(
        eventId: 'ai',
        qid: 'q',
        uid: 'stu2',
        reason: ReportReason.offensive,
      ),
      isTrue,
    );
    d = await docData(db, path);
    expect(d['reportCount'], 5);
    expect(d['isHidden'], isTrue);
    expect(d['reportReasons'], {'spam': 1, 'offensive': 1});
  });

  test('delete: own without replies only', () async {
    final db = await seedQa(
      questions: {
        'mine': questionDoc(uid: 'stu', at: ago(9)),
        'answered': questionDoc(uid: 'stu', at: ago(9), replyCount: 1),
        'other': questionDoc(at: ago(9)),
      },
    );
    final repo = qaRepo(db);
    await repo.delete(eventId: 'ai', qid: 'mine', uid: 'stu');
    expect(
      (await db.doc(FirestorePaths.question('ai', 'mine')).get()).exists,
      isFalse,
    );
    for (final id in ['answered', 'other']) {
      await expectLater(
        repo.delete(eventId: 'ai', qid: id, uid: 'stu'),
        throwsA(_validation('without replies')),
      );
    }
  });

  test('event: loads, or not found', () async {
    final db = await seedQa();
    expect((await qaRepo(db).event('ai')).title, 'AI for Tomorrow');
    await expectLater(
      qaRepo(db).event('nope'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'not-found')),
    );
  });
}
