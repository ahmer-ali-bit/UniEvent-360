import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../models/notification_model.dart';
import 'base_repository.dart';

/// `notifications` collection (M03). Other users' actions create docs here;
/// the owner's app lists them and pops them up as local notifications —
/// no paid push server needed.
class NotificationRepository extends BaseRepository {
  NotificationRepository({super.firestore});

  CollectionReference<Map<String, dynamic>> get _col =>
      db.collection(FirestorePaths.notifications);

  /// Index: userId ASC, createdAt DESC.
  Query<Map<String, dynamic>> _mine(String uid) => _col
      .where('userId', isEqualTo: uid)
      .orderBy('createdAt', descending: true);

  static List<NotificationModel> _models(
    QuerySnapshot<Map<String, dynamic>> s,
  ) => [for (final d in s.docs) NotificationModel.fromMap(d.data(), d.id)];

  Map<String, dynamic> _build({
    required String userId,
    required String title,
    required String body,
    required String type,
    required NotificationCategory category,
    required String createdBy,
    String? route,
    Map<String, dynamic> data = const {},
  }) => {
    'userId': userId,
    'title': title,
    'body': body,
    'type': type,
    'category': category.value,
    'route': route,
    'data': data,
    'isRead': false,
    'createdAt': FieldValue.serverTimestamp(),
    'createdBy': createdBy,
  };

  // ───────────────────────── Create ─────────────────────────

  Future<void> create({
    required String userId,
    required String title,
    required String body,
    required String type,
    required NotificationCategory category,
    required String createdBy,
    String? route,
    Map<String, dynamic> data = const {},
  }) => safeCall(
    () => _col.add(
      _build(
        userId: userId,
        title: title,
        body: body,
        type: type,
        category: category,
        createdBy: createdBy,
        route: route,
        data: data,
      ),
    ),
  );

  /// Same notification for many users, split into batches of ≤ 450 writes.
  Future<void> createForUsers(
    List<String> uids, {
    required String title,
    required String body,
    required String type,
    required NotificationCategory category,
    required String createdBy,
    String? route,
    Map<String, dynamic> data = const {},
  }) {
    return safeCall(() async {
      final unique = uids.toSet().toList(growable: false);
      for (var i = 0; i < unique.length; i += AppConstants.batchLimit) {
        final end = (i + AppConstants.batchLimit) > unique.length
            ? unique.length
            : i + AppConstants.batchLimit;
        final batch = db.batch();
        for (final uid in unique.sublist(i, end)) {
          batch.set(
            _col.doc(),
            _build(
              userId: uid,
              title: title,
              body: body,
              type: type,
              category: category,
              createdBy: createdBy,
              route: route,
              data: data,
            ),
          );
        }
        await batch.commit();
      }
    });
  }

  void addToBatch(
    WriteBatch batch, {
    required String userId,
    required String title,
    required String body,
    required String type,
    required NotificationCategory category,
    required String createdBy,
    String? route,
    Map<String, dynamic> data = const {},
  }) {
    batch.set(
      _col.doc(),
      _build(
        userId: userId,
        title: title,
        body: body,
        type: type,
        category: category,
        createdBy: createdBy,
        route: route,
        data: data,
      ),
    );
  }

  // ───────────────────────── Read ─────────────────────────

  /// Live: the newest [limit] notifications of [uid] (bounded listener).
  Stream<List<NotificationModel>> watchLatest(
    String uid, {
    required int limit,
  }) => safeStream(_mine(uid).limit(limit).snapshots().map(_models));

  /// One page older than [before] (null = newest page).
  Future<List<NotificationModel>> fetchOlder(
    String uid, {
    required int limit,
    DateTime? before,
  }) => safeCall(() async {
    var q = _mine(uid);
    if (before != null) {
      q = q.where('createdAt', isLessThan: Timestamp.fromDate(before));
    }
    return _models(await q.limit(limit).get());
  });

  // ───────────────────────── Update / delete ─────────────────────────

  Future<void> markRead(String id) =>
      safeCall(() => _col.doc(id).update({'isRead': true}));

  /// All unread → read, in batches of ≤ 450.
  Future<void> markAllRead(String uid) => safeCall(() async {
    while (true) {
      final s = await _col
          .where('userId', isEqualTo: uid)
          .where('isRead', isEqualTo: false)
          .limit(AppConstants.batchLimit)
          .get();
      if (s.docs.isEmpty) return;
      final batch = db.batch();
      for (final d in s.docs) {
        batch.update(d.reference, {'isRead': true});
      }
      await batch.commit();
      if (s.docs.length < AppConstants.batchLimit) return;
    }
  });

  Future<void> delete(String id) => safeCall(() => _col.doc(id).delete());

  /// Deletes every notification of [uid], in batches of ≤ 450.
  Future<void> deleteAll(String uid) => safeCall(() async {
    while (true) {
      final s = await _col
          .where('userId', isEqualTo: uid)
          .limit(AppConstants.batchLimit)
          .get();
      if (s.docs.isEmpty) return;
      final batch = db.batch();
      for (final d in s.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
      if (s.docs.length < AppConstants.batchLimit) return;
    }
  });
}
