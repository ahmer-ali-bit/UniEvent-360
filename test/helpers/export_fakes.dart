import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/export_models.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/report_export_repository.dart';
import 'package:unievent_360/data/services/report_export_service.dart';
import 'package:unievent_360/features/reports/logic/export_logic.dart';

import 'report_fakes.dart';
import 'user_admin_fakes.dart';
import 'test_clock.dart';

/// 1 – 25 Oct 2026 (PKT days).
final ExportWindow octWindow = ExportWindow(
  shiftPkt(10, 1),
  shiftPkt(10, 26),
);

final UserModel exportSuper = testUser(
  'sa',
  UserRole.superAdmin,
  name: 'Super Ahmer',
);

ExportQuery exportQuery(
  ExportType type, {
  ExportWindow? window,
  ExportFilters filters = const ExportFilters(),
  ExportFormat format = ExportFormat.pdf,
  String viewer = 'sa',
}) => ExportQuery(
  type: type,
  window: window ?? octWindow,
  format: format,
  filters: filters,
  viewer: viewer,
);

/// [reportEvent] with a department and category.
EventModel exportEvent(
  String id, {
  required DateTime start,
  String title = 'AI Innovation Summit',
  String? dept = 'IT',
  String category = 'workshop',
  String organizerId = 'org',
  EventStatus status = EventStatus.completed,
  int bookings = 0,
  int scanned = 0,
}) => reportEvent(
  id,
  title: title,
  start: start,
  organizerId: organizerId,
  status: status,
  bookings: bookings,
  scanned: scanned,
).copyWith(departmentCode: dept, category: category);

Map<String, dynamic> exportBookingMap({
  required String eventId,
  required DateTime created,
  String organizerId = 'org',
  BookingStatus status = BookingStatus.confirmed,
  PaymentMode mode = PaymentMode.live,
  PaymentMethod method = PaymentMethod.jazzcash,
  int total = 600,
  int refund = 0,
}) => {
  ...reportBooking(
    eventId: eventId,
    created: created,
    organizerId: organizerId,
    status: status,
    mode: mode,
    total: total,
    refund: refund,
  ),
  'paymentMethod': method.value,
};

BookingModel exportBooking(
  String id, {
  required String eventId,
  required DateTime created,
  PaymentMode mode = PaymentMode.live,
  PaymentMethod method = PaymentMethod.jazzcash,
  int total = 600,
  int refund = 0,
}) => BookingModel.fromMap(
  exportBookingMap(
    eventId: eventId,
    created: created,
    mode: mode,
    method: method,
    total: total,
    refund: refund,
  ),
  id,
);

VolunteerAssignment exportDuty(
  String eventId,
  String uid, {
  required String name,
  int scans = 0,
  String gate = 'Gate 1',
}) => VolunteerAssignment(
  id: '${eventId}_$uid',
  eventId: eventId,
  eventTitle: 'Event $eventId',
  eventStartAt: pkt(10, 20, 10),
  eventEndAt: pkt(10, 20, 14),
  organizerId: 'org',
  volunteerId: uid,
  volunteerName: name,
  rollNumber: 'S23BINFT1M0100${uid.length}',
  gate: gate,
  scanCount: scans,
  createdAt: pkt(10, 1),
);

Map<String, dynamic> exportLogMap(
  String actorId,
  AuditAction action,
  DateTime at, {
  String target = 'Ali Raza',
}) => {
  'actorId': actorId,
  'actorName': 'Actor $actorId',
  'actorRole': UserRole.admin.value,
  'action': action.value,
  'targetType': 'user',
  'targetId': 'u1',
  'targetName': target,
  'targetNameLower': target.toLowerCase(),
  'createdAt': Timestamp.fromDate(at),
};

ReportExportRepository exportRepo(FakeFirebaseFirestore db) =>
    ReportExportRepository(
      firestore: db,
      audit: AuditRepository(firestore: db),
    );

