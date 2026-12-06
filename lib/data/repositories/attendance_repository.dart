import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../features/attendance/logic/attendance_logic.dart';
import '../models/booking_models.dart';
import '../models/event_sub_models.dart';
import '../models/model_utils.dart';
import 'base_repository.dart';

/// M17 — Live Attendance. Read-only, built for the free plan:
/// - `stats/live` listener: 1 read + 1 per change.
/// - inventory listener: 1 read per tier + 1 per sale.
/// - Recent Scans listener: 15 reads + 1 per new scan.
/// - team gates: one small query per event open.
class AttendanceRepository extends BaseRepository {
  AttendanceRepository({super.firestore});

  Query<Map<String, dynamic>> _scans(
    String eventId,
    String? gate, {
    DateTime? before,
  }) {
    Query<Map<String, dynamic>> q = db
        .collection(FirestorePaths.scans)
        .where('eventId', isEqualTo: eventId);
    if (gate != null) q = q.where('gate', isEqualTo: gate);
    if (before != null) q = q.where('at', isLessThan: Fx.ts(before));
    return q.orderBy('at', descending: true).limit(AttendanceLogic.pageSize);
  }

  static List<ScanModel> _list(QuerySnapshot<Map<String, dynamic>> s) => [
    for (final d in s.docs) ScanModel.fromMap(d.data(), d.id),
  ];

  /// Gate counters of the event (zeros until the first scan).
  Stream<LiveStatsModel> watchLive(String eventId) => safeStream(
    db
        .doc(FirestorePaths.eventLiveStats(eventId))
        .snapshots()
        .map(
          (s) => switch (s.data()) {
            final m? => LiveStatsModel.fromMap(m),
            null => LiveStatsModel.empty,
          },
        ),
  );

  /// Tickets sold across all tiers.
  Stream<int> watchSold(String eventId) => safeStream(
    db
        .collection(FirestorePaths.eventInventory(eventId))
        .snapshots()
        .map(
          (s) => AttendanceLogic.totalSold([
            for (final d in s.docs) InventoryModel.fromMap(d.data(), d.id),
          ]),
        ),
  );

  /// Newest [AttendanceLogic.pageSize] scans (all gates or one).
  /// Index: `scans (eventId, at DESC)` / `(eventId, gate, at DESC)`.
  Stream<List<ScanModel>> watchRecent(String eventId, {String? gate}) =>
      safeStream(_scans(eventId, gate).snapshots().map(_list));

  /// "Load more": the page right before [before].
  Future<List<ScanModel>> olderScans(
    String eventId, {
    required DateTime before,
    String? gate,
  }) => safeCall(() async {
    final s = await _scans(eventId, gate, before: before).get();
    return _list(s);
  });

  /// Gates with an active volunteer right now.
  Future<Set<String>> staffedGates(String eventId) => safeCall(() async {
    final s = await db
        .collection(FirestorePaths.volunteerAssignments)
        .where('eventId', isEqualTo: eventId)
        .where('isActive', isEqualTo: true)
        .limit(AttendanceLogic.teamLimit)
        .get();
    return {
      for (final d in s.docs)
        if (Fx.str(d.data()['gate']) case final g when g.isNotEmpty) g,
    };
  });
}
