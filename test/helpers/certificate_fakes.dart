import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/certificate_repository.dart';
import 'package:unievent_360/data/services/certificate_pdf_service.dart';
import 'package:unievent_360/features/certificates/logic/certificate_logic.dart';

import 'event_fakes.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration certShift = testShiftFrom(DateTime.utc(2026, 10, 25));

import 'user_admin_fakes.dart';

/// "Now" of the certificate tests: 25 Oct 2026, 12:00 UTC (+ [testShift]).
final DateTime certNow = DateTime.utc(2026, 10, 25, 12).add(certShift);

/// The student who attended ('stu', Ahmer Ali).
final certStudent = testUser(
  'stu',
  UserRole.student,
  name: 'Ahmer Ali',
  roll: 'S23BINFT1M01017',
);

/// Event of 'org' (Department of IT) that ended [daysAgo] days before
/// [certNow] (negative = still to come).
EventModel certEvent(
  String id, {
  String title = 'AI for Everyone',
  int daysAgo = 3,
  EventStatus status = EventStatus.completed,
}) {
  final end = certNow.subtract(Duration(days: daysAgo));
  return testEvent(
    id,
    title: title,
    status: status,
    start: end.subtract(const Duration(hours: 3)),
    end: end,
  ).copyWith(level: EventLevel.department, departmentCode: 'IT');
}

TicketModel certTicket(
  String id,
  EventModel e, {
  String uid = 'stu',
  int seat = 1,
  TicketStatus status = TicketStatus.used,
  String holder = 'Ahmer Ali',
}) => TicketModel(
  ticketId: id,
  bookingId: 'b-$id',
  bookingCode: 'UE-1234',
  eventId: e.id,
  eventTitle: e.title,
  eventStartAt: e.startAt,
  userId: uid,
  organizerId: e.organizerId,
  holderName: holder,
  tierId: 'general',
  tierName: 'General',
  seat: seat,
  status: status,
  createdAt: certNow.subtract(const Duration(days: 30)),
);

Future<FakeFirebaseFirestore> seedCertificates({
  List<EventModel> events = const [],
  List<TicketModel> tickets = const [],
}) async {
  final db = FakeFirebaseFirestore();
  await seedUsers(db, [certStudent]);
  for (final e in events) {
    await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  }
  for (final t in tickets) {
    await db.doc(FirestorePaths.ticket(t.ticketId)).set(t.toMap());
  }
  return db;
}

CertificateRepository certRepo(FakeFirebaseFirestore db) =>
    CertificateRepository(firestore: db);

/// Records builds/saves instead of drawing a real PDF.
class FakeCertificatePdf implements CertificatePdfService {
  FakeCertificatePdf({this.fail = false});

  bool fail;
  final List<String> built = [];
  final List<String> saved = [];

  @override
  Future<Uint8List> build(CertificateModel c) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (fail) throw StateError('no fonts');
    built.add(c.code);
    return Uint8List.fromList([37, 80, 68, 70]);
  }

  @override
  Future<void> save(Uint8List bytes, CertificateModel c) async {
    saved.add(c.code);
  }
}
