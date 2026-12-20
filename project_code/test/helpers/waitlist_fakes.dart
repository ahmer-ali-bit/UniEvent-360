import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';

import 'discovery_fakes.dart';

/// A queue place of [uid] for event 'ai' (joined [ago] before discoNow).
/// [offerLeft]: makes it `offered` with that much time left (10 min window).
WaitlistEntry waitEntry({
  String uid = 'stu',
  String eventId = 'ai',
  String tierId = 'general',
  int quantity = 1,
  WaitlistStatus status = WaitlistStatus.waiting,
  Duration ago = const Duration(hours: 1),
  Duration? offerLeft,
}) {
  final end = offerLeft == null ? null : discoNow.add(offerLeft);
  return WaitlistEntry(
    uid: uid,
    eventId: eventId,
    tierId: tierId,
    tierName: tierId == 'vip' ? 'VIP' : 'General',
    quantity: quantity,
    status: offerLeft == null ? status : WaitlistStatus.offered,
    joinedAt: discoNow.subtract(ago),
    offeredAt: end?.subtract(const Duration(minutes: 10)),
    offerExpiresAt: end,
  );
}

Timestamp? _ts(DateTime? d) => d == null ? null : Timestamp.fromDate(d);

Future<void> seedEntry(FakeFirebaseFirestore db, WaitlistEntry e) =>
    db.doc(FirestorePaths.waitlistEntry(e.eventId, e.uid)).set({
      'uid': e.uid,
      'eventId': e.eventId,
      'tierId': e.tierId,
      'tierName': e.tierName,
      'quantity': e.quantity,
      'status': e.status.value,
      'joinedAt': Timestamp.fromDate(e.joinedAt),
      'offeredAt': _ts(e.offeredAt),
      'offerExpiresAt': _ts(e.offerExpiresAt),
    });

/// Sets `heldForWaitlist` of a tier (seats already offered).
Future<void> holdSeats(
  FakeFirebaseFirestore db,
  int held, {
  String tierId = 'general',
}) => db.doc(FirestorePaths.inventoryTier('ai', tierId)).update({
  'heldForWaitlist': held,
});
