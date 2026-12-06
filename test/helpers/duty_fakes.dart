import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';
import 'package:unievent_360/data/services/location_service.dart';

import 'scan_fakes.dart';
import 'volunteer_fakes.dart';

/// IUB Baghdad campus pin of every duty event.
const dutyVenue = (29.379, 71.7647);

/// GPS stand-in: returns [at] or throws [error].
class FakeLocation extends LocationService {
  const FakeLocation({this.at = dutyVenue, this.error});

  final (double, double) at;
  final AppException? error;

  @override
  Future<(double, double)> currentLatLng() async {
    if (error case final e?) throw e;
    return at;
  }
}

/// [e] as a duty of 'vol' at Gate 1 (venue pin from the event).
VolunteerAssignment dutyOf(EventModel e, {String openLogId = ''}) =>
    VolunteerAssignment.fromMap({
      ...assignment(eventId: e.id, start: e.startAt, end: e.endAt).toMap(),
      'eventTitle': e.title,
      'venueName': e.venueName,
      'venueLat': e.venueLat,
      'venueLng': e.venueLng,
      'openLogId': openLogId,
    }, '${e.id}_vol');

/// Live 'ev' (1 h ago → +3 h), upcoming 'up' (+1 day), ended 'old'
/// (−2 days). Volunteer 'vol' has all three duties and 2 scans today.
/// [open] = an open log 'd1' of 'ev' (checked in [openedAgo] ago).
Future<FakeFirebaseFirestore> seedDuty(
  DateTime now, {
  bool open = false,
  Duration openedAgo = const Duration(minutes: 40),
}) async {
  final db = FakeFirebaseFirestore();
  final events = [
    teamEvent(
      start: now.subtract(const Duration(hours: 1)),
      end: now.add(const Duration(hours: 3)),
    ),
    teamEvent(
      id: 'up',
      start: now.add(const Duration(days: 1)),
      end: now.add(const Duration(days: 1, hours: 4)),
    ).copyWith(title: 'Spring Gala'),
    teamEvent(
      id: 'old',
      start: now.subtract(const Duration(days: 2, hours: 4)),
      end: now.subtract(const Duration(days: 2)),
    ).copyWith(title: 'Sports Day'),
  ];
  await db.doc(FirestorePaths.user('vol')).set(volunteer.toMap());
  for (final e in events) {
    await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
    final a = dutyOf(e, openLogId: open && e.id == 'ev' ? 'd1' : '');
    await db.doc('${FirestorePaths.volunteerAssignments}/${a.id}').set({
      ...a.toMap(),
      'openLogId': a.openLogId,
    });
  }
  if (open) {
    await db
        .collection(FirestorePaths.dutyLogs)
        .doc('d1')
        .set(
          DutyLog(
            id: 'd1',
            volunteerId: 'vol',
            eventId: 'ev',
            organizerId: 'org',
            gate: 'Gate 1',
            checkInAt: now.subtract(openedAgo),
            locationVerified: true,
            distanceMeters: 40,
          ).toMap(),
        );
  }
  for (var i = 0; i < 2; i++) {
    await db.collection(FirestorePaths.scans).add({
      'eventId': 'ev',
      'organizerId': 'org',
      'volunteerId': 'vol',
      'result': 'valid',
      'at': Timestamp.fromDate(now.subtract(Duration(minutes: 5 + i))),
    });
  }
  return db;
}
