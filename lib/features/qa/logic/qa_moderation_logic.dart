import '../../../core/constants/enums.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/models/user_model.dart';
import 'qa_logic.dart';

/// Moderation tabs.
enum QaFilter {
  all('All'),
  unanswered('Unanswered'),
  pinned('Pinned'),
  hidden('Hidden'),
  reported('Reported');

  const QaFilter(this.label);
  final String label;
}

/// Sort menu (Reported is always "most reported first").
enum QaOrder {
  newest('Newest first'),
  oldest('Oldest first'),
  liked('Most liked');

  const QaOrder(this.label);
  final String label;
}

/// Stat cards + tab counts (server `count()` aggregations).
class QaModCounts {
  const QaModCounts({
    required this.total,
    required this.answered,
    required this.pinned,
    required this.hidden,
    required this.unanswered,
    required this.reported,
  });

  final int total;
  final int answered;
  final int pinned;
  final int hidden;

  /// Visible questions without a reply.
  final int unanswered;
  final int reported;
}

/// M23 — pure moderation rules (unit-tested).
abstract final class QaModerationLogic {
  static const int replyMax = 2000;
  static const int pageSize = 20;

  static final RegExp _blankLines = RegExp(r'\n{3,}');

  /// Trimmed, max one empty line in a row.
  static String clean(String text) =>
      text.trim().replaceAll(_blankLines, '\n\n');

  static String? replyError(String text) {
    final t = clean(text);
    if (t.isEmpty) return 'Write a reply first';
    if (t.length > replyMax) return 'Keep it under $replyMax characters';
    return null;
  }

  /// The event's organizer or any admin (active accounts only).
  static bool canModerate(UserModel? u, EventModel e) =>
      u != null &&
      u.isActive &&
      (u.role.rank >= UserRole.admin.rank ||
          (u.role == UserRole.organizer && e.organizerId == u.uid));

  static bool canEditReply(ReplyModel r, String? uid) =>
      uid != null && r.uid == uid;

  /// Own reply, or any reply for admins.
  static bool canDeleteReply(ReplyModel r, UserModel? u) =>
      u != null && (r.uid == u.uid || u.role.rank >= UserRole.admin.rank);

  /// Why [q] can't be pinned now (null = OK). [pinned] = other pinned ids.
  static String? pinBlock(QuestionModel q, int pinned) {
    if (q.isHidden) return 'Unhide this question before pinning it.';
    if (pinned >= QaLogic.maxPinned) {
      return 'You can pin up to ${QaLogic.maxPinned} questions. '
          'Unpin one first.';
    }
    return null;
  }

  /// Pinned ids after pinning / unpinning [qid] ([live] = ids that are
  /// still pinned questions; stale ones are dropped).
  static List<String> nextPins(List<String> live, String qid, bool pin) => [
    for (final id in live)
      if (id != qid) id,
    if (pin) qid,
  ];

  /// The newest reply that stays after deleting [deletedId]
  /// ([newestFirst] = the 2 newest replies).
  static ReplyModel? lastAfterDelete(
    List<ReplyModel> newestFirst,
    String deletedId,
  ) {
    for (final r in newestFirst) {
      if (r.id != deletedId) return r;
    }
    return null;
  }

  /// Number on a filter pill (All shows none).
  static int? filterCount(QaFilter f, QaModCounts? c) => switch (f) {
    QaFilter.all => null,
    QaFilter.unanswered => c?.unanswered,
    QaFilter.pinned => c?.pinned,
    QaFilter.hidden => c?.hidden,
    QaFilter.reported => c?.reported,
  };

  static String roleLabel(UserRole r) => switch (r) {
    UserRole.organizer => 'Organizer',
    UserRole.admin => 'Admin',
    UserRole.superAdmin => 'Super Admin',
    _ => r.label,
  };

  /// "Post Reply as Organizer" / "as Admin".
  static String postLabel(UserRole r) => 'Post Reply as ${roleLabel(r)}';

  /// Reasons with at least one report, most first.
  static List<(ReportReason, int)> reasons(QuestionModel q) {
    final out =
        [
          for (final r in ReportReason.values)
            if ((q.reportReasons[r.value] ?? 0) > 0)
              (r, q.reportReasons[r.value] ?? 0),
        ]..sort((a, b) {
          final byCount = b.$2.compareTo(a.$2);
          return byCount != 0 ? byCount : a.$1.index.compareTo(b.$1.index);
        });
    return out;
  }

  /// "3 of 5 reports — 2 more hide it automatically."
  static String reportNote(QuestionModel q) {
    if (q.isHidden) return 'Hidden from students.';
    final left = QaLogic.hideAt - q.reportCount;
    if (left <= 0) return 'Will hide on the next report.';
    return '${q.reportCount} of ${QaLogic.hideAt} reports — $left more '
        'hide${left == 1 ? 's' : ''} it automatically.';
  }

  /// Visible, no reply yet.
  static bool needsReply(QuestionModel q) => !q.isHidden && q.replyCount == 0;
}
