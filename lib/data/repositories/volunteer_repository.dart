import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/date_utils.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../../features/users/logic/user_admin_logic.dart';
import '../../features/volunteers/logic/volunteer_logic.dart';
import '../models/audit_log_model.dart';
import '../models/event_model.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import '../models/volunteer_models.dart';
import 'audit_repository.dart';
import 'base_repository.dart';
import 'notification_repository.dart';

/// M21 — the organizer's volunteer team: search students, make them
/// volunteers, assign / move / remove gates, and read each volunteer's
/// duty log + scan figures. Every change is ONE batch checked by
/// `firestore.rules` (role + assignment + audit + notification).
class VolunteerRepository extends BaseRepository {
  VolunteerRepository({
    super.firestore,
    NotificationRepository? notifications,
    AuditRepository? audit,
    DateTime Function()? clock,
  }) : _notifications =
           notifications ?? NotificationRepository(firestore: firestore),
       _audit = audit ?? AuditRepository(firestore: firestore),
       _clock = clock ?? DateTime.now;

  final NotificationRepository _notifications;
  final AuditRepository _audit;
  final DateTime Function() _clock;

  static const int _teamLimit = 200;
  static const int _logLimit = 20;

  CollectionReference<Map<String, dynamic>> get _assignments =>
      db.collection(FirestorePaths.volunteerAssignments);

  DocumentReference<Map<String, dynamic>> _assignment(String id) =>
      _assignments.doc(id);

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      db.doc(FirestorePaths.user(uid));

  static AppException _fail(String message) =>
      AppException('validation', message);

  static AuditActor _actor(UserModel u) =>
      AuditActor(uid: u.uid, name: u.name, role: u.role);

  // ───────────────────────── Read ─────────────────────────

  Future<EventModel?> fetchEvent(String id) => safeCall(() async {
    final s = await db.doc(FirestorePaths.event(id)).get();
    final data = s.data();
    return data == null ? null : EventModel.fromMap(data, s.id);
  });

  /// Active team of [e] (equality only → no composite index).
  Future<List<VolunteerAssignment>> fetchTeam(EventModel e) =>
      safeCall(() async {
        final s = await _assignments
            .where('eventId', isEqualTo: e.id)
            .where('isActive', isEqualTo: true)
            .limit(_teamLimit)
            .get();
        return [
          for (final d in s.docs) VolunteerAssignment.fromMap(d.data(), d.id),
        ];
      });

  Future<VolunteerAssignment?> fetchAssignment(String id) => safeCall(() async {
    final s = await _assignment(id).get();
    final data = s.data();
    return data == null ? null : VolunteerAssignment.fromMap(data, s.id);
  });

  Future<UserModel?> fetchUser(String uid) => safeCall(() async {
    final s = await _user(uid).get();
    final data = s.data();
    return data == null ? null : UserModel.fromMap(data, s.id);
  });

  /// Live duties of one volunteer (any event, any organizer).
  Future<List<VolunteerAssignment>> activeAssignmentsOf(String uid) =>
      safeCall(() async {
        final s = await _assignments
            .where('volunteerId', isEqualTo: uid)
            .where('isActive', isEqualTo: true)
            .limit(_teamLimit)
            .get();
        return [
          for (final d in s.docs) VolunteerAssignment.fromMap(d.data(), d.id),
        ];
      });

  /// Volunteers of [e] checked in right now (open `dutyLogs`).
  Future<Set<String>> onDuty(EventModel e) => safeCall(() async {
    final s = await db
        .collection(FirestorePaths.dutyLogs)
        .where('eventId', isEqualTo: e.id)
        .where('organizerId', isEqualTo: e.organizerId)
        .where('checkOutAt', isNull: true)
        .limit(_teamLimit)
        .get();
    return {
      for (final d in s.docs) DutyLog.fromMap(d.data(), d.id).volunteerId,
    };
  });

  Query<Map<String, dynamic>> _scans(
    String eventId,
    String organizerId,
    String volunteerId,
  ) => db
      .collection(FirestorePaths.scans)
      .where('eventId', isEqualTo: eventId)
      .where('volunteerId', isEqualTo: volunteerId)
      .where('organizerId', isEqualTo: organizerId);

  /// Scans per volunteer since the start of today (PKT) — `count()`.
  /// Index: `scans (eventId, volunteerId, organizerId, at)`.
  Future<Map<String, int>> scansToday(
    EventModel e,
    Iterable<String> volunteerIds,
  ) => safeCall(() async {
    final since = Fx.ts(DateUtilsX.startOfDayPkt(_clock()));
    final ids = volunteerIds.toList(growable: false);
    final counts = await Future.wait([
      for (final id in ids)
        count(
          _scans(
            e.id,
            e.organizerId,
            id,
          ).where('at', isGreaterThanOrEqualTo: since),
        ),
    ]);
    return {for (final (i, id) in ids.indexed) id: counts[i]};
  });

