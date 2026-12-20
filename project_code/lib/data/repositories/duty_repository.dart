import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/date_utils.dart';
import '../../features/duty/logic/duty_logic.dart';
import '../models/event_model.dart';
import '../models/model_utils.dart';
import '../models/volunteer_models.dart';
import 'base_repository.dart';

/// M16 — volunteer duty check-in / check-out (`dutyLogs`). The open log
/// is locked on `volunteerAssignments/{eventId}_{uid}.openLogId`, so
/// rules allow only ONE open log per assignment and every close clears it.
class DutyRepository extends BaseRepository {
  DutyRepository({super.firestore, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  CollectionReference<Map<String, dynamic>> get _logs =>
      db.collection(FirestorePaths.dutyLogs);

  DocumentReference<Map<String, dynamic>> _assignment(String id) =>
      db.collection(FirestorePaths.volunteerAssignments).doc(id);

  static String _assignmentId(DutyLog l) => '${l.eventId}_${l.volunteerId}';

  static AppException _fail(String message) =>
      AppException('validation', message);

  // ───────────────────────── Read ─────────────────────────

  /// My newest sessions. Index: `dutyLogs (volunteerId, checkInAt DESC)`.
  Future<List<DutyLog>> myLogs(String uid) => safeCall(() async {
    final s = await _logs
        .where('volunteerId', isEqualTo: uid)
        .orderBy('checkInAt', descending: true)
        .limit(DutyLogic.logLimit)
        .get();
    return [for (final d in s.docs) DutyLog.fromMap(d.data(), d.id)];
  });

  /// My scans since the start of today (PKT), every event — `count()`.
  /// Index: `scans (volunteerId, at DESC)`.
  Future<int> scansToday(String uid) => count(
    db
        .collection(FirestorePaths.scans)
        .where('volunteerId', isEqualTo: uid)
        .where(
          'at',
          isGreaterThanOrEqualTo: Fx.ts(DateUtilsX.startOfDayPkt(_clock())),
        ),
  );

  // ───────────────────────── Auto-close ─────────────────────────

  /// Closes my open logs whose event ended more than 2 h ago (check-out
  /// = event end, `autoClosed: true`). Returns the closed logs.
  Future<List<DutyLog>> autoClose(String uid) => safeCall(() async {
    final s = await _logs
        .where('volunteerId', isEqualTo: uid)
        .where('checkOutAt', isNull: true)
        .limit(5)
        .get();
    final closed = <DutyLog>[];
    for (final d in s.docs) {
      final log = DutyLog.fromMap(d.data(), d.id);
      final e = await db.doc(FirestorePaths.event(log.eventId)).get();
      final data = e.data();
      if (data == null) continue;
      final end = EventModel.fromMap(data, e.id).endAt;
      if (!DutyLogic.autoCloseDue(log, end, _clock())) continue;
      final done = log.close(end, auto: true);
      try {
        await (db.batch()
              ..update(_logs.doc(log.id), {
                'checkOutAt': Fx.ts(end),
                'durationMinutes': done.durationMinutes,
                'autoClosed': true,
              })
              ..update(_assignment(_assignmentId(log)), {
                'openLogId': '',
                'updatedAt': FieldValue.serverTimestamp(),
              }))
            .commit();
        closed.add(done);
      } catch (_) {
        // Closed on another device already → nothing to do.
      }
    }
    return closed;
  });

  // ───────────────────────── Write ─────────────────────────

  /// Opens a duty log for [a] (server time) and locks the assignment.
  /// One transaction → a double tap or a second phone can't open two.
  Future<DutyLog> checkIn(VolunteerAssignment a, DutyFix fix) =>
      safeCall(() async {
        final ref = _logs.doc();
        await db.runTransaction((tx) async {
          final s = await tx.get(_assignment(a.id));
          final data = s.data();
          if (data == null) throw _fail('This duty no longer exists.');
          final fresh = VolunteerAssignment.fromMap(data, s.id);
          if (!fresh.isActive) {
            throw _fail('You are no longer on this event team.');
          }
          if (fresh.openLogId.isNotEmpty) {
            throw _fail('You are already checked in.');
          }
          final es = await tx.get(db.doc(FirestorePaths.event(a.eventId)));
          final ed = es.data();
          if (ed == null) throw _fail('This event is not available.');
          final e = EventModel.fromMap(ed, es.id);
          if (!DutyLogic.liveStatuses.contains(e.status)) {
            throw _fail('This event is ${e.status.label.toLowerCase()}.');
          }
          final (ok, why) = DutyLogic.window(e.startAt, e.endAt, _clock());
          if (!ok) throw _fail(why ?? 'Check-in is closed.');
          final log = DutyLog(
            id: ref.id,
            volunteerId: fresh.volunteerId,
            eventId: fresh.eventId,
            organizerId: fresh.organizerId,
            gate: fresh.gate,
            checkInAt: _clock(),
            checkInLat: fix.lat,
            checkInLng: fix.lng,
            locationVerified: fix.verified,
            distanceMeters: fix.meters,
          );
          tx.set(ref, log.toCreateMap());
          tx.update(_assignment(a.id), {
            'openLogId': ref.id,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
        final s = await ref.get();
        return DutyLog.fromMap(s.data() ?? const {}, s.id);
      });

  /// Closes [log] now (server time) and unlocks the assignment.
  Future<DutyLog> checkOut(DutyLog log) => safeCall(() async {
    final done = log.close(_clock());
    await (db.batch()
          ..update(_logs.doc(log.id), {
            'checkOutAt': FieldValue.serverTimestamp(),
            'durationMinutes': done.durationMinutes,
            'autoClosed': false,
          })
          ..update(_assignment(_assignmentId(log)), {
            'openLogId': '',
            'updatedAt': FieldValue.serverTimestamp(),
          }))
        .commit();
    return done;
  });
}
