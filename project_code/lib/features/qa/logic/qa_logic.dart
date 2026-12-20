import '../../../core/constants/enums.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/models/user_model.dart';

/// Q&A tabs.
enum QaSort {
  latest('Latest'),
  top('Top'),
  pinned('Pinned');

  const QaSort(this.label);
  final String label;
}

/// Why a question is reported (`reportReasons.<value>` +1).
enum ReportReason {
  spam('spam', 'Spam', 'Ads, links or the same post again and again'),
  offensive('offensive', 'Offensive', 'Rude, hateful or abusive words'),
  offTopic('offTopic', 'Off-topic', 'Not about this event');

  const ReportReason(this.value, this.label, this.hint);
  final String value;
  final String label;
  final String hint;
}

/// Why the composer is not shown.
enum QaBlock {
  /// Organizers / admins answer from Q&A Moderation (M23).
  staff,

  /// Cancelled or not published.
  closed,
}

/// M12 — pure Q&A rules (unit-tested).
abstract final class QaLogic {
  static const int textMin = 5;
  static const int textMax = 300;

  /// Live listener size; "Load more" adds the same again.
  static const int liveLimit = 30;
  static const int repliesPage = 10;

  /// Max questions per student per event per [window].
  static const int askPerHour = 5;
  static const Duration window = Duration(hours: 1);

  /// Reports that hide a question automatically.
  static const int hideAt = 5;

  /// Pinned questions per event (set by the organizer, M23).
  static const int maxPinned = 3;

  static const Set<EventStatus> openStatuses = {
    EventStatus.approved,
    EventStatus.postponed,
    EventStatus.completed,
  };
  static const Set<UserRole> askRoles = {UserRole.student, UserRole.volunteer};

  static final RegExp _blankLines = RegExp(r'\n{3,}');

  /// Trimmed, max one empty line in a row.
  static String clean(String text) =>
      text.trim().replaceAll(_blankLines, '\n\n');

  static String? textError(String text) {
    final t = clean(text);
    if (t.length < textMin) return 'Write at least $textMin characters';
    if (t.length > textMax) return 'Keep it under $textMax characters';
    return null;
  }

  static QaBlock? askBlock(UserModel? user, EventModel event) {
    if (user == null || !askRoles.contains(user.role)) return QaBlock.staff;
    if (!openStatuses.contains(event.status)) return QaBlock.closed;
    return null;
  }

  static String blockMessage(QaBlock b) => switch (b) {
    QaBlock.staff => 'Organizers answer questions from Q&A Moderation.',
    QaBlock.closed => 'Questions are closed for this event.',
  };

  /// My next ask counter, or null when the hourly limit is used up.
  static ({bool reset, int count})? nextAsk({
    required DateTime? windowStart,
    required int count,
    required DateTime now,
  }) {
    if (windowStart == null || !now.isBefore(windowStart.add(window))) {
      return (reset: true, count: 1);
    }
    if (count >= askPerHour) return null;
    return (reset: false, count: count + 1);
  }

  static String limitMessage(DateTime windowStart, DateTime now) {
    final left = windowStart.add(window).difference(now);
    final min = (left.inSeconds / 60).ceil().clamp(1, 60);
    return 'You can ask $askPerHour questions per hour. '
        'Try again in $min min.';
  }

  /// [q] after my like / unlike (optimistic UI).
  static QuestionModel toggledLike(QuestionModel q, String uid) {
    final liked = q.isLikedBy(uid);
    return q.copyWith(
      likes: liked ? (q.likes > 0 ? q.likes - 1 : 0) : q.likes + 1,
      likedBy: liked
          ? [
              for (final u in q.likedBy)
                if (u != uid) u,
            ]
          : [...q.likedBy, uid],
    );
  }

  /// The [hideAt]-th report hides the question.
  static bool hidesOnReport(QuestionModel q) => q.reportCount + 1 >= hideAt;

  static bool canReport(QuestionModel q, String? uid) =>
      uid != null && q.uid != uid && !q.isReportedBy(uid);

  /// Own question without replies.
  static bool canDelete(QuestionModel q, String? uid) =>
      uid != null && q.uid == uid && q.replyCount == 0;

  /// Latest / Top lists without the pinned ones (shown above them).
  static List<QuestionModel> unpinned(List<QuestionModel> list) => [
    for (final q in list)
      if (!q.isPinned) q,
  ];

  static String repliesLabel(int n) => n == 1 ? '1 reply' : '$n replies';

  static bool isStaffReply(ReplyModel r) =>
      r.role.rank >= UserRole.organizer.rank;
}
