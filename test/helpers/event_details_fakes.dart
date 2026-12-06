import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/data/repositories/event_details_repository.dart';

import 'discovery_fakes.dart';

/// A booking of [status] for event [eventId] by 'stu'.
BookingModel booking(
  String eventId, {
  BookingStatus status = BookingStatus.confirmed,
  DateTime? reservedUntil,
}) => BookingModel(
  id: 'b-$eventId',
  bookingCode: 'UE-1234',
  holderName: 'Ahmer Ali',
  userId: 'stu',
  eventId: eventId,
  eventTitle: 'Event',
  eventStartAt: nov(5),
  tierId: 'general',
  tierName: 'General',
  createdAt: discoNow,
  status: status,
  reservedUntil: reservedUntil,
);

/// Seats of one tier.
InventoryModel seats(String tierId, {int capacity = 100, int sold = 0}) =>
    InventoryModel(
      tierId: tierId,
      name: tierId,
      capacity: capacity,
      sold: sold,
    );

/// A rich published event: 2 tiers, gallery, speakers.
EventModel richEvent({
  String id = 'ai',
  EventStatus status = EventStatus.approved,
  EventLevel level = EventLevel.department,
  bool outsiders = true,
  DateTime? start,
  String venueId = 'v1',
}) {
  final s = start ?? nov(5, 15);
  return EventModel(
    id: id,
    title: 'AI for Tomorrow',
    description: 'Join industry leaders for a hands-on AI workshop.',
    startAt: s,
    endAt: s.add(const Duration(hours: 3)),
    status: status,
    level: level,
    departmentCode: 'IT',
    facultyCode: 'FOC',
    allowOutsiders: outsiders,
    organizerName: 'CS Society',
    venueId: venueId,
    venueName: 'IUB Main Auditorium',
    venueLat: 29.379,
    venueLng: 71.7647,
    category: 'workshop',
    interestTags: const ['ai_ml'],
    galleryUrls: const ['', '', ''],
    speakers: const [
      SpeakerModel(
        id: 's1',
        name: 'Dr. Sana Ali',
        designation: 'AI Lead',
        organization: 'NeuralNext',
        bio: 'Builds learning systems.',
        topic: 'AI in the Real World',
        linkedin: 'https://linkedin.com/in/sana',
      ),
      SpeakerModel(id: 's2', name: 'Bilal Khan', designation: 'ML Engineer'),
    ],
    tiers: const {
      'general': TicketTier(
        id: 'general',
        name: 'General',
        studentPrice: 500,
        outsiderPrice: 800,
        capacity: 100,
      ),
      'vip': TicketTier(
        id: 'vip',
        name: 'VIP',
        studentPrice: 1500,
        outsiderPrice: 2000,
        capacity: 20,
        order: 1,
      ),
    },
    counters: const EventCounters(
      bookmarks: 200,
      bookings: 56,
      ratingSum: 48,
      ratingCount: 10,
    ),
  );
}

/// In-memory Event Details source: push values with [event], [inventory],
/// [booking] and [questions] (M12 Q&A card).
class FakeEventDetailsRepository extends EventDetailsRepository {
  FakeEventDetailsRepository({this.failEvent = false})
    : super(firestore: FakeFirebaseFirestore());

  final bool failEvent;
  final _event = StreamController<EventModel?>.broadcast();
  final _inv = StreamController<Map<String, InventoryModel>>.broadcast();
  final _booking = StreamController<BookingModel?>.broadcast();
  final _questions = StreamController<List<QuestionModel>>.broadcast();
  EventModel? _lastEvent;
  Map<String, InventoryModel>? _lastInv;
  BookingModel? _lastBooking;
  bool _hasBooking = false;
  int _questionTotal = 0;
  int eventWatches = 0;
  int inventoryWatches = 0;
  int bookingWatches = 0;

  void event(EventModel? e) {
    _lastEvent = e;
    _event.add(e);
  }

  void inventory(Map<String, InventoryModel> m) {
    _lastInv = m;
    _inv.add(m);
  }

  /// The newest 2 + the total the count query returns.
  void questions(List<QuestionModel> latest, {required int total}) {
    _questionTotal = total;
    _questions.add(latest);
  }

  void booking(BookingModel? b) {
    _lastBooking = b;
    _hasBooking = true;
    _booking.add(b);
  }

  @override
  Stream<EventModel?> watchEvent(String id) {
    eventWatches++;
    if (failEvent) return Stream.error(Exception('boom'));
    final last = _lastEvent;
    if (last != null) scheduleMicrotask(() => _event.add(last));
    return _event.stream;
  }

  @override
  Stream<Map<String, InventoryModel>> watchInventory(String eventId) {
    inventoryWatches++;
    final last = _lastInv;
    if (last != null) scheduleMicrotask(() => _inv.add(last));
    return _inv.stream;
  }

  @override
  Stream<BookingModel?> watchMyBooking({
    required String uid,
    required String eventId,
  }) {
    bookingWatches++;
    if (_hasBooking) {
      final last = _lastBooking;
      scheduleMicrotask(() => _booking.add(last));
    }
    return _booking.stream;
  }

  @override
  Stream<List<QuestionModel>> watchLatestQuestions(String eventId) =>
      _questions.stream;

  @override
  Future<int> questionCount(String eventId) async => _questionTotal;
}
