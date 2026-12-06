import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/venue_slot.dart';

import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration eventShift = monthShift;

/// "Now" of the M18 tests: 1 Nov 2026, 9:00 AM PKT, moved to tomorrow.
final DateTime eventNow = DateTime.utc(2026, 11, 1, 4).add(eventShift);

/// 5 Nov 2026 at [hour]:00 PKT, moved by [eventShift].
DateTime nov5(int hour) => DateTime.utc(2026, 11, 5, hour - 5).add(eventShift);

/// A complete, ready-to-submit event at `v1` (Main Auditorium).
EventModel testEvent(
  String id, {
  String organizerId = 'org',
  String title = 'AI Innovation Summit',
  EventStatus status = EventStatus.draft,
  DateTime? start,
  DateTime? end,
  String venueId = 'v1',
  int capacity = 200,
  int draftStep = 4,
  DateTime? updated,
}) => EventModel(
  id: id,
  title: title,
  description: 'A day of talks on AI.',
  category: 'technology',
  organizerId: organizerId,
  organizerName: 'Ali Organizer',
  venueId: venueId,
  venueName: 'Main Auditorium',
  startAt: start ?? nov5(10),
  endAt: end ?? nov5(13),
  coverUrl: 'https://cdn.test/cover.jpg',
  tiers: {
    'general': TicketTier(
      id: 'general',
      name: 'General',
      studentPrice: 300,
      outsiderPrice: 500,
      capacity: capacity,
      order: 2,
    ),
  },
  totalCapacity: capacity,
  status: status,
  draftStep: draftStep,
  createdAt: DateTime.utc(2026, 10, 20).add(eventShift),
  updatedAt: updated ?? DateTime.utc(2026, 10, 20).add(eventShift),
);

Future<void> seedEvents(FakeFirebaseFirestore db, List<EventModel> events) =>
    Future.wait([
      for (final e in events) db.doc(FirestorePaths.event(e.id)).set(e.toMap()),
    ]);

/// One booked slot on `v1` for day 5 of the fixture month.
Future<void> seedSlot(
  FakeFirebaseFirestore db,
  VenueSlot slot, {
  String venueId = 'v1',
  String? dayKey,
}) {
  final key = dayKey ?? shiftDayKey(11, 5);
  return db.doc(FirestorePaths.venueSchedule(venueId, key)).set({
    'venueId': venueId,
    'dayKey': key,
    'slots': [slot.toMap()],
  });
}
