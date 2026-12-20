import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/services/qr_crypto_service.dart';

import 'discovery_fakes.dart';
import 'volunteer_fakes.dart';

/// QR keys of the scanner tests.
final testQr = QrCryptoService(
  aesKey: '0123456789abcdef0123456789abcdef',
  hmacKey: 'k',
);

/// Volunteer 'vol' (on [teamEvent]'s team at Gate 1).
final UserModel volunteer = iubStudent(
  'vol',
  'Zainab Fatima',
  'S23BINFT1M01099',
).copyWith(role: UserRole.volunteer);

/// Seat [seat] of booking UE2510254789 (holder 'stu') for event [eventId].
TicketModel gateTicket(
  int seat, {
  String eventId = 'ev',
  TicketStatus status = TicketStatus.active,
  String? userId = 'stu',
  DateTime? usedAt,
  String? usedGate,
}) => TicketModel(
  ticketId: 'order1_$seat',
  bookingId: 'ai_stu',
  bookingCode: 'UE2510254789',
  eventId: eventId,
  eventTitle: 'TechFest 26',
  eventStartAt: nov(5, 10),
  venueName: 'Main Hall',
  userId: userId,
  organizerId: 'org',
  holderName: 'Musa Abbas',
  tierId: 'general',
  tierName: 'General',
  price: 500,
  seat: seat,
  status: status,
  usedAt: usedAt,
  usedGate: usedGate,
  createdAt: nov(1),
);

/// Event running from 1 h ago to 3 h from now (real clock).
EventModel liveEvent() => teamEvent(
  start: DateTime.now().subtract(const Duration(hours: 1)),
  end: DateTime.now().add(const Duration(hours: 3)),
);

/// [seedTeam] (scans at [scans]) + `stats/live` + tickets: order1_1
/// active, order1_2 used at Gate 2, order1_3 refunded.
Future<FakeFirebaseFirestore> seedGate({
  EventModel? event,
  List<DateTime>? scans,
}) async {
  final e = event ?? teamEvent();
  final db = await seedTeam(event: e, scans: scans);
  await db.doc(FirestorePaths.eventLiveStats(e.id)).set({
    'scanned': 0,
    'valid': 0,
    'rejected': 0,
    'gateCounts': <String, int>{},
    'hourly': <String, int>{},
  });
  for (final t in [
    gateTicket(1),
    gateTicket(
      2,
      status: TicketStatus.used,
      usedAt: nov(5, 11),
      usedGate: 'Gate 2',
    ),
    gateTicket(3, status: TicketStatus.refunded),
  ]) {
    await db.doc(FirestorePaths.ticket(t.ticketId)).set(t.toMap());
  }
  return db;
}
