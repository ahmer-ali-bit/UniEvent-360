import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import 'base_repository.dart';

/// M14 — certificates come from the student's USED tickets + their events.
/// Nothing is written except the profile's `certificatesCount`.
class CertificateRepository extends BaseRepository {
  CertificateRepository({super.firestore});

  /// Events stay cached for the app session (a completed event never
  /// changes) → opening the list again costs only the ticket page.
  final Map<String, EventModel?> _events = {};

  static const _chunk = 10;

  CollectionReference<Map<String, dynamic>> get _tickets =>
      db.collection(FirestorePaths.tickets);

  /// Index: `userId ASC, status ASC, eventStartAt DESC` (from M08).
  Query<Map<String, dynamic>> _used(String uid) => _tickets
      .where('userId', isEqualTo: uid)
      .where('status', isEqualTo: TicketStatus.used.value)
      .orderBy('eventStartAt', descending: true);

  Future<PageResult<TicketModel>> fetchUsed(
    String uid, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: _used(uid),
    fromMap: TicketModel.fromMap,
    startAfter: startAfter,
  );

  /// Events by id, 10 parallel reads at a time, cached (null = missing).
  Future<Map<String, EventModel?>> fetchEvents(Iterable<String> ids) =>
      safeCall(() async {
        final todo = {
          for (final id in ids)
            if (id.isNotEmpty && !_events.containsKey(id)) id,
        }.toList();
        for (var i = 0; i < todo.length; i += _chunk) {
          final part = todo.skip(i).take(_chunk);
          final snaps = await Future.wait(
            part.map((id) => db.doc(FirestorePaths.event(id)).get()),
          );
          for (final s in snaps) {
            final data = s.data();
            _events[s.id] = data == null
                ? null
                : EventModel.fromMap(data, s.id);
          }
        }
        return {for (final id in ids) id: _events[id]};
      });

  /// One ticket (null when missing or not readable by me).
  Future<TicketModel?> ticket(String id) => safeCall(() async {
    try {
      final s = await db.doc(FirestorePaths.ticket(id)).get();
      final data = s.data();
      return data == null ? null : TicketModel.fromMap(data, s.id);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  });

  /// My used tickets of one event (to pick the certificate's ticket).
  Future<List<TicketModel>> usedOf(String uid, String eventId) =>
      safeCall(() async {
        final s = await _tickets
            .where('userId', isEqualTo: uid)
            .where('eventId', isEqualTo: eventId)
            .where('status', isEqualTo: TicketStatus.used.value)
            .limit(20)
            .get();
        return [for (final d in s.docs) TicketModel.fromMap(d.data(), d.id)];
      });

  /// Profile stat (allowed by the owner-update rule).
  Future<void> syncCount(String uid, int count) => safeCall(
    () => db.doc(FirestorePaths.user(uid)).update({'certificatesCount': count}),
  );

  /// Pull to refresh: read the events again.
  void clearCache() => _events.clear();
}
