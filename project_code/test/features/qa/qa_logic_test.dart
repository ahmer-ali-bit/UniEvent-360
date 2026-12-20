import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/features/qa/logic/qa_logic.dart';

import '../../helpers/discovery_fakes.dart';
import '../../helpers/qa_fakes.dart';
import '../../helpers/user_admin_fakes.dart';

void main() {
  final at = DateTime.utc(2026, 11, 3, 5);
  QuestionModel q({
    String uid = 'u1',
    int likes = 0,
    List<String> likedBy = const [],
    int reports = 0,
    List<String> reportedBy = const [],
    int replies = 0,
    bool pinned = false,
  }) => QuestionModel(
    id: 'q',
    uid: uid,
    name: 'Sara',
    text: 'Will lunch be provided?',
    createdAt: at,
    likes: likes,
    likedBy: likedBy,
    reportCount: reports,
    reportedBy: reportedBy,
    replyCount: replies,
    isPinned: pinned,
  );

  test('clean trims and keeps max one empty line', () {
    expect(QaLogic.clean('  Hi there \n\n\n\nok  '), 'Hi there \n\nok');
  });

  test('text: 5 to 300 characters after trimming', () {
    expect(QaLogic.textError('abcd'), 'Write at least 5 characters');
    expect(QaLogic.textError('   ab   '), isNotNull);
    expect(QaLogic.textError('abcde'), isNull);
    expect(QaLogic.textError('x' * 300), isNull);
    expect(QaLogic.textError('x' * 301), 'Keep it under 300 characters');
  });

  test('students and volunteers ask on published events', () {
    final e = qaEvent();
    expect(QaLogic.askBlock(student(), e), isNull);
    expect(QaLogic.askBlock(testUser('v', UserRole.volunteer), e), isNull);
    expect(
      QaLogic.askBlock(student(), qaEvent(status: EventStatus.completed)),
      isNull,
    );
    expect(
      QaLogic.askBlock(student(), qaEvent(status: EventStatus.postponed)),
      isNull,
    );
    expect(QaLogic.askBlock(null, e), QaBlock.staff);
    expect(
      QaLogic.askBlock(testUser('o', UserRole.organizer), e),
      QaBlock.staff,
    );
    expect(QaLogic.askBlock(testUser('a', UserRole.admin), e), QaBlock.staff);
    expect(
      QaLogic.askBlock(student(), qaEvent(status: EventStatus.cancelled)),
      QaBlock.closed,
    );
    expect(
      QaLogic.askBlock(student(), qaEvent(status: EventStatus.pending)),
      QaBlock.closed,
    );
    expect(QaLogic.blockMessage(QaBlock.closed), contains('closed'));
  });

  test('hourly limit: new window, +1, full, expired', () {
    final now = at;
    expect(QaLogic.nextAsk(windowStart: null, count: 0, now: now), (
      reset: true,
      count: 1,
    ));
    final start = now.subtract(const Duration(minutes: 20));
    expect(QaLogic.nextAsk(windowStart: start, count: 2, now: now), (
      reset: false,
      count: 3,
    ));
    expect(QaLogic.nextAsk(windowStart: start, count: 5, now: now), isNull);
    expect(
      QaLogic.nextAsk(
        windowStart: now.subtract(const Duration(hours: 1)),
        count: 5,
        now: now,
      ),
      (reset: true, count: 1),
    );
    expect(
      QaLogic.limitMessage(now.subtract(const Duration(minutes: 50)), now),
      'You can ask 5 questions per hour. Try again in 10 min.',
    );
    expect(
      QaLogic.limitMessage(
        now.subtract(const Duration(minutes: 59, seconds: 50)),
        now,
      ),
      contains('Try again in 1 min.'),
    );
  });

  test('toggledLike adds / removes me and never goes below 0', () {
    final liked = QaLogic.toggledLike(q(likes: 2, likedBy: ['a']), 'me');
    expect(liked.likes, 3);
    expect(liked.isLikedBy('me'), isTrue);
    final back = QaLogic.toggledLike(liked, 'me');
    expect(back.likes, 2);
    expect(back.likedBy, ['a']);
    expect(QaLogic.toggledLike(q(likedBy: ['me']), 'me').likes, 0);
  });

  test('report: not own, once, the 5th hides', () {
    expect(QaLogic.canReport(q(), 'me'), isTrue);
    expect(QaLogic.canReport(q(uid: 'me'), 'me'), isFalse);
    expect(QaLogic.canReport(q(reportedBy: ['me']), 'me'), isFalse);
    expect(QaLogic.canReport(q(), null), isFalse);
    expect(QaLogic.hidesOnReport(q(reports: 3)), isFalse);
    expect(QaLogic.hidesOnReport(q(reports: 4)), isTrue);
  });

  test('delete: own question without replies', () {
    expect(QaLogic.canDelete(q(uid: 'me'), 'me'), isTrue);
    expect(QaLogic.canDelete(q(uid: 'me', replies: 1), 'me'), isFalse);
    expect(QaLogic.canDelete(q(), 'me'), isFalse);
    expect(QaLogic.canDelete(q(uid: 'me'), null), isFalse);
  });

  test('unpinned, labels and staff replies', () {
    final list = [q(pinned: true), q()];
    expect(QaLogic.unpinned(list), hasLength(1));
    expect(QaLogic.repliesLabel(1), '1 reply');
    expect(QaLogic.repliesLabel(3), '3 replies');
    ReplyModel r(UserRole role) => ReplyModel(
      id: 'r',
      uid: 'x',
      name: 'X',
      role: role,
      text: 'Yes',
      createdAt: at,
    );
    expect(QaLogic.isStaffReply(r(UserRole.organizer)), isTrue);
    expect(QaLogic.isStaffReply(r(UserRole.superAdmin)), isTrue);
    expect(QaLogic.isStaffReply(r(UserRole.student)), isFalse);
  });

  test('QuestionModel reads lastReply and reasons', () {
    final m = QuestionModel.fromMap({
      ...questionDoc(at: at, replyCount: 1),
      'reportReasons': {'spam': 2},
      'lastReply': replyDoc(text: 'Yes', at: at, id: 'r9'),
    }, 'q1');
    expect(m.lastReply?.id, 'r9');
    expect(m.lastReply?.role, UserRole.organizer);
    expect(m.reportReasons, {'spam': 2});
    expect(QuestionModel.fromMap(m.toMap(), 'q1'), m);
  });
}
