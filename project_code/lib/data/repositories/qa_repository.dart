import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../../features/qa/logic/qa_logic.dart';
import '../../features/qa/logic/qa_moderation_logic.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import 'base_repository.dart';

/// M12 — Event Q&A (student side): ask, like, report, delete.
/// M23 — Moderation (the event's organizer or any admin): reply, edit /
/// delete replies, pin (max 3, ids kept in `qaMeta/pins`), hide and
/// clear reports. Lists are bounded live listeners that live only while
/// a Q&A page is open.
class QaRepository extends BaseRepository {
  QaRepository({super.firestore, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  CollectionReference<Map<String, dynamic>> _questions(String eventId) =>
      db.collection(FirestorePaths.eventQuestions(eventId));

  DocumentReference<Map<String, dynamic>> _question(
    String eventId,
    String qid,
  ) => db.doc(FirestorePaths.question(eventId, qid));

  Future<EventModel> event(String id) => safeCall(() async {
    final s = await db.doc(FirestorePaths.event(id)).get();
    final data = s.data();
    if (data == null) throw AppException.notFound('Event');
    return EventModel.fromMap(data, s.id);
  });

  /// Visible questions only (students may not read hidden ones).
  /// Indexes: `isHidden, createdAt DESC` · `isHidden, likes DESC,
  /// createdAt DESC` · `isHidden, isPinned, createdAt DESC`.
  Query<Map<String, dynamic>> _query(String eventId, QaSort sort) {
    final visible = _questions(eventId).where('isHidden', isEqualTo: false);
    return switch (sort) {
      QaSort.latest => visible.orderBy('createdAt', descending: true),
      QaSort.top =>
        visible
            .orderBy('likes', descending: true)
            .orderBy('createdAt', descending: true),
      QaSort.pinned =>
        visible
            .where('isPinned', isEqualTo: true)
            .orderBy('createdAt', descending: true),
    };
  }

  Stream<List<QuestionModel>> watchQuestions(
    String eventId, {
    required QaSort sort,
    required int limit,
  }) => safeStream(
    _query(eventId, sort)
        .limit(limit)
        .snapshots()
        .map(
          (s) => [
            for (final d in s.docs) QuestionModel.fromMap(d.data(), d.id),
          ],
        ),
  );

  /// One page of replies, oldest first. [after] = time of the last one.
  Future<List<ReplyModel>> replies(
    String eventId,
    String qid, {
    DateTime? after,
  }) => safeCall(() async {
    Query<Map<String, dynamic>> q = db
        .collection(FirestorePaths.questionReplies(eventId, qid))
        .orderBy('createdAt');
    if (after != null) {
      q = q.where('createdAt', isGreaterThan: Timestamp.fromDate(after));
    }
    final s = await q.limit(QaLogic.repliesPage).get();
    return [for (final d in s.docs) ReplyModel.fromMap(d.data(), d.id)];
  });

  /// ONE transaction: the question + my hourly counter + a notification
  /// to the organizer. Throws [AppException].
  Future<QuestionModel> ask({
    required UserModel user,
    required EventModel event,
    required String text,
  }) async {
    final block = QaLogic.askBlock(user, event);
    if (block != null) {
      throw AppException.validation(QaLogic.blockMessage(block));
    }
    final invalid = QaLogic.textError(text);
    if (invalid != null) throw AppException.validation(invalid);
    final body = QaLogic.clean(text);
    final ref = _questions(event.id).doc();
    final counterRef = db.doc(FirestorePaths.qaUser(event.id, user.uid));
    return safeCall(
      () => db.runTransaction((tx) async {
        final counter = (await tx.get(counterRef)).data();
        final now = _clock();
        final start = Fx.dateOrNull(counter?['windowStart']);
        final next = QaLogic.nextAsk(
          windowStart: start,
          count: Fx.integer(counter?['count']),
          now: now,
        );
        if (next == null) {
          throw AppException.validation(
            QaLogic.limitMessage(start ?? now, now),
          );
        }
        tx.set(ref, {
          'uid': user.uid,
          'name': user.name,
          'photoUrl': user.photoUrl,
          'text': body,
          'likes': 0,
          'likedBy': const <String>[],
          'isPinned': false,
          'isHidden': false,
          'reportCount': 0,
          'reportedBy': const <String>[],
          'replyCount': 0,
          'lastReply': null,
          'createdAt': FieldValue.serverTimestamp(),
        });
        tx.set(counterRef, {
          'count': next.count,
          'windowStart': next.reset
              ? FieldValue.serverTimestamp()
              : counter?['windowStart'],
          'lastAskedAt': FieldValue.serverTimestamp(),
          'lastQuestionId': ref.id,
        });
        final organizer = event.organizerId;
        if (organizer.isNotEmpty && organizer != user.uid) {
          final d = NotificationFactory.newQuestion(
            eventTitle: event.title,
            eventId: event.id,
          );
          tx.set(db.collection(FirestorePaths.notifications).doc(), {
            'userId': organizer,
            'title': d.title,
            'body': d.body,
            'type': d.type,
            'category': d.category.value,
            'route': d.route,
            'data': {'eventId': event.id, 'questionId': ref.id},
            'isRead': false,
            'createdAt': FieldValue.serverTimestamp(),
            'createdBy': user.uid,
          });
        }
        return QuestionModel(
          id: ref.id,
          uid: user.uid,
          name: user.name,
          photoUrl: user.photoUrl,
          text: body,
          createdAt: now,
        );
      }),
    );
  }

  Future<QuestionModel> _read(
    Transaction tx,
    String eventId,
    String qid,
  ) async {
    final data = (await tx.get(_question(eventId, qid))).data();
    if (data == null) throw AppException.notFound('Question');
    return QuestionModel.fromMap(data, qid);
  }

  /// Like / unlike (likes ±1 with my uid in `likedBy`). True = liked now.
  Future<bool> toggleLike({
    required String eventId,
    required String qid,
    required String uid,
  }) => safeCall(
    () => db.runTransaction((tx) async {
      final q = await _read(tx, eventId, qid);
      final liked = q.isLikedBy(uid);
      tx.update(_question(eventId, qid), {
        'likes': FieldValue.increment(liked ? -1 : 1),
        'likedBy': liked
            ? FieldValue.arrayRemove([uid])
            : FieldValue.arrayUnion([uid]),
      });
      return !liked;
    }),
  );

  /// One report per user; the [QaLogic.hideAt]-th hides the question.
  /// True = this report hid it.
  Future<bool> report({
    required String eventId,
    required String qid,
    required String uid,
    required ReportReason reason,
  }) => safeCall(
    () => db.runTransaction((tx) async {
      final q = await _read(tx, eventId, qid);
      if (!QaLogic.canReport(q, uid)) {
        throw AppException.validation(
          q.uid == uid
              ? "You can't report your own question."
              : 'You already reported this question.',
        );
      }
      final hide = QaLogic.hidesOnReport(q);
      tx.update(_question(eventId, qid), {
        'reportCount': FieldValue.increment(1),
        'reportedBy': FieldValue.arrayUnion([uid]),
        'reportReasons.${reason.value}': FieldValue.increment(1),
        if (hide) 'isHidden': true,
      });
      return hide;
    }),
  );

  /// My own question, only while it has no replies.
  Future<void> delete({
    required String eventId,
    required String qid,
    required String uid,
  }) => safeCall(
    () => db.runTransaction((tx) async {
      final q = await _read(tx, eventId, qid);
      if (!QaLogic.canDelete(q, uid)) {
        throw AppException.validation(
          'Only your own questions without replies can be deleted.',
        );
      }
      tx.delete(_question(eventId, qid));
    }),
  );

  // ═══════════════════════ M23 — Moderation ═══════════════════════

  DocumentReference<Map<String, dynamic>> _pins(String eventId) =>
      db.doc(FirestorePaths.qaPins(eventId));

  CollectionReference<Map<String, dynamic>> _replies(
    String eventId,
    String qid,
  ) => db.collection(FirestorePaths.questionReplies(eventId, qid));

  void _ensureModerator(UserModel staff, EventModel event) {
    if (!QaModerationLogic.canModerate(staff, event)) {
      throw AppException.permission();
    }
  }

  /// Every question (hidden too). Reported = most reported first.
  Query<Map<String, dynamic>> _modQuery(
    String eventId,
    QaFilter filter,
    QaOrder order,
  ) {
    final col = _questions(eventId);
    if (filter == QaFilter.reported) {
      return col
          .where('reportCount', isGreaterThan: 0)
          .orderBy('reportCount', descending: true)
          .orderBy('createdAt', descending: true);
    }
    final Query<Map<String, dynamic>> base = switch (filter) {
      QaFilter.unanswered =>
        col
            .where('isHidden', isEqualTo: false)
            .where('replyCount', isEqualTo: 0),
      QaFilter.pinned => col.where('isPinned', isEqualTo: true),
      QaFilter.hidden => col.where('isHidden', isEqualTo: true),
      _ => col,
    };
    return switch (order) {
      QaOrder.newest => base.orderBy('createdAt', descending: true),
      QaOrder.oldest => base.orderBy('createdAt'),
      QaOrder.liked =>
        base
            .orderBy('likes', descending: true)
            .orderBy('createdAt', descending: true),
    };
  }

  Stream<List<QuestionModel>> watchModeration(
    String eventId, {
    required QaFilter filter,
    required QaOrder order,
    required int limit,
  }) => safeStream(
    _modQuery(eventId, filter, order)
        .limit(limit)
        .snapshots()
        .map(
          (s) => [
            for (final d in s.docs) QuestionModel.fromMap(d.data(), d.id),
          ],
        ),
  );

  /// Stat cards + tab counts (6 aggregations, ~1 read each).
  Future<QaModCounts> moderationCounts(String eventId) => safeCall(() async {
    final col = _questions(eventId);
    final r = await Future.wait([
      count(col),
      count(col.where('replyCount', isGreaterThan: 0)),
      count(col.where('isPinned', isEqualTo: true)),
      count(col.where('isHidden', isEqualTo: true)),
      count(
        col
            .where('isHidden', isEqualTo: false)
            .where('replyCount', isEqualTo: 0),
      ),
      count(col.where('reportCount', isGreaterThan: 0)),
    ]);
    return QaModCounts(
      total: r[0],
      answered: r[1],
      pinned: r[2],
      hidden: r[3],
      unanswered: r[4],
      reported: r[5],
    );
  });

  /// ONE transaction: the reply + `replyCount +1` / `lastReply` + a
  /// notification to the asker ("Organizer answered your question").
  Future<ReplyModel> reply({
    required UserModel staff,
    required EventModel event,
    required String qid,
    required String text,
  }) async {
    _ensureModerator(staff, event);
    final invalid = QaModerationLogic.replyError(text);
    if (invalid != null) throw AppException.validation(invalid);
    final body = QaModerationLogic.clean(text);
    final ref = _replies(event.id, qid).doc();
    return safeCall(
      () => db.runTransaction((tx) async {
        final q = await _read(tx, event.id, qid);
        final data = {
          'uid': staff.uid,
          'name': staff.name,
          'role': staff.role.value,
          'text': body,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': null,
        };
        tx.set(ref, data);
        tx.update(_question(event.id, qid), {
          'replyCount': FieldValue.increment(1),
          'lastReply': {...data, 'id': ref.id},
        });
        if (q.uid.isNotEmpty && q.uid != staff.uid) {
          final d = NotificationFactory.questionAnswered(
            eventTitle: event.title,
            eventId: event.id,
          );
          tx.set(db.collection(FirestorePaths.notifications).doc(), {
            'userId': q.uid,
            'title': d.title,
            'body': d.body,
            'type': d.type,
            'category': d.category.value,
            'route': d.route,
            'data': {'eventId': event.id, 'questionId': qid},
            'isRead': false,
            'createdAt': FieldValue.serverTimestamp(),
            'createdBy': staff.uid,
          });
        }
        return ReplyModel(
          id: ref.id,
          uid: staff.uid,
          name: staff.name,
          role: staff.role,
          text: body,
          createdAt: _clock(),
        );
      }),
    );
  }

  /// My own reply (also the card's `lastReply` when it is the newest).
  Future<ReplyModel> editReply({
    required UserModel staff,
    required EventModel event,
    required String qid,
    required ReplyModel reply,
    required String text,
  }) async {
    _ensureModerator(staff, event);
    if (!QaModerationLogic.canEditReply(reply, staff.uid)) {
      throw AppException.validation('You can only edit your own replies.');
    }
    final invalid = QaModerationLogic.replyError(text);
    if (invalid != null) throw AppException.validation(invalid);
    final body = QaModerationLogic.clean(text);
    final qRef = _question(event.id, qid);
    final rRef = db.doc(FirestorePaths.reply(event.id, qid, reply.id));
    return safeCall(
      () => db.runTransaction((tx) async {
        final q = (await tx.get(qRef)).data();
        if (q == null) throw AppException.notFound('Question');
        if (!(await tx.get(rRef)).exists) throw AppException.notFound('Reply');
        final changes = {
          'text': body,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        tx.update(rRef, changes);
        final last = Fx.map(q['lastReply']);
        if (last['id'] == reply.id) {
          tx.update(qRef, {
            'lastReply': {...last, ...changes},
          });
        }
        return ReplyModel(
          id: reply.id,
          uid: reply.uid,
          name: reply.name,
          role: reply.role,
          text: body,
          createdAt: reply.createdAt,
          updatedAt: _clock(),
        );
      }),
    );
  }

  /// Own reply (admins: any). `lastReply` moves to the previous one.
  Future<void> deleteReply({
    required UserModel staff,
    required EventModel event,
    required String qid,
    required ReplyModel reply,
  }) async {
    _ensureModerator(staff, event);
    if (!QaModerationLogic.canDeleteReply(reply, staff)) {
      throw AppException.validation('You can only delete your own replies.');
    }
    final qRef = _question(event.id, qid);
    final rRef = db.doc(FirestorePaths.reply(event.id, qid, reply.id));
    return safeCall(() async {
      final top = await _replies(
        event.id,
        qid,
      ).orderBy('createdAt', descending: true).limit(2).get();
      final next = QaModerationLogic.lastAfterDelete([
        for (final d in top.docs) ReplyModel.fromMap(d.data(), d.id),
      ], reply.id);
      await db.runTransaction((tx) async {
        final q = await _read(tx, event.id, qid);
        if (!(await tx.get(rRef)).exists) throw AppException.notFound('Reply');
        tx.delete(rRef);
        tx.update(qRef, {
          'replyCount': FieldValue.increment(q.replyCount > 0 ? -1 : 0),
          if (q.lastReply?.id == reply.id)
            'lastReply': switch (next) {
              final r? => {...r.toMap(), 'id': r.id},
              null => null,
            },
        });
      });
    });
  }

  /// Pin (max [QaLogic.maxPinned], not hidden) / unpin. Stale ids
  /// (deleted or unpinned questions) are dropped on the way.
  Future<void> setPinned({
    required UserModel staff,
    required EventModel event,
    required String qid,
    required bool pinned,
  }) async {
    _ensureModerator(staff, event);
    final pinsRef = _pins(event.id);
    return safeCall(
      () => db.runTransaction((tx) async {
        final q = await _read(tx, event.id, qid);
        final ids = Fx.strList((await tx.get(pinsRef)).data()?['ids']);
        final live = <String>[];
        for (final id in ids) {
          if (id == qid) continue;
          final other = (await tx.get(_question(event.id, id))).data();
          if (other != null && Fx.boolean(other['isPinned'])) live.add(id);
        }
        if (pinned) {
          final block = QaModerationLogic.pinBlock(q, live.length);
          if (block != null) throw AppException.validation(block);
        }
        tx.set(pinsRef, {
          'ids': QaModerationLogic.nextPins(live, qid, pinned),
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': staff.uid,
        });
        tx.update(_question(event.id, qid), {'isPinned': pinned});
      }),
    );
  }

  /// Hide (also unpins) / unhide. Hidden = gone for students.
  Future<void> setHidden({
    required UserModel staff,
    required EventModel event,
    required String qid,
    required bool hidden,
  }) async {
    _ensureModerator(staff, event);
    final pinsRef = _pins(event.id);
    return safeCall(
      () => db.runTransaction((tx) async {
        final q = await _read(tx, event.id, qid);
        final unpin = hidden && q.isPinned;
        final ids = unpin
            ? Fx.strList((await tx.get(pinsRef)).data()?['ids'])
            : const <String>[];
        if (unpin) {
          tx.set(pinsRef, {
            'ids': QaModerationLogic.nextPins(ids, qid, false),
            'updatedAt': FieldValue.serverTimestamp(),
            'updatedBy': staff.uid,
          });
        }
        tx.update(_question(event.id, qid), {
          'isHidden': hidden,
          if (unpin) 'isPinned': false,
        });
      }),
    );
  }

  /// Reviewed → reports back to zero (students may report again).
  Future<void> clearReports({
    required UserModel staff,
    required EventModel event,
    required String qid,
  }) async {
    _ensureModerator(staff, event);
    return safeCall(
      () => _question(event.id, qid).update({
        'reportCount': 0,
        'reportedBy': const <String>[],
        'reportReasons': FieldValue.delete(),
      }),
    );
  }
}
