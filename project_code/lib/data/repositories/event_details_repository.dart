import '../../core/constants/firestore_paths.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import 'base_repository.dart';

/// M06 — Event Details: one event doc, its seat counts and the student's
/// own booking. M12 — plus the Q&A card (newest 2 questions + total).
/// Small listeners, all closed when the page closes.
class EventDetailsRepository extends BaseRepository {
  EventDetailsRepository({super.firestore});

  /// Booking states that hold a seat.
  static const List<String> activeBooking = [
    'reserved',
    'pending',
    'confirmed',
  ];

  /// Live event doc (1 read per change). Null = deleted.
  Stream<EventModel?> watchEvent(String id) => safeStream(
    db.doc(FirestorePaths.event(id)).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : EventModel.fromMap(data, s.id);
    }),
  );

  /// Seats per tier, keyed by tier id (max ~5 docs).
  Stream<Map<String, InventoryModel>> watchInventory(String eventId) =>
      safeStream(
        db
            .collection(FirestorePaths.eventInventory(eventId))
            .snapshots()
            .map(
              (s) => {
                for (final d in s.docs)
                  d.id: InventoryModel.fromMap(d.data(), d.id),
              },
            ),
      );

  /// The student's reserved / pending / confirmed booking for this event (limit 1).
  /// Index: `userId ASC, eventId ASC, status ASC`.
  Stream<BookingModel?> watchMyBooking({
    required String uid,
    required String eventId,
  }) => safeStream(
    db
        .collection(FirestorePaths.bookings)
        .where('userId', isEqualTo: uid)
        .where('eventId', isEqualTo: eventId)
        .where('status', whereIn: activeBooking)
        .limit(1)
        .snapshots()
        .map(
          (s) => s.docs.isEmpty
              ? null
              : BookingModel.fromMap(s.docs.first.data(), s.docs.first.id),
        ),
  );

  /// M12 — newest 2 visible questions for the Q&A card.
  /// Index: `isHidden ASC, createdAt DESC`.
  Stream<List<QuestionModel>> watchLatestQuestions(String eventId) =>
      safeStream(
        db
            .collection(FirestorePaths.eventQuestions(eventId))
            .where('isHidden', isEqualTo: false)
            .orderBy('createdAt', descending: true)
            .limit(2)
            .snapshots()
            .map(
              (s) => [
                for (final d in s.docs) QuestionModel.fromMap(d.data(), d.id),
              ],
            ),
      );

  /// Visible questions in total (1 aggregate read per 1000).
  Future<int> questionCount(String eventId) => safeCall(() async {
    final s = await db
        .collection(FirestorePaths.eventQuestions(eventId))
        .where('isHidden', isEqualTo: false)
        .count()
        .get();
    return s.count ?? 0;
  });
}
