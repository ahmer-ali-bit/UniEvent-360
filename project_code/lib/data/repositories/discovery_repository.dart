import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/firestore_paths.dart';
import '../models/event_model.dart';
import 'base_repository.dart';

/// One snapshot of the discovery stream + the cursor for "Load more".
typedef DiscoveryBatch = ({
  List<EventModel> events,
  DocumentSnapshot<Map<String, dynamic>>? lastDoc,
  bool hasMore,
});

/// M05 — published events for students. ONE long-lived query (limit 100)
/// feeds every Home section, Search and Explore, so sections cost no
/// extra reads. Index: `status ASC, endAt ASC` (already deployed).
class DiscoveryRepository extends BaseRepository {
  DiscoveryRepository({super.firestore});

  static const int streamLimit = 100;
  static const int searchLimit = 20;
  static const List<String> published = ['approved', 'postponed'];

  Query<Map<String, dynamic>> _upcoming(DateTime now) => db
      .collection(FirestorePaths.events)
      .where('status', whereIn: published)
      .where('endAt', isGreaterThanOrEqualTo: Timestamp.fromDate(now))
      .orderBy('endAt');

  /// Live list of published events that have not ended (soonest-ending
  /// first; the UI sorts by start time).
  Stream<DiscoveryBatch> watchUpcoming(DateTime now) => safeStream(
    _upcoming(now).limit(streamLimit).snapshots().map((s) {
      final docs = s.docs;
      return (
        events: [for (final d in docs) EventModel.fromMap(d.data(), d.id)],
        lastDoc: docs.isEmpty ? null : docs.last,
        hasMore: docs.length == streamLimit,
      );
    }),
  );

  /// Next 20 after the stream (only when the student scrolls past 100).
  Future<PageResult<EventModel>> more(
    DateTime now,
    DocumentSnapshot<Map<String, dynamic>> after,
  ) => fetchPage(
    query: _upcoming(now),
    fromMap: EventModel.fromMap,
    startAfter: after,
  );

  /// Server search on one token (`searchKeywords array-contains`).
  /// Index: `searchKeywords CONTAINS, status ASC, endAt ASC`.
  Future<List<EventModel>> search(String token, DateTime now) =>
      safeCall(() async {
        final snap = await _upcoming(now)
            .where('searchKeywords', arrayContains: token)
            .limit(searchLimit)
            .get();
        return [for (final d in snap.docs) EventModel.fromMap(d.data(), d.id)];
      });
}
