import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';

import 'event_fakes.dart';
import 'user_admin_fakes.dart';
import 'venue_fakes.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration approvalShift = testShiftFrom(DateTime.utc(2026, 11, 1));


/// [u] with approval-scope fields (UserModel.copyWith has none).
UserModel withScope(
  UserModel u, {
  EventLevel? level,
  String? code,
  String? managerId,
  String? managerName,
}) => UserModel.fromMap({
  ...u.toMap(),
  'scopeLevel': level?.value,
  'scopeCode': code,
  'managerId': managerId,
  'managerName': managerName,
}, u.uid);

/// Department of IT admin (see [testUser]).
final approvalAdmin = testUser('ad', UserRole.admin, name: 'Sara Admin');

/// Made by [approvalAdmin] → its events go to her.
final approvalOrganizer = withScope(
  testUser(
    'org',
    UserRole.organizer,
    name: 'Ali Organizer',
  ).copyWith(phone: '+923001234567'),
  level: EventLevel.department,
  code: 'IT',
  managerId: 'ad',
  managerName: 'Sara Admin',
);

final approvalSuper = testUser('sa', UserRole.superAdmin, name: 'Super Ahmer');

/// A submitted event waiting at `v1` (5 Nov, 10–13).
EventModel pendingEvent(
  String id, {
  String title = 'AI Innovation Summit',
  DateTime? start,
  DateTime? end,
  String venueId = 'v1',
  int capacity = 200,
  DateTime? submitted,
}) {
  final at = submitted ?? DateTime.utc(2026, 10, 20).add(approvalShift);
  return testEvent(
    id,
    title: title,
    status: EventStatus.pending,
    start: start,
    end: end,
    venueId: venueId,
    capacity: capacity,
    updated: at,
  ).copyWith(
    approverId: 'ad',
    statusHistory: [
      StatusHistoryEntry(
        status: EventStatus.pending,
        at: at,
        byUid: 'org',
        byName: 'Ali Organizer',
      ),
    ],
  );
}

/// An approved event with a Postpone / Cancel request.
EventModel changeEvent(
  String id,
  PendingChangeType type, {
  DateTime? newStart,
  DateTime? newEnd,
  String? newVenueId,
  String? newVenueName,
}) => testEvent(id, status: EventStatus.approved).copyWith(
  approverId: 'ad',
  pendingChange: PendingChange(
    type: type,
    reason: 'Heavy rain is expected that day',
    requestedAt: DateTime.utc(2026, 10, 30).add(approvalShift),
    requestedBy: 'org',
    newStartAt: newStart,
    newEndAt: newEnd,
    newVenueId: newVenueId,
    newVenueName: newVenueName,
  ),
);

/// Venues + the admin, organizer and Super Admin.
Future<void> seedApprovalWorld(FakeFirebaseFirestore db) async {
  await seedVenues(db, venueWorld);
  await seedUsers(db, [approvalAdmin, approvalOrganizer, approvalSuper]);
}
