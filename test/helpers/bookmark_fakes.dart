import 'dart:async';

import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_extras.dart';
import 'package:unievent_360/data/repositories/bookmark_repository.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration bookmarkShift = testShiftFrom(DateTime.utc(2026, 11, 1));


/// A bookmark of [e] saved [ago] before [at].
BookmarkModel bookmarkOf(
  EventModel e, {
  DateTime? at,
  Duration ago = Duration.zero,
}) => BookmarkModel(
  eventId: e.id,
  title: e.title,
  startAt: e.startAt,
  createdAt: (at ?? DateTime.utc(2026, 11, 1).add(bookmarkShift)).subtract(ago),
  venueName: e.venueName,
);

/// In-memory saved events (M10 provider / screen tests).
class FakeBookmarkRepository extends BookmarkRepository {
  FakeBookmarkRepository({
    List<BookmarkModel> initial = const [],
    this.events = const {},
    this.bookings = const {},
  }) : _list = [...initial];

  final List<BookmarkModel> _list;

  /// What [fetchEvent] returns (missing id = no longer available).
  final Map<String, EventModel> events;

  /// What [fetchBooking] returns, by event id.
  final Map<String, BookingModel> bookings;

  final StreamController<List<BookmarkModel>> _ctrl =
      StreamController.broadcast();

  /// Next write fails with this error.
  AppException? failNext;

  /// Writes wait for this (null = instant).
  Completer<void>? gate;

  int adds = 0, removes = 0;
  final List<String> fetchedEvents = [];
  final List<String> fetchedBookings = [];

  void _emit() => _ctrl.add(List.unmodifiable(_list));

  @override
  Stream<List<BookmarkModel>> watch(String uid) {
    scheduleMicrotask(_emit);
    return _ctrl.stream;
  }

  Future<void> _write(void Function() change) async {
    await gate?.future;
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    change();
    _emit();
  }

  @override
  Future<void> add(String uid, EventModel e) => _write(() {
    adds++;
    _list.insert(0, bookmarkOf(e, at: DateTime.utc(2026, 11, 2).add(bookmarkShift)));
  });

  @override
  Future<void> remove(String uid, String eventId) => _write(() {
    removes++;
    _list.removeWhere((b) => b.eventId == eventId);
  });

  @override
  Future<EventModel?> fetchEvent(String id) async {
    fetchedEvents.add(id);
    return events[id];
  }

  @override
  Future<BookingModel?> fetchBooking(String uid, String eventId) async {
    fetchedBookings.add(eventId);
    return bookings[eventId];
  }
}
