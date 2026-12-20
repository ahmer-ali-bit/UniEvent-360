import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';

import 'booking_fakes.dart';
import 'discovery_fakes.dart';

/// Confirmed sandbox order of 'stu' (2 × General, Rs. 500 each).
BookingModel walletBooking({
  int total = 1000,
  PaymentMode mode = PaymentMode.sandbox,
}) => paidBooking(
  status: BookingStatus.confirmed,
  total: total,
).copyWith(paymentMode: mode);

TicketModel ticketOf(
  BookingModel b,
  int seat, {
  TicketStatus status = TicketStatus.active,
  DateTime? start,
  DateTime? usedAt,
  String? usedGate,
}) => TicketModel(
  ticketId: '${b.orderId}_$seat',
  bookingId: b.id,
  bookingCode: b.bookingCode,
  eventId: b.eventId,
  eventTitle: b.eventTitle,
  eventStartAt: start ?? b.eventStartAt,
  venueName: b.venueName,
  userId: b.userId,
  organizerId: b.organizerId,
  holderName: b.holderName,
  tierId: b.tierId,
  tierName: b.tierName,
  price: b.unitPrice,
  seat: seat,
  status: status,
  usedAt: usedAt,
  usedGate: usedGate,
  createdAt: discoNow,
);

/// Event (refunds on) + inventory (2 sold) + booking + its 2 tickets.
Future<FakeFirebaseFirestore> seedWallet({
  EventModel? event,
  BookingModel? booking,
  List<TicketStatus> seats = const [TicketStatus.active, TicketStatus.active],
}) async {
  final e = event ?? bookableEvent().copyWith(refundAllowed: true);
  final b = booking ?? walletBooking();
  final db = await seedBookingDb(event: e, sold: {b.tierId: seats.length});
  await db.doc(FirestorePaths.event(e.id)).update({
    'counters.bookings': seats.length,
  });
  await db.doc(FirestorePaths.booking(b.id)).set(b.toMap());
  for (final (i, s) in seats.indexed) {
    final t = ticketOf(b, i + 1, status: s);
    await db.doc(FirestorePaths.ticket(t.ticketId)).set(t.toMap());
  }
  return db;
}
