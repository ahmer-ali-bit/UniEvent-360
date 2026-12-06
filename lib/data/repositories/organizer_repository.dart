import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../features/users/logic/organizer_logic.dart';
import '../models/audit_log_model.dart';
import '../models/event_model.dart';
import '../models/user_model.dart';
import 'base_repository.dart';

/// M26 — reads for Organizer Promotion & Management (Admin).
/// Role changes / (de)activation reuse [AdminUserRepository] (M29).
class OrganizerRepository extends BaseRepository {
  OrganizerRepository({super.firestore});

  CollectionReference<Map<String, dynamic>> get _users =>
      db.collection(FirestorePaths.users);

  /// Every organizer (max [OrganizerLogic.maxOrganizers]) in ONE query;
  /// sorting + totals happen on the device (no extra reads).
  /// Index: role ASC, createdAt DESC (M29).
  Future<List<UserModel>> fetchOrganizers() => safeCall(() async {
    final s = await _users
        .where('role', isEqualTo: UserRole.organizer.value)
        .orderBy('createdAt', descending: true)
        .limit(OrganizerLogic.maxOrganizers)
        .get();
    return [for (final d in s.docs) UserModel.fromMap(d.data(), d.id)];
  });

  /// Active students / volunteers with the most attended events.
  /// Index: role ASC, isActive ASC, eventsAttended DESC.
  Future<List<UserModel>> fetchSuggestions() => safeCall(() async {
    final s = await _users
        .where(
          'role',
          whereIn: [for (final r in OrganizerLogic.suggestRoles) r.value],
        )
        .where('isActive', isEqualTo: true)
        .orderBy('eventsAttended', descending: true)
        .limit(OrganizerLogic.suggestionsLimit)
        .get();
    return [for (final d in s.docs) UserModel.fromMap(d.data(), d.id)];
  });

  /// Organizer promotions made by [actorUid], newest first.
  /// Index: actorId ASC, action ASC, newValue ASC, createdAt DESC.
  Future<List<AuditLogModel>> fetchPromotions(
    String actorUid, {
    int limit = 1,
  }) => safeCall(() async {
    final s = await db
        .collection(FirestorePaths.auditLogs)
        .where('actorId', isEqualTo: actorUid)
        .where('action', isEqualTo: AuditAction.roleChanged.value)
        .where('newValue', isEqualTo: UserRole.organizer.value)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return [for (final d in s.docs) AuditLogModel.fromMap(d.data(), d.id)];
  });

  /// Latest events of one organizer. Index: organizerId ASC, startAt DESC.
  Future<List<EventModel>> fetchEventsOf(String organizerId) =>
      safeCall(() async {
        final s = await db
            .collection(FirestorePaths.events)
            .where('organizerId', isEqualTo: organizerId)
            .orderBy('startAt', descending: true)
            .limit(OrganizerLogic.eventsLimit)
            .get();
        return [for (final d in s.docs) EventModel.fromMap(d.data(), d.id)];
      });
}
