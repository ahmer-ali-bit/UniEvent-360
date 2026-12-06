import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/qa_repository.dart';

import 'event_details_fakes.dart';
import 'user_admin_fakes.dart';

/// 'ai' of 'org' (blank cover for widget tests).
EventModel qaEvent({EventStatus status = EventStatus.approved}) =>
    richEvent(status: status).copyWith(coverUrl: '', organizerId: 'org');

/// M23 moderators: the event's organizer and an admin.
UserModel qaOrganizer() =>
    testUser('org', UserRole.organizer, name: 'Neha Iyer');
UserModel qaAdmin() => testUser('adm', UserRole.admin, name: 'Admin A');

/// A question doc as students create it (+ moderation fields).
Map<String, dynamic> questionDoc({
  String uid = 'u1',
  String name = 'Sara Khan',
  String text = 'Will lunch be provided?',
  required DateTime at,
  int likes = 0,
  List<String> likedBy = const [],
  bool pinned = false,
  bool hidden = false,
  int reports = 0,
  List<String> reportedBy = const [],
  int replyCount = 0,
  Map<String, dynamic>? lastReply,
}) => {
  'uid': uid,
  'name': name,
  'photoUrl': null,
  'text': text,
  'likes': likes,
  'likedBy': likedBy,
  'isPinned': pinned,
  'isHidden': hidden,
  'reportCount': reports,
  'reportedBy': reportedBy,
  'replyCount': replyCount,
  'lastReply': lastReply,
  'createdAt': Timestamp.fromDate(at),
};

/// An organizer reply (also used as `lastReply` with an `id`).
Map<String, dynamic> replyDoc({
  required String text,
  required DateTime at,
  String? id,
  String name = 'Neha Iyer',
  String role = 'organizer',
}) => {
  'id': ?id,
  'uid': 'org',
  'name': name,
  'role': role,
  'text': text,
  'createdAt': Timestamp.fromDate(at),
};

/// [event] + [questions] (id → doc) + [replies] (question id → docs).
Future<FakeFirebaseFirestore> seedQa({
  EventModel? event,
  Map<String, Map<String, dynamic>> questions = const {},
  Map<String, List<Map<String, dynamic>>> replies = const {},
}) async {
  final db = FakeFirebaseFirestore();
  final e = event ?? qaEvent();
  await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  for (final MapEntry(:key, :value) in questions.entries) {
    await db.doc(FirestorePaths.question(e.id, key)).set(value);
  }
  for (final MapEntry(:key, :value) in replies.entries) {
    for (final (i, r) in value.indexed) {
      await db.doc('${FirestorePaths.questionReplies(e.id, key)}/r$i').set(r);
    }
  }
  return db;
}

/// Real clock: fake serverTimestamp is the real "now".
QaRepository qaRepo(FakeFirebaseFirestore db) => QaRepository(firestore: db);
