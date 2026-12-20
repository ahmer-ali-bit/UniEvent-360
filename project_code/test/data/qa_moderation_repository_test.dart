import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/features/qa/logic/qa_moderation_logic.dart';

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
  final qPath = FirestorePaths.question('ai', 'q1');
  final pinsPath = FirestorePaths.qaPins('ai');

  ReplyModel reply(String id, String uid, String text, int minutesAgo) =>
      ReplyModel(
        id: id,
        uid: uid,
        name: uid == 'org' ? 'Neha Iyer' : 'Admin A',
        role: uid == 'org' ? UserRole.organizer : UserRole.admin,
        text: text,
        createdAt: ago(minutesAgo),
      );

  group('reply', () {
    test('reply + counter + lastReply + asker notified', () async {
      final db = await seedQa(questions: {'q1': questionDoc(at: ago(30))});
      final r = await qaRepo(db).reply(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        text: '  Yes, within 48 hours.\n\n\n\nThanks!  ',
      );
      expect(r.text, 'Yes, within 48 hours.\n\nThanks!');
      final saved = await docData(db, FirestorePaths.reply('ai', 'q1', r.id));
      expect(saved['uid'], 'org');
      expect(saved['role'], 'organizer');
      expect(saved['updatedAt'], isNull);
      expect(saved['createdAt'], isA<Timestamp>());
      final q = await docData(db, qPath);
      expect(q['replyCount'], 1);
      final last = q['lastReply'] as Map<String, dynamic>;
      expect(last['id'], r.id);
      expect(last['text'], 'Yes, within 48 hours.\n\nThanks!');
      expect(last['createdAt'], isA<Timestamp>());
      final notes = await db
          .collection(FirestorePaths.notifications)
          .where('userId', isEqualTo: 'u1')
          .get();
      final n = notes.docs.single.data();
      expect(n['type'], 'questionAnswered');
      expect(n['route'], '/event/ai/qa');
      expect(n['data'], {'eventId': 'ai', 'questionId': 'q1'});
      expect(n['createdBy'], 'org');
    });

    test('admin can reply; own question → no notification', () async {
      final db = await seedQa(
        questions: {'q1': questionDoc(uid: 'adm', at: ago(30))},
      );
      await qaRepo(
        db,
      ).reply(staff: qaAdmin(), event: qaEvent(), qid: 'q1', text: 'Noted');
      expect((await docData(db, qPath))['replyCount'], 1);
      final notes = await db.collection(FirestorePaths.notifications).get();
      expect(notes.docs, isEmpty);
    });

    test('other organizer / student / blank text are refused', () async {
      final db = await seedQa(questions: {'q1': questionDoc(at: ago(30))});
      final repo = qaRepo(db);
      await expectLater(
        repo.reply(
          staff: testUser('org2', UserRole.organizer),
          event: qaEvent(),
          qid: 'q1',
          text: 'Hi',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await expectLater(
        repo.reply(staff: student(), event: qaEvent(), qid: 'q1', text: 'Hi'),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        repo.reply(
          staff: qaOrganizer(),
          event: qaEvent(),
          qid: 'q1',
          text: '   ',
        ),
        throwsA(_validation('Write a reply')),
      );
      expect((await docData(db, qPath))['replyCount'], 0);
    });
  });

  group('edit / delete reply', () {
    Future<FakeFirebaseFirestore> seeded() => seedQa(
      questions: {
        'q1': questionDoc(
          at: ago(60),
          replyCount: 2,
          lastReply: replyDoc(text: 'Second', at: ago(10), id: 'r1'),
        ),
      },
      replies: {
        'q1': [
          {
            ...replyDoc(text: 'First', at: ago(20), name: 'Admin A'),
            'uid': 'adm',
            'role': 'admin',
          },
          replyDoc(text: 'Second', at: ago(10)),
        ],
      },
    );

    test('edit my newest reply updates the card copy too', () async {
      final db = await seeded();
      final r = await qaRepo(db).editReply(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        reply: reply('r1', 'org', 'Second', 10),
        text: 'Second (fixed)',
      );
      expect(r.updatedAt, isNotNull);
      final saved = await docData(db, FirestorePaths.reply('ai', 'q1', 'r1'));
      expect(saved['text'], 'Second (fixed)');
      expect(saved['updatedAt'], isA<Timestamp>());
      final last = (await docData(db, qPath))['lastReply'] as Map;
      expect(last['text'], 'Second (fixed)');
      expect(last['id'], 'r1');
      expect(last['updatedAt'], isA<Timestamp>());
    });

    test("edit someone else's reply is refused", () async {
      final db = await seeded();
      await expectLater(
        qaRepo(db).editReply(
          staff: qaOrganizer(),
          event: qaEvent(),
          qid: 'q1',
          reply: reply('r0', 'adm', 'First', 20),
          text: 'Hacked',
        ),
        throwsA(_validation('your own')),
      );
    });

    test('delete newest → lastReply moves to the previous one', () async {
      final db = await seeded();
      await qaRepo(db).deleteReply(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        reply: reply('r1', 'org', 'Second', 10),
      );
      final q = await docData(db, qPath);
      expect(q['replyCount'], 1);
      final last = q['lastReply'] as Map;
      expect(last['id'], 'r0');
      expect(last['text'], 'First');
      expect(
        (await db.doc(FirestorePaths.reply('ai', 'q1', 'r1')).get()).exists,
        isFalse,
      );
    });

    test('admin deletes any reply; the last one → lastReply null', () async {
      final db = await seedQa(
        questions: {
          'q1': questionDoc(
            at: ago(60),
            replyCount: 1,
            lastReply: replyDoc(text: 'Only', at: ago(10), id: 'r0'),
          ),
        },
        replies: {
          'q1': [replyDoc(text: 'Only', at: ago(10))],
        },
      );
      await qaRepo(db).deleteReply(
        staff: qaAdmin(),
        event: qaEvent(),
        qid: 'q1',
        reply: reply('r0', 'org', 'Only', 10),
      );
      final q = await docData(db, qPath);
      expect(q['replyCount'], 0);
      expect(q['lastReply'], isNull);
    });

    test("organizer can't delete an admin's reply", () async {
      final db = await seeded();
      await expectLater(
        qaRepo(db).deleteReply(
          staff: qaOrganizer(),
          event: qaEvent(),
          qid: 'q1',
          reply: reply('r0', 'adm', 'First', 20),
        ),
        throwsA(_validation('your own')),
      );
    });
  });

  group('pin / hide / reports', () {
    test('pin keeps ids in qaMeta/pins; unpin removes it', () async {
      final db = await seedQa(questions: {'q1': questionDoc(at: ago(5))});
      final repo = qaRepo(db);
      await repo.setPinned(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        pinned: true,
      );
      expect((await docData(db, qPath))['isPinned'], isTrue);
      final pins = await docData(db, pinsPath);
      expect(pins['ids'], ['q1']);
      expect(pins['updatedBy'], 'org');
      await repo.setPinned(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        pinned: false,
      );
      expect((await docData(db, qPath))['isPinned'], isFalse);
      expect((await docData(db, pinsPath))['ids'], isEmpty);
    });

    test('4th pin refused; stale ids are dropped', () async {
      final db = await seedQa(
        questions: {
          for (final id in ['a', 'b', 'c'])
            id: questionDoc(at: ago(9), pinned: true),
          'q1': questionDoc(at: ago(5)),
        },
      );
      await db.doc(pinsPath).set({
        'ids': ['a', 'b', 'c'],
      });
      final repo = qaRepo(db);
      await expectLater(
        repo.setPinned(
          staff: qaOrganizer(),
          event: qaEvent(),
          qid: 'q1',
          pinned: true,
        ),
        throwsA(_validation('up to 3')),
      );
      await db.doc(FirestorePaths.question('ai', 'c')).delete();
      await repo.setPinned(
        staff: qaAdmin(),
        event: qaEvent(),
        qid: 'q1',
        pinned: true,
      );
      expect((await docData(db, pinsPath))['ids'], ['a', 'b', 'q1']);
    });

    test('hidden question cannot be pinned', () async {
      final db = await seedQa(
        questions: {'q1': questionDoc(at: ago(5), hidden: true)},
      );
      await expectLater(
        qaRepo(db).setPinned(
          staff: qaOrganizer(),
          event: qaEvent(),
          qid: 'q1',
          pinned: true,
        ),
        throwsA(_validation('Unhide')),
      );
    });

    test('hide unpins; unhide keeps the reports', () async {
      final db = await seedQa(
        questions: {'q1': questionDoc(at: ago(5), pinned: true, reports: 2)},
      );
      await db.doc(pinsPath).set({
        'ids': ['q1'],
      });
      final repo = qaRepo(db);
      await repo.setHidden(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        hidden: true,
      );
      var q = await docData(db, qPath);
      expect(q['isHidden'], isTrue);
      expect(q['isPinned'], isFalse);
      expect((await docData(db, pinsPath))['ids'], isEmpty);
      await repo.setHidden(
        staff: qaOrganizer(),
        event: qaEvent(),
        qid: 'q1',
        hidden: false,
      );
      q = await docData(db, qPath);
      expect(q['isHidden'], isFalse);
      expect(q['reportCount'], 2);
    });

    test('clear reports resets all three fields', () async {
      final db = await seedQa(
        questions: {
          'q1': {
            ...questionDoc(at: ago(5), reports: 2, reportedBy: ['a', 'b']),
            'reportReasons': {'spam': 2},
          },
        },
      );
      await qaRepo(
        db,
      ).clearReports(staff: qaOrganizer(), event: qaEvent(), qid: 'q1');
      final q = await docData(db, qPath);
      expect(q['reportCount'], 0);
      expect(q['reportedBy'], isEmpty);
      expect(q.containsKey('reportReasons'), isFalse);
    });

    test('non-moderator is refused', () async {
      final db = await seedQa(questions: {'q1': questionDoc(at: ago(5))});
      await expectLater(
        qaRepo(db).setHidden(
          staff: testUser('org2', UserRole.organizer),
          event: qaEvent(),
          qid: 'q1',
          hidden: true,
        ),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('lists + counts', () {
    Future<FakeFirebaseFirestore> many() => seedQa(
      questions: {
        'new': questionDoc(at: ago(1), likes: 1),
        'old': questionDoc(at: ago(50), likes: 9, replyCount: 1),
        'pin': questionDoc(at: ago(20), pinned: true, replyCount: 1),
        'hid': questionDoc(at: ago(10), hidden: true, reports: 5),
        'rep': questionDoc(at: ago(30), reports: 2),
      },
    );

    Future<List<String>> ids(
      FakeFirebaseFirestore db,
      QaFilter f,
      QaOrder o,
    ) async =>
        (await qaRepo(
              db,
            ).watchModeration('ai', filter: f, order: o, limit: 20).first)
            .map((q) => q.id)
            .toList();

    test('filters and orders', () async {
      final db = await many();
      expect(await ids(db, QaFilter.all, QaOrder.newest), [
        'new',
        'hid',
        'pin',
        'rep',
        'old',
      ]);
      expect((await ids(db, QaFilter.all, QaOrder.oldest)).first, 'old');
      expect((await ids(db, QaFilter.all, QaOrder.liked)).first, 'old');
      expect(await ids(db, QaFilter.unanswered, QaOrder.newest), [
        'new',
        'rep',
      ]);
      expect(await ids(db, QaFilter.pinned, QaOrder.newest), ['pin']);
      expect(await ids(db, QaFilter.hidden, QaOrder.newest), ['hid']);
      expect(await ids(db, QaFilter.reported, QaOrder.newest), ['hid', 'rep']);
    });

    test('moderationCounts', () async {
      final db = await many();
      final c = await qaRepo(db).moderationCounts('ai');
      expect(c.total, 5);
      expect(c.answered, 2);
      expect(c.pinned, 1);
      expect(c.hidden, 1);
      expect(c.unanswered, 2);
      expect(c.reported, 2);
    });
  });
}
