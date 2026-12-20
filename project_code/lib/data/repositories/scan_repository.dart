import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/errors/error_mapper.dart';
import '../../core/utils/date_utils.dart';
import '../../features/scanner/logic/scan_logic.dart';
import '../../features/volunteers/logic/volunteer_logic.dart';
import '../models/booking_models.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import '../models/volunteer_models.dart';
import '../services/qr_crypto_service.dart';
import 'base_repository.dart';

/// M15 — gate scanning. Online only: every VALID entry is ONE Firestore
/// transaction (ticket → used + scan log + counters), so two gates can
/// never admit the same ticket. Rejected scans are logged in a batch.
class ScanRepository extends BaseRepository {
  ScanRepository({
    super.firestore,
    this._crypto,
    Future<bool> Function()? hasInternet,
    DateTime Function()? clock,
  }) : _hasInternet = hasInternet ?? _alwaysOnline,
       _clock = clock ?? DateTime.now;

  final QrCryptoService? _crypto;
  final Future<bool> Function() _hasInternet;
  final DateTime Function() _clock;

  static Future<bool> _alwaysOnline() async => true;

  /// False when the QR keys are missing from `env.json`.
  bool get canDecode => _crypto != null;

  static const Set<String> _networkCodes = {
    'network',
    'unavailable',
    'deadline-exceeded',
    'timeout',
  };

  CollectionReference<Map<String, dynamic>> get _scans =>
      db.collection(FirestorePaths.scans);

  DocumentReference<Map<String, dynamic>> _ticket(String id) =>
      db.doc(FirestorePaths.ticket(id));

  // ───────────────────────── Read ─────────────────────────

  Query<Map<String, dynamic>> _mine(String uid) => _scans
      .where('volunteerId', isEqualTo: uid)
      .orderBy('at', descending: true);

  /// My newest scans (any event). Index: `scans (volunteerId, at DESC)`.
  Future<List<ScanModel>> recent(String uid, {int limit = 5}) =>
      safeCall(() async {
        final s = await _mine(uid).limit(limit).get();
        return [for (final d in s.docs) ScanModel.fromMap(d.data(), d.id)];
      });

  /// Today's total + valid scans of [a] (2 `count()`).
  Future<ScanStats> today(VolunteerAssignment a) => safeCall(() async {
    final since = Fx.ts(DateUtilsX.startOfDayPkt(_clock()));
    final q = _scans
        .where('eventId', isEqualTo: a.eventId)
        .where('volunteerId', isEqualTo: a.volunteerId)
        .where('organizerId', isEqualTo: a.organizerId);
    final r = await Future.wait([
      count(q.where('at', isGreaterThanOrEqualTo: since)),
      count(
        q
            .where('result', isEqualTo: ScanResult.valid.value)
            .where('at', isGreaterThanOrEqualTo: since),
      ),
    ]);
    return ScanStats(total: r[0], valid: r[1]);
  });

  /// My open duty session for [a] (M16 writes it).
  Future<DutyLog?> openDuty(VolunteerAssignment a) => safeCall(() async {
    final s = await db
        .collection(FirestorePaths.dutyLogs)
        .where('volunteerId', isEqualTo: a.volunteerId)
        .where('eventId', isEqualTo: a.eventId)
        .where('checkOutAt', isNull: true)
        .limit(1)
        .get();
    return s.docs.isEmpty
        ? null
        : DutyLog.fromMap(s.docs.first.data(), s.docs.first.id);
  });

  /// Manual Entry: the tickets behind a booking code / ticket id.
  Future<List<TicketModel>> findTickets(ManualCode code, String eventId) =>
      safeCall(() async {
        if (code.kind == ManualKind.ticketId) {
          final s = await _ticket(code.value).get();
          final data = s.data();
          return data == null ? [] : [TicketModel.fromMap(data, s.id)];
        }
        final s = await db
            .collection(FirestorePaths.tickets)
            .where('eventId', isEqualTo: eventId)
            .where('bookingCode', isEqualTo: code.value)
            .limit(ScanLogic.manualMatches)
            .get();
        final list = [
          for (final d in s.docs)
            if (TicketModel.fromMap(d.data(), d.id) case final t
                when code.seat == null || t.seat == code.seat)
              t,
        ]..sort((a, b) => a.seat.compareTo(b.seat));
        return list;
      });

  Future<String?> _eventTitle(String id) async {
    try {
      final s = await db.doc(FirestorePaths.event(id)).get();
      return Fx.strOrNull(s.data()?['title']);
    } catch (_) {
      return null; // not readable (draft / other organizer) → generic text
    }
  }

  // ───────────────────────── Verify ─────────────────────────

  /// Camera / pasted QR → verdict. Never throws for a bad ticket.
  Future<ScanVerdict> verify({
    required String raw,
    required VolunteerAssignment assignment,
    required UserModel me,
  }) async {
    if (!await _hasInternet()) return _offline();
    final crypto = _crypto;
    if (crypto == null) {
      throw const AppException(
        'config',
        'QR keys are missing. Run the app with env.json.',
      );
    }
    final decoded = crypto.decode(raw);
    final payload = decoded.payload;
    if (!decoded.isOk || payload == null) {
      return _reject(ScanLogic.decodeFailure(decoded.status), assignment, me);
    }
    if (payload.eventId != assignment.eventId) {
      return _reject(
        ScanOutcome.wrongEvent,
        assignment,
        me,
        note: ScanLogic.wrongEventNote(await _eventTitle(payload.eventId)),
      );
    }
    return _admit(payload.ticketId, assignment, me);
  }

