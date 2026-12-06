import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../features/feedback/logic/feedback_logic.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/event_sub_models.dart';
import '../models/user_model.dart';
import 'base_repository.dart';

/// Everything the Rate Event page needs, read once.
class FeedbackContext {
  const FeedbackContext({required this.event, this.ticket, this.mine});

  final EventModel event;

  /// My USED ticket for the event (null = not attended).
  final TicketModel? ticket;

  /// My earlier rating (null = first time).
  final FeedbackModel? mine;
}

/// M11 — Feedback & Ratings. One transaction writes my feedback doc and
/// moves the event's and the organizer's `ratingSum / ratingCount`
/// (+1 count only on the first rating, sum by the difference on edits).
class FeedbackRepository extends BaseRepository {
  FeedbackRepository({super.firestore, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  DocumentReference<Map<String, dynamic>> _mine(String eventId, String uid) =>
      db.doc(FirestorePaths.feedback(eventId, uid));

  /// Event + my used ticket (limit 1) + my feedback: 3 reads.
  Future<FeedbackContext> load({
    required String eventId,
    required String uid,
  }) => safeCall(() async {
    final snap = await db.doc(FirestorePaths.event(eventId)).get();
    final data = snap.data();
    if (data == null) throw AppException.notFound('Event');
    final used = await db
        .collection(FirestorePaths.tickets)
        .where('userId', isEqualTo: uid)
        .where('eventId', isEqualTo: eventId)
        .where('status', isEqualTo: TicketStatus.used.value)
        .limit(1)
        .get();
    final mine = await _mine(eventId, uid).get();
    final fb = mine.data();
    return FeedbackContext(
      event: EventModel.fromMap(data, snap.id),
      ticket: used.docs.isEmpty
          ? null
          : TicketModel.fromMap(used.docs.first.data(), used.docs.first.id),
      mine: fb == null ? null : FeedbackModel.fromMap(fb, mine.id),
    );
  });

  /// Creates or updates my rating. Throws [AppException].
  Future<FeedbackModel> submit({
    required UserModel user,
    required String eventId,
    required String ticketId,
    required int rating,
    required String review,
    required Iterable<String> tags,
    required int windowDays,
  }) async {
    final invalid =
        FeedbackLogic.ratingError(rating) ?? FeedbackLogic.reviewError(review);
    if (invalid != null) throw AppException.validation(invalid);
    final text = FeedbackLogic.cleanReview(review);
    final chips = FeedbackLogic.cleanTags(tags);
    return safeCall(
      () => db.runTransaction((tx) async {
        final eventRef = db.doc(FirestorePaths.event(eventId));
        final eventSnap = await tx.get(eventRef);
        final data = eventSnap.data();
        if (data == null) throw AppException.notFound('Event');
        final e = EventModel.fromMap(data, eventSnap.id);
        final ticket = (await tx.get(
          db.doc(FirestorePaths.ticket(ticketId)),
        )).data();
        final attended =
            ticket != null &&
            ticket['userId'] == user.uid &&
            ticket['eventId'] == eventId &&
            ticket['status'] == TicketStatus.used.value;
        final now = _clock();
        final block = FeedbackLogic.block(
          event: e,
          attended: attended,
          now: now,
          days: windowDays,
        );
        if (block != null) {
          throw AppException.validation(
            FeedbackLogic.message(block, e, windowDays),
          );
        }
        final ref = _mine(eventId, user.uid);
        final old = (await tx.get(ref)).data();
        final before = old == null ? null : FeedbackModel.fromMap(old, ref.id);
        final fields = {
          'uid': user.uid,
          'name': user.name,
          'rating': rating,
          'ticketId': ticketId,
          'review': text,
          'quickTags': chips,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (before == null) {
          tx.set(ref, {...fields, 'createdAt': FieldValue.serverTimestamp()});
        } else {
          tx.update(ref, fields); // createdAt stays as it was
        }
        final (sum, count) = FeedbackLogic.delta(before?.rating, rating);
        if (sum != 0 || count != 0) {
          tx.update(eventRef, {
            'counters.ratingSum': FieldValue.increment(sum),
            'counters.ratingCount': FieldValue.increment(count),
          });
          if (e.organizerId.isNotEmpty) {
            tx.update(db.doc(FirestorePaths.user(e.organizerId)), {
              'ratingSum': FieldValue.increment(sum),
              'ratingCount': FieldValue.increment(count),
              'lastRatedEvent': eventId,
            });
          }
        }
        return FeedbackModel(
          uid: user.uid,
          name: user.name,
          rating: rating,
          ticketId: ticketId,
          review: text,
          quickTags: chips,
          createdAt: before?.createdAt ?? now,
          updatedAt: now,
        );
      }),
    );
  }
}