/// October data:
/// - Events: `ai` (IT, workshop, 20 Oct, 10 booked / 8 scanned), `art`
///   (CS, cultural, 22 Oct, organizer `org2`), a draft, `sep` (30 Sep).
/// - Bookings: live 1,000 + cash 400 + sandbox 600 on `ai`, live 700 on
///   `art` (refund 200), a pending one, one in September on `sep`.
/// - Organizers `org` + `org2` are managed by `sa` (#11).
/// - Daily stats 18 + 20 Oct; 3 new users; 2 duties; 2 audit logs.
Future<FakeFirebaseFirestore> seedExport() async {
  final db = FakeFirebaseFirestore();
  final events = [
    exportEvent('ai', start: pkt(10, 20, 10), bookings: 10, scanned: 8),
    exportEvent(
      'art',
      title: 'Art Gala',
      start: pkt(10, 22, 18),
      dept: 'CS',
      category: 'cultural',
      organizerId: 'org2',
    ),
    exportEvent('draft', start: pkt(10, 23), status: EventStatus.draft),
    exportEvent('sep', title: 'September Meetup', start: pkt(9, 30)),
  ];
  for (final e in events) {
    await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  }
  final bookings = {
    'b1': exportBookingMap(eventId: 'ai', created: pkt(10, 18), total: 1000),
    'b2': exportBookingMap(
      eventId: 'ai',
      created: pkt(10, 19),
      mode: PaymentMode.offline,
      method: PaymentMethod.cash,
      total: 400,
    ),
    'b3': exportBookingMap(
      eventId: 'ai',
      created: pkt(10, 19),
      mode: PaymentMode.sandbox,
      method: PaymentMethod.sandbox,
    ),
    'b4': exportBookingMap(
      eventId: 'art',
      organizerId: 'org2',
      created: pkt(10, 21),
      status: BookingStatus.refunded,
      total: 700,
      refund: 200,
    ),
    'b5': exportBookingMap(
      eventId: 'ai',
      created: pkt(10, 21),
      status: BookingStatus.pending,
      total: 5000,
    ),
    'b6': exportBookingMap(eventId: 'sep', created: pkt(9, 28), total: 900),
    'b7': exportBookingMap(eventId: 'sep', created: pkt(10, 2), total: 300),
  };
  for (final b in bookings.entries) {
    await db.doc(FirestorePaths.booking(b.key)).set(b.value);
  }
  for (final (day, live) in [(shiftDayKey(10, 18), 1000), (shiftDayKey(10, 20), 300)]) {
    await db.doc(FirestorePaths.statsDaily(day)).set({
      'date': day,
      'revenueLive': live,
      'bookings': 1,
    });
  }
  await db.doc(FirestorePaths.statsDaily(shiftDayKey(9, 15))).set({
    'date': shiftDayKey(9, 15),
    'revenueLive': 9999,
  });
  final users = [
    testUser('s1', UserRole.student, created: pkt(10, 3)),
    testUser('s2', UserRole.student, created: pkt(10, 4)),
    testUser('v1', UserRole.volunteer, created: pkt(10, 5)),
    testUser('old', UserRole.student, created: pkt(8, 1)),
  ];
  for (final u in users) {
    await db
        .doc(FirestorePaths.user(u.uid))
        .set(u.copyWith(departmentCode: 'IT').toMap());
  }
  for (final (id, name) in [('org', 'Usman'), ('org2', 'Hina')]) {
    final o = testUser(id, UserRole.organizer, name: name, created: pkt(8, 1));
    await db.doc(FirestorePaths.user(id)).set({
      ...o.toMap(),
      'managerId': 'sa',
      'managerName': 'Super Ahmer',
    });
  }
  for (final d in [
    exportDuty('ai', 'v1', name: 'Zainab', scans: 5),
    exportDuty('art', 'v2', name: 'Bilal', scans: 2),
    exportDuty('sep', 'v3', name: 'Old Duty', scans: 9),
  ]) {
    await db
        .doc(FirestorePaths.volunteerAssignment(d.eventId, d.volunteerId))
        .set(d.toMap());
  }
  await db
      .collection(FirestorePaths.auditLogs)
      .add(exportLogMap('ad', AuditAction.roleChanged, pkt(10, 10)));
  await db
      .collection(FirestorePaths.auditLogs)
      .add(exportLogMap('sa', AuditAction.eventApproved, pkt(10, 12)));
  await db
      .collection(FirestorePaths.auditLogs)
      .add(exportLogMap('sa', AuditAction.eventApproved, pkt(9, 12)));
  return db;
}

/// PDF / save / share without fonts, disk or plugins.
class FakeExportService extends ReportExportService {
  FakeExportService();

  final shared = <List<ExportFile>>[];

  /// Holds the PDF step open until completed (to see the progress dialog).
  Completer<void>? gate;

  @override
  Future<Uint8List> pdf(ReportDoc doc) async {
    await gate?.future;
    return Uint8List.fromList([37, 80, 68, 70]);
  }

  @override
  Future<List<ExportFile>> save(List<ExportFile> files) async => [
    for (final f in files) f.saved('/docs/reports/${f.name}'),
  ];

  @override
  Future<void> share(List<ExportFile> files, {Rect? origin}) async =>
      shared.add(files);
}
