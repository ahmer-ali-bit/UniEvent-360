import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';

import 'volunteer_fakes.dart';

/// [eventId] duty of [uid] at [gate] in Main Hall.
VolunteerAssignment gateDuty(
  String eventId, {
  String uid = 'vol',
  String gate = 'Gate 2',
  required DateTime start,
  required DateTime end,
}) => VolunteerAssignment.fromMap({
  ...assignment(
    eventId: eventId,
    uid: uid,
    gate: gate,
    start: start,
    end: end,
  ).toMap(),
  'venueName': 'Main Hall',
}, '${eventId}_$uid');

/// Scan doc fields: [minsAgo] before [now] at [gate].
Map<String, dynamic> liveScan(
  DateTime now,
  int minsAgo, {
  String gate = 'Gate 2',
  String result = 'valid',
  String holder = 'Ayesha Khan',
  bool walkIn = false,
  String eventId = 'ev',
}) => {
  'eventId': eventId,
  'organizerId': 'org',
  'volunteerId': 'vol',
  'volunteerName': 'Zainab Fatima',
  'gate': gate,
  'result': result,
  'holderName': result == 'fake' ? null : holder,
  'tierName': 'General',
  'ticketCode': 'UE2510254789-$minsAgo',
  'walkIn': walkIn,
  'at': Timestamp.fromDate(now.subtract(Duration(minutes: minsAgo))),
};

/// Live 'ev' (1 h ago → +3 h) and ended 'old' (−2 days); 'vol' works
/// Gate 2 of both, teammate 'vol2' works Gate 1 of 'ev'.
/// `ev`: stats valid 5 (Gate 1: 2, Gate 2: 2, Gate 3: 1), rejected 1,
/// walk-ins 1; tickets sold 8 + 2 = 10; scans s0…s{n-1} (s0 newest,
/// one minute apart, every 3rd at Gate 1, s5 fake, s1 a walk-in).
Future<FakeFirebaseFirestore> seedAttendance(
  DateTime now, {
  int scans = 6,
}) async {
  final db = FakeFirebaseFirestore();
  final live = gateDuty(
    'ev',
    start: now.subtract(const Duration(hours: 1)),
    end: now.add(const Duration(hours: 3)),
  );
  final old = gateDuty(
    'old',
    start: now.subtract(const Duration(days: 2)),
    end: now.subtract(const Duration(days: 2)).add(const Duration(hours: 4)),
  );
  final mate = gateDuty(
    'ev',
    uid: 'vol2',
    gate: 'Gate 1',
    start: live.eventStartAt,
    end: live.eventEndAt,
  );
  for (final a in [live, old, mate]) {
    await db
        .doc('${FirestorePaths.volunteerAssignments}/${a.id}')
        .set(a.toMap());
  }
  await db.doc(FirestorePaths.eventLiveStats('ev')).set({
    'scanned': 6,
    'valid': 5,
    'rejected': 1,
    'walkIns': 1,
    'gateCounts': {'Gate 1': 2, 'Gate 2': 2, 'Gate 3': 1},
    'hourly': <String, int>{},
  });
  await db.doc(FirestorePaths.inventoryTier('ev', 'general')).set({
    'tierId': 'general',
    'name': 'General',
    'capacity': 50,
    'sold': 8,
  });
  await db.doc(FirestorePaths.inventoryTier('ev', 'vip')).set({
    'tierId': 'vip',
    'name': 'VIP',
    'capacity': 10,
    'sold': 2,
  });
  for (var i = 0; i < scans; i++) {
    await db
        .collection(FirestorePaths.scans)
        .doc('s$i')
        .set(
          liveScan(
            now,
            i,
            gate: i % 3 == 0 ? 'Gate 1' : 'Gate 2',
            result: i == 5 ? 'fake' : 'valid',
            holder: 'Holder $i',
            walkIn: i == 1,
          ),
        );
  }
  return db;
}
