import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../features/booking/logic/booking_logic.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/user_extras.dart';
import 'base_repository.dart';

/// M10 — Saved events: `users/{uid}/bookmarks/{eventId}`.
/// Every save / un-save is ONE batch with the event's
/// `counters.bookmarks ±1` (the rules check both happen together).
class BookmarkRepository extends BaseRepository {
  BookmarkRepository({super.firestore});

  /// Most saved events per student (keeps the listener small).
  static const int maxSaved = 100;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      db.collection(FirestorePaths.userBookmarks(uid));

  /// All my bookmarks, newest first (1 read per change).
  Stream<List<BookmarkModel>> watch(String uid) => safeStream(
    _col(uid)
        .limit(maxSaved)
        .snapshots()
        .map(
          (s) =>
              s.docs.map((d) => BookmarkModel.fromMap(d.data(), d.id)).toList()
                ..sort((a, b) {
                  final c = b.createdAt.compareTo(a.createdAt);
                  return c != 0 ? c : a.eventId.compareTo(b.eventId);
                }),
        ),
  );

  Future<void> add(String uid, EventModel e) => safeCall(() async {
    final b = BookmarkModel(
      eventId: e.id,
      title: e.title,
      coverUrl: e.coverUrl,
      venueName: e.venueName,
      startAt: e.startAt,
      createdAt: DateTime.now(),
    );
    await (db.batch()
          ..set(db.doc(FirestorePaths.bookmark(uid, e.id)), b.toCreateMap())
          ..update(db.doc(FirestorePaths.event(e.id)), {
            'counters.bookmarks': FieldValue.increment(1),
          }))
        .commit();
  });

  Future<void> remove(String uid, String eventId) => safeCall(() async {
    await (db.batch()
          ..delete(db.doc(FirestorePaths.bookmark(uid, eventId)))
          ..update(db.doc(FirestorePaths.event(eventId)), {
            'counters.bookmarks': FieldValue.increment(-1),
          }))
        .commit();
  });

  /// Delete Account: every bookmark goes (one small batch each).
  Future<void> removeAll(String uid) async {
    final snap = await _col(uid).get();
    for (final d in snap.docs) {
      try {
        await remove(uid, d.id);
      } on AppException {
        // An event that is gone keeps nothing to un-count.
      }
    }
  }

  /// One event (saved ones not in the Home cache). Null = no longer
  /// available (deleted / hidden by the rules).
  Future<EventModel?> fetchEvent(String id) => safeCall(() async {
    try {
      final s = await db.doc(FirestorePaths.event(id)).get();
      final data = s.data();
      return data == null ? null : EventModel.fromMap(data, s.id);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  });

  /// My order for [eventId] (doc id `{eventId}_{uid}`), if any.
  Future<BookingModel?> fetchBooking(String uid, String eventId) =>
      safeCall(() async {
        final s = await db
            .doc(FirestorePaths.booking(BookingLogic.bookingId(eventId, uid)))
            .get();
        final data = s.data();
        return data == null ? null : BookingModel.fromMap(data, s.id);
      });
}
