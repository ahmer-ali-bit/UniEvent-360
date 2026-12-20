import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';

import 'discovery_fakes.dart';

/// Organizer 'org' (owner of [teamEvent]).
final organizer = student(
  uid: 'org',
).copyWith(name: 'CS Society', role: UserRole.organizer);

/// Approved event of 'org', Nov 5 10 AM – 6 PM (PKT).
EventModel teamEvent({String id = 'ev', DateTime? start, DateTime? end}) =>
    disco(
      id,
      title: 'TechFest 26',
      start: start ?? nov(5, 10),
      end: end ?? nov(5, 18),
    ).copyWith(organizerId: 'org');

/// An IUB student [uid] with [name] + roll.
UserModel iubStudent(String uid, String name, String roll) =>
    student(uid: uid).copyWith(name: name, rollNumber: roll);

VolunteerAssignment assignment({
  String eventId = 'ev',
  String uid = 'vol',
  String name = 'Zainab Fatima',
  String roll = 'S23BINFT1M01099',
  String gate = 'Gate 1',
  DateTime? start,
  DateTime? end,
}) => VolunteerAssignment(
  id: '${eventId}_$uid',
  eventId: eventId,
  eventTitle: 'TechFest 26',
  eventStartAt: start ?? nov(5, 10),
  eventEndAt: end ?? nov(5, 18),
  organizerId: 'org',
  volunteerId: uid,
  volunteerName: name,
  rollNumber: roll,
  gate: gate,
  createdAt: nov(1),
);

DutyLog dutyLog(String id, DateTime checkIn, [DateTime? checkOut]) => DutyLog(
  id: id,
  volunteerId: 'vol',
  eventId: 'ev',
  organizerId: 'org',
  gate: 'Gate 1',
  checkInAt: checkIn,
  checkOutAt: checkOut,
  durationMinutes: checkOut?.difference(checkIn).inMinutes,
);

/// Event + organizer + a student 'stu' + volunteer 'vol' (on the team at
/// Gate 1, on duty since [checkIn], 3 scans: 2 valid, at [scans] or
/// Nov 5 11 AM / 12 PM / 1 PM).
Future<FakeFirebaseFirestore> seedTeam({
  EventModel? event,
  DateTime? checkIn,
  List<DateTime>? scans,
}) async {
  final db = FakeFirebaseFirestore();
  final e = event ?? teamEvent();
  await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  await db.doc(FirestorePaths.user('org')).set(organizer.toMap());
  await db
      .doc(FirestorePaths.user('stu'))
      .set(iubStudent('stu', 'Musa Abbas', 'S23BINFT1M01017').toMap());
  await db
      .doc(FirestorePaths.user('vol'))
      .set(
        iubStudent(
          'vol',
          'Zainab Fatima',
          'S23BINFT1M01099',
        ).copyWith(role: UserRole.volunteer).toMap(),
      );
  final a = assignment(eventId: e.id, start: e.startAt, end: e.endAt);
  await db.doc('${FirestorePaths.volunteerAssignments}/${a.id}').set(a.toMap());
  await db
      .collection(FirestorePaths.dutyLogs)
      .doc('d1')
      .set(dutyLog('d1', checkIn ?? nov(5, 14)).toMap());
  for (final (i, r) in ['valid', 'valid', 'fake'].indexed) {
    await db.collection(FirestorePaths.scans).doc('s$i').set({
      'eventId': e.id,
      'organizerId': 'org',
      'volunteerId': 'vol',
      'volunteerName': 'Zainab Fatima',
      'gate': 'Gate 1',
      'result': r,
      'at': Timestamp.fromDate(scans?[i] ?? nov(5, 11 + i)),
    });
  }
  return db;
}