  /// Manual Entry → the same pipeline from step 3.
  Future<ScanVerdict> verifyTicket({
    required String ticketId,
    required VolunteerAssignment assignment,
    required UserModel me,
  }) async {
    if (!await _hasInternet()) return _offline();
    return _admit(ticketId, assignment, me);
  }

  ScanVerdict _offline() => ScanVerdict(ScanOutcome.offline, at: _clock());

  Map<String, dynamic> _log(
    ScanOutcome outcome,
    VolunteerAssignment a,
    UserModel me, {
    TicketModel? ticket,
    String? note,
  }) => {
    'eventId': a.eventId,
    'organizerId': a.organizerId,
    'ticketId': ticket?.ticketId,
    'ticketCode': ticket == null ? null : ScanLogic.ticketCode(ticket),
    'volunteerId': me.uid,
    'volunteerName': me.name,
    'gate': a.gate,
    'result': outcome.result?.value,
    'holderName': ticket?.holderName,
    'tierName': ticket?.tierName,
    'note': note,
    'walkIn': outcome.isValid && (ticket?.walkIn ?? false),
    'at': FieldValue.serverTimestamp(),
  };

  /// Step 3 — one transaction: read the ticket, admit it only if active.
  Future<ScanVerdict> _admit(
    String ticketId,
    VolunteerAssignment a,
    UserModel me, {
    bool countUser = true,
  }) async {
    final TicketModel? ticket;
    final ScanOutcome outcome;
    try {
      (outcome, ticket) = await db.runTransaction((tx) async {
        final snap = await tx.get(_ticket(ticketId));
        final data = snap.data();
        final t = data == null ? null : TicketModel.fromMap(data, snap.id);
        final o = ScanLogic.decide(t, a.eventId);
        if (o != ScanOutcome.valid || t == null) return (o, t);
        tx
          ..update(_ticket(ticketId), {
            'status': TicketStatus.used.value,
            'usedAt': FieldValue.serverTimestamp(),
            'usedBy': me.uid,
            'usedGate': a.gate,
          })
          ..set(_scans.doc(ticketId), _log(o, a, me, ticket: t))
          ..update(db.doc('${FirestorePaths.volunteerAssignments}/${a.id}'), {
            'scanCount': FieldValue.increment(1),
            'lastTicketId': ticketId,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          ..set(
            db.doc(FirestorePaths.eventLiveStats(a.eventId)),
            {
              'scanned': FieldValue.increment(1),
              'valid': FieldValue.increment(1),
              'gateCounts': {a.gate: FieldValue.increment(1)},
              'hourly': {ScanLogic.hourKey(_clock()): FieldValue.increment(1)},
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          )
          ..update(db.doc(FirestorePaths.event(a.eventId)), {
            'counters.scanned': FieldValue.increment(1),
          });
        final owner = t.userId;
        if (countUser && owner != null) {
          tx.update(db.doc(FirestorePaths.user(owner)), {
            'eventsAttended': FieldValue.increment(1),
            'lastAttendedTicket': ticketId,
          });
        }
        return (o, t);
      });
    } on FirebaseException catch (e) {
      // The holder deleted their account → admit without their counter.
      if (e.code == 'not-found' && countUser) {
        return _admit(ticketId, a, me, countUser: false);
      }
      return _failed(e);
    } catch (e, st) {
      return _failed(e, st);
    }
    return switch (outcome) {
      ScanOutcome.valid => ScanVerdict(outcome, at: _clock(), ticket: ticket),
      ScanOutcome.alreadyScanned => _reject(
        outcome,
        a,
        me,
        ticket: ticket,
        note: ticket == null ? null : ScanLogic.usedNote(ticket),
      ),
      _ => _reject(outcome, a, me, ticket: ticket),
    };
  }

  /// Network trouble → OFFLINE (nothing written); anything else → error.
  ScanVerdict _failed(Object e, [StackTrace? st]) {
    final err = ErrorMapper.map(e, st);
    if (_networkCodes.contains(err.code)) return _offline();
    throw err;
  }

  /// Step 4 — rejected scans: log + `stats/live` in one batch.
  Future<ScanVerdict> _reject(
    ScanOutcome outcome,
    VolunteerAssignment a,
    UserModel me, {
    TicketModel? ticket,
    String? note,
  }) async {
    final batch = db.batch()
      ..set(_scans.doc(), _log(outcome, a, me, ticket: ticket, note: note))
      ..set(db.doc(FirestorePaths.eventLiveStats(a.eventId)), {
        'scanned': FieldValue.increment(1),
        'rejected': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    try {
      await batch.commit();
    } catch (e, st) {
      // The verdict still shows; only the history line is lost.
      ErrorMapper.map(e, st);
    }
    return ScanVerdict(outcome, at: _clock(), ticket: ticket, note: note);
  }
}