  /// Total + valid scans of one volunteer for the event (2 `count()`).
  Future<ScanStats> scanStats(VolunteerAssignment a) => safeCall(() async {
    final q = _scans(a.eventId, a.organizerId, a.volunteerId);
    final r = await Future.wait([
      count(q),
      count(q.where('result', isEqualTo: ScanResult.valid.value)),
    ]);
    return ScanStats(total: r[0], valid: r[1]);
  });

  /// Scan times of today for the hourly chart (max 500 docs).
  Future<List<DateTime>> scanTimesToday(VolunteerAssignment a) =>
      safeCall(() async {
        final since = Fx.ts(DateUtilsX.startOfDayPkt(_clock()));
        final s = await _scans(a.eventId, a.organizerId, a.volunteerId)
            .where('at', isGreaterThanOrEqualTo: since)
            .orderBy('at')
            .limit(VolunteerLogic.chartScanLimit)
            .get();
        return [for (final d in s.docs) Fx.date(d.data()['at'])];
      });

  /// Newest sessions first.
  /// Index: `dutyLogs (eventId, volunteerId, organizerId, checkInAt DESC)`.
  Future<List<DutyLog>> dutyLogs(VolunteerAssignment a) => safeCall(() async {
    final s = await db
        .collection(FirestorePaths.dutyLogs)
        .where('eventId', isEqualTo: a.eventId)
        .where('volunteerId', isEqualTo: a.volunteerId)
        .where('organizerId', isEqualTo: a.organizerId)
        .orderBy('checkInAt', descending: true)
        .limit(_logLimit)
        .get();
    return [for (final d in s.docs) DutyLog.fromMap(d.data(), d.id)];
  });

  /// Students / volunteers by name prefix, email or roll number.
  Future<List<UserModel>> searchUsers(String raw) => safeCall(() async {
    final s = UserSearch.parse(raw);
    final users = db.collection(FirestorePaths.users);
    final Query<Map<String, dynamic>> q = switch (s.kind) {
      UserSearchKind.none => throw _fail('Type a name or roll number.'),
      UserSearchKind.name =>
        users
            .where('searchName', isGreaterThanOrEqualTo: s.value)
            .where('searchName', isLessThan: '${s.value}\uf8ff')
            .orderBy('searchName'),
      UserSearchKind.email => users.where('email', isEqualTo: s.value),
      UserSearchKind.roll => users.where('rollNumber', isEqualTo: s.value),
    };
    final snap = await q.limit(VolunteerLogic.searchLimit).get();
    return [
      for (final d in snap.docs)
        if (UserModel.fromMap(d.data(), d.id) case final u
            when u.role == UserRole.student || u.role == UserRole.volunteer)
          u,
    ];
  });

  // ───────────────────────── Write ─────────────────────────

  Map<String, dynamic> _fields(EventModel e, String gate, UserModel actor) => {
    'eventId': e.id,
    'eventTitle': e.title,
    'eventStartAt': Fx.ts(e.startAt),
    'eventEndAt': Fx.ts(e.endAt),
    'venueName': e.venueName,
    'venueLat': e.venueLat,
    'venueLng': e.venueLng,
    'organizerId': e.organizerId,
    'gate': gate,
    'assignedBy': actor.uid,
    'isActive': true,
    'updatedAt': FieldValue.serverTimestamp(),
  };

  void _check(EventModel e, String gate) {
    final (ok, why) = VolunteerLogic.canManage(e, _clock());
    if (!ok) throw _fail(why ?? 'The team of this event can’t change.');
    if (!VolunteerLogic.isGate(gate)) throw _fail('Pick a gate first.');
  }

