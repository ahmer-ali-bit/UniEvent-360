import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/discovery_repository.dart';

import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock
/// (anchored on the scenario's "now": Tue 3 Nov 2026, 10:00 AM PKT).
final Duration discoShift = testShiftFrom(DateTime.utc(2026, 11, 3));

/// "Now" of the M05 tests: Tue 3 Nov 2026, 10:00 AM PKT, moved to tomorrow.
/// Week = Mon 2 Nov → Sun 8 Nov.
final DateTime discoNow = DateTime.utc(2026, 11, 3, 5).add(discoShift);

/// Day [day] of Nov 2026 at [hour]:00 PKT, moved by [discoShift].
DateTime nov(int day, [int hour = 10]) =>
    DateTime.utc(2026, 11, day, hour - 5).add(discoShift);

/// A published event (approved, Rs. 300 / 500 unless [free]).
EventModel disco(
  String id, {
  String title = 'Campus Event',
  DateTime? start,
  DateTime? end,
  EventStatus status = EventStatus.approved,
  List<String> tags = const [],
  String category = 'workshop',
  EventLevel level = EventLevel.university,
  String? dept,
  String? faculty,
  bool free = false,
  bool outsiders = true,
  int bookings = 0,
  int bookmarks = 0,
  String venue = 'Main Auditorium',
  double lat = 29.379,
  double lng = 71.7647,
  List<String> keywords = const [],
}) {
  final s = start ?? nov(5);
  return EventModel(
    id: id,
    title: title,
    startAt: s,
    endAt: end ?? s.add(const Duration(hours: 2)),
    status: status,
    interestTags: tags,
    category: category,
    level: level,
    departmentCode: dept,
    facultyCode: faculty,
    isFree: free,
    allowOutsiders: outsiders,
    venueName: venue,
    venueLat: lat,
    venueLng: lng,
    searchKeywords: keywords,
    coverUrl: '',
    tiers: free
        ? const {}
        : const {
            'general': TicketTier(
              id: 'general',
              name: 'General',
              studentPrice: 300,
              outsiderPrice: 500,
              capacity: 100,
            ),
          },
    counters: EventCounters(bookings: bookings, bookmarks: bookmarks),
  );
}

/// An IT student (Faculty of Computing) with [tags].
UserModel student({
  String uid = 'stu',
  List<String> tags = const [],
  String? dept = 'IT',
  String? faculty = 'FOC',
}) => UserModel(
  uid: uid,
  name: 'Ahmer Ali',
  email: 's23binft1m01017@iub.edu.pk',
  rollNumber: 'S23BINFT1M01017',
  departmentCode: dept,
  facultyCode: faculty,
  interestTags: tags,
);

/// In-memory discovery source: push batches with [emit].
class FakeDiscoveryRepository extends DiscoveryRepository {
  FakeDiscoveryRepository({this.server = const []})
    : super(firestore: FakeFirebaseFirestore());

  /// What the server search returns.
  final List<EventModel> server;
  final _ctrl = StreamController<DiscoveryBatch>.broadcast();
  final List<String> searched = [];
  int watches = 0;
  List<EventModel> _last = const [];

  void emit(List<EventModel> events) {
    _last = events;
    _ctrl.add((events: events, lastDoc: null, hasMore: false));
  }

  @override
  Stream<DiscoveryBatch> watchUpcoming(DateTime now) {
    watches++;
    final last = _last;
    scheduleMicrotask(() => emit(last));
    return _ctrl.stream;
  }

  @override
  Future<List<EventModel>> search(String token, DateTime now) async {
    searched.add(token);
    return server;
  }
}
