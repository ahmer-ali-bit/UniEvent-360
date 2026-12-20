import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/features/qa/logic/qa_logic.dart';
import 'package:unievent_360/features/qa/logic/qa_moderation_logic.dart';

import '../../helpers/qa_fakes.dart';
import '../../helpers/user_admin_fakes.dart';

void main() {
  final at = DateTime(2026, 10, 25, 10);
  QuestionModel q({
    bool hidden = false,
    int replies = 0,
    int reports = 0,
    Map<String, dynamic> reasons = const {},
  }) => QuestionModel.fromMap({
    ...questionDoc(
      at: at,
      hidden: hidden,
      replyCount: replies,
      reports: reports,
    ),
    'reportReasons': reasons,
  }, 'q1');
  ReplyModel r(String id, String uid) => ReplyModel(
    id: id,
    uid: uid,
    name: 'N',
    role: UserRole.organizer,
    text: 't',
    createdAt: at,
  );

  test('clean + replyError', () {
    expect(QaModerationLogic.clean('  a\n\n\n\nb  '), 'a\n\nb');
    expect(QaModerationLogic.replyError('  '), 'Write a reply first');
    expect(QaModerationLogic.replyError('a' * 2000), isNull);
    expect(QaModerationLogic.replyError('a' * 2001), contains('2000'));
  });

  test('canModerate: owner organizer + active admins only', () {
    final e = qaEvent();
    expect(QaModerationLogic.canModerate(qaOrganizer(), e), isTrue);
    expect(QaModerationLogic.canModerate(qaAdmin(), e), isTrue);
    expect(
      QaModerationLogic.canModerate(testUser('x', UserRole.superAdmin), e),
      isTrue,
    );
    expect(
      QaModerationLogic.canModerate(testUser('o2', UserRole.organizer), e),
      isFalse,
    );
    expect(
      QaModerationLogic.canModerate(
        testUser('adm', UserRole.admin, active: false),
        e,
      ),
      isFalse,
    );
    expect(
      QaModerationLogic.canModerate(testUser('s', UserRole.student), e),
      isFalse,
    );
    expect(QaModerationLogic.canModerate(null, e), isFalse);
  });

  test('edit = author only; delete = author or admin', () {
    final mine = r('r1', 'org');
    expect(QaModerationLogic.canEditReply(mine, 'org'), isTrue);
    expect(QaModerationLogic.canEditReply(mine, 'adm'), isFalse);
    expect(QaModerationLogic.canDeleteReply(mine, qaOrganizer()), isTrue);
    expect(QaModerationLogic.canDeleteReply(mine, qaAdmin()), isTrue);
    expect(
      QaModerationLogic.canDeleteReply(r('r2', 'adm'), qaOrganizer()),
      isFalse,
    );
  });

  test('pinBlock + nextPins', () {
    expect(QaModerationLogic.pinBlock(q(), 2), isNull);
    expect(QaModerationLogic.pinBlock(q(), 3), contains('up to 3'));
    expect(QaModerationLogic.pinBlock(q(hidden: true), 0), contains('Unhide'));
    expect(QaModerationLogic.nextPins(['a', 'b'], 'c', true), ['a', 'b', 'c']);
    expect(QaModerationLogic.nextPins(['a', 'c'], 'c', true), ['a', 'c']);
    expect(QaModerationLogic.nextPins(['a', 'c'], 'c', false), ['a']);
  });

  test('lastAfterDelete', () {
    final list = [r('r2', 'org'), r('r1', 'org')];
    expect(QaModerationLogic.lastAfterDelete(list, 'r2')?.id, 'r1');
    expect(QaModerationLogic.lastAfterDelete(list, 'r9')?.id, 'r2');
    expect(QaModerationLogic.lastAfterDelete([r('r1', 'o')], 'r1'), isNull);
  });

  test('filterCount, labels', () {
    const c = QaModCounts(
      total: 24,
      answered: 18,
      pinned: 2,
      hidden: 1,
      unanswered: 6,
      reported: 3,
    );
    expect(QaModerationLogic.filterCount(QaFilter.all, c), isNull);
    expect(QaModerationLogic.filterCount(QaFilter.unanswered, c), 6);
    expect(QaModerationLogic.filterCount(QaFilter.reported, c), 3);
    expect(QaModerationLogic.filterCount(QaFilter.pinned, null), isNull);
    expect(
      QaModerationLogic.postLabel(UserRole.organizer),
      'Post Reply as Organizer',
    );
    expect(
      QaModerationLogic.postLabel(UserRole.superAdmin),
      'Post Reply as Super Admin',
    );
  });

  test('reasons sorted by count, reportNote, needsReply', () {
    final x = q(reports: 3, reasons: {'spam': 1, 'offensive': 2});
    expect(QaModerationLogic.reasons(x), [
      (ReportReason.offensive, 2),
      (ReportReason.spam, 1),
    ]);
    expect(QaModerationLogic.reportNote(x), contains('2 more hide it'));
    expect(
      QaModerationLogic.reportNote(q(reports: 4)),
      contains('1 more hides it'),
    );
    expect(
      QaModerationLogic.reportNote(q(hidden: true)),
      'Hidden from students.',
    );
    expect(QaModerationLogic.needsReply(q()), isTrue);
    expect(QaModerationLogic.needsReply(q(replies: 1)), isFalse);
    expect(QaModerationLogic.needsReply(q(hidden: true)), isFalse);
  });
}