  /// Make Volunteer (student) or Assign to Event (volunteer) at [gate].
  Future<VolunteerAssignment> assign({
    required EventModel event,
    required UserModel actor,
    required UserModel volunteer,
    required String gate,
  }) => safeCall(() async {
    _check(event, gate);
    final id = VolunteerLogic.assignmentId(event.id, volunteer.uid);
    final reads = await Future.wait([
      _user(volunteer.uid).get(),
      _assignment(id).get(),
    ]);
    final userData = reads[0].data();
    if (userData == null) throw _fail('This account no longer exists.');
    final user = UserModel.fromMap(userData, volunteer.uid);
    final old = reads[1].data();
    final wasActive = old != null && Fx.boolean(old['isActive']);
    final kind = VolunteerLogic.candidate(user, {if (wasActive) user.uid});
    switch (kind) {
      case VolunteerCandidate.assigned:
        throw _fail('${user.name} is already on this team.');
      case VolunteerCandidate.notAllowed:
        throw _fail('Only active students can volunteer.');
      case VolunteerCandidate.makeVolunteer || VolunteerCandidate.assign:
        break;
    }
    final clash = VolunteerLogic.conflict(
      await activeAssignmentsOf(user.uid),
      event,
      _clock(),
    );
    if (clash != null) {
      throw _fail(
        "${user.name} is on duty for '${clash.eventTitle}' at the same time.",
      );
    }
    final promote = kind == VolunteerCandidate.makeVolunteer;
    final batch = db.batch();
    if (promote) {
      batch.update(_user(user.uid), {
        'role': UserRole.volunteer.value,
        'lastAssignment': id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToBatch(
        batch,
        actor: _actor(actor),
        action: AuditAction.roleChanged,
        targetType: 'user',
        targetId: user.uid,
        targetName: user.name,
        oldValue: UserRole.student.value,
        newValue: UserRole.volunteer.value,
        meta: {'eventId': event.id, 'gate': gate},
      );
    }
    batch.set(_assignment(id), {
      ..._fields(event, gate, actor),
      'volunteerId': user.uid,
      'volunteerName': user.name,
      'rollNumber': user.rollNumber ?? '',
      if (old == null) ...{
        'scanCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true));
    final note = NotificationFactory.volunteerAssigned(
      eventTitle: event.title,
      gate: gate,
    );
    _notifications.addToBatch(
      batch,
      userId: user.uid,
      title: note.title,
      body: note.body,
      type: note.type,
      category: note.category,
      route: note.route,
      createdBy: actor.uid,
      data: {'eventId': event.id, 'gate': gate},
    );
    await batch.commit();
    final now = _clock();
    return VolunteerAssignment(
      id: id,
      eventId: event.id,
      eventTitle: event.title,
      eventStartAt: event.startAt,
      eventEndAt: event.endAt,
      venueName: event.venueName,
      venueLat: event.venueLat,
      venueLng: event.venueLng,
      organizerId: event.organizerId,
      volunteerId: user.uid,
      volunteerName: user.name,
      rollNumber: user.rollNumber ?? '',
      gate: gate,
      assignedBy: actor.uid,
      scanCount: old == null ? 0 : Fx.integer(old['scanCount']),
      createdAt: old == null ? now : Fx.date(old['createdAt']),
    );
  });

  /// Moves a volunteer to another gate (+ tells them).
  Future<VolunteerAssignment> changeGate({
    required EventModel event,
    required UserModel actor,
    required VolunteerAssignment assignment,
    required String gate,
  }) => safeCall(() async {
    _check(event, gate);
    if (gate == assignment.gate) return assignment;
    final batch = db.batch()
      ..update(_assignment(assignment.id), _fields(event, gate, actor));
    final note = NotificationFactory.volunteerAssigned(
      eventTitle: event.title,
      gate: gate,
      moved: true,
    );
    _notifications.addToBatch(
      batch,
      userId: assignment.volunteerId,
      title: note.title,
      body: note.body,
      type: note.type,
      category: note.category,
      route: note.route,
      createdBy: actor.uid,
      data: {'eventId': event.id, 'gate': gate},
    );
    await batch.commit();
    return assignment.copyWith(gate: gate);
  });

  /// True when [a] is the volunteer's only live duty (→ may go back to
  /// Student).
  Future<bool> canRevert(VolunteerAssignment a) => safeCall(() async {
    final user = await fetchUser(a.volunteerId);
    if (user == null || user.role != UserRole.volunteer || !user.isActive) {
      return false;
    }
    return VolunteerLogic.canRevert(
      await activeAssignmentsOf(a.volunteerId),
      a.eventId,
      _clock(),
    );
  });

  /// Removes [a] from the event; [backToStudent] also reverts the role.
  Future<void> remove({
    required UserModel actor,
    required VolunteerAssignment a,
    required bool backToStudent,
  }) => safeCall(() async {
    final batch = db.batch()
      ..update(_assignment(a.id), {
        'isActive': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    if (backToStudent) {
      batch.update(_user(a.volunteerId), {
        'role': UserRole.student.value,
        'lastAssignment': a.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToBatch(
        batch,
        actor: _actor(actor),
        action: AuditAction.roleChanged,
        targetType: 'user',
        targetId: a.volunteerId,
        targetName: a.volunteerName,
        oldValue: UserRole.volunteer.value,
        newValue: UserRole.student.value,
        meta: {'eventId': a.eventId},
      );
    }
    final note = NotificationFactory.volunteerRemoved(
      eventTitle: a.eventTitle,
      backToStudent: backToStudent,
    );
    _notifications.addToBatch(
      batch,
      userId: a.volunteerId,
      title: note.title,
      body: note.body,
      type: note.type,
      category: note.category,
      route: note.route,
      createdBy: actor.uid,
      data: {'eventId': a.eventId},
    );
    await batch.commit();
  });

  /// In-app message to one volunteer.
  Future<void> sendMessage({
    required UserModel actor,
    required VolunteerAssignment a,
    required String text,
  }) => safeCall(() async {
    final error = VolunteerLogic.messageError(text);
    if (error != null) throw _fail(error);
    final note = NotificationFactory.organizerMessage(
      eventTitle: a.eventTitle,
      organizerName: actor.name,
      message: text.trim(),
    );
    await _notifications.create(
      userId: a.volunteerId,
      title: note.title,
      body: note.body,
      type: note.type,
      category: note.category,
      route: note.route,
      createdBy: actor.uid,
      data: {'eventId': a.eventId},
    );
  });
}
