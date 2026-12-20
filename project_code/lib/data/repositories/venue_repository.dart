import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/config/app_config.dart';
import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../features/venues/logic/venue_logic.dart';
import '../models/audit_log_model.dart';
import '../models/event_model.dart';
import '../models/user_model.dart';
import '../models/venue_model.dart';
import 'audit_repository.dart';
import 'base_repository.dart';

/// Venues: reads for the map (M04) + Venue Database Management (M27).
/// Every write is ONE batch with its audit log. Soft delete only
/// (`isActive = false`) because events keep pointing at the venue.
class VenueRepository extends BaseRepository {
  VenueRepository({super.firestore, AuditRepository? audit})
    : _audit = audit ?? AuditRepository(firestore: firestore);

  final AuditRepository _audit;

  CollectionReference<Map<String, dynamic>> get _col =>
      db.collection(FirestorePaths.venues);

  static AuditActor _actor(UserModel u) =>
      AuditActor(uid: u.uid, name: u.name, role: u.role);

  /// Null when the venue doesn't exist. `demo-…` ids never hit Firestore
  /// (debug button + role preview without Firebase).
  Future<VenueModel?> fetch(String id) {
    final demo = DemoVenues.byId(id);
    if (demo != null) return Future.value(demo);
    return safeCall(() async {
      final snap = await _col.doc(id).get();
      final data = snap.data();
      return data == null ? null : VenueModel.fromMap(data, snap.id);
    });
  }

  /// Every venue (max [VenueLogic.maxVenues]) in ONE query; search,
  /// filters and totals run on the device (no extra reads).
  Future<List<VenueModel>> fetchAll() => safeCall(() async {
    final s = await _col
        .orderBy('searchName')
        .limit(VenueLogic.maxVenues)
        .get();
    return [for (final d in s.docs) VenueModel.fromMap(d.data(), d.id)];
  });

  /// Same name (case / spaces ignored) already used in [campus].
  Future<bool> nameTaken({
    required String name,
    required String campus,
    String? exceptId,
  }) => safeCall(() async {
    final s = await _col
        .where('searchName', isEqualTo: VenueLogic.searchKey(name))
        .limit(10)
        .get();
    return VenueLogic.isDuplicate(
      [for (final d in s.docs) VenueModel.fromMap(d.data(), d.id)],
      campus: campus,
      exceptId: exceptId,
    );
  });

  /// Events at this venue from yesterday on (still running / upcoming
  /// is decided by [VenueLogic.holdingEvents]).
  /// Index: venueId ASC, startAt ASC.
  Future<List<EventModel>> eventsFrom(String venueId, DateTime now) =>
      safeCall(() async {
        final s = await db
            .collection(FirestorePaths.events)
            .where('venueId', isEqualTo: venueId)
            .where(
              'startAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(
                now.subtract(const Duration(days: 1)),
              ),
            )
            .orderBy('startAt')
            .limit(VenueLogic.eventsLimit)
            .get();
        return [for (final d in s.docs) EventModel.fromMap(d.data(), d.id)];
      });

  /// A fresh, stable venue id (the anti-clash key of M18).
  String newId() => _col.doc().id;

  /// New venue ([venue.id] from [newId]) + `venueCreated` audit.
  Future<void> create({required UserModel actor, required VenueModel venue}) =>
      safeCall(() async {
        final batch = db.batch()..set(_col.doc(venue.id), venue.toCreateMap());
        _audit.addToBatch(
          batch,
          actor: _actor(actor),
          action: AuditAction.venueCreated,
          targetType: 'venue',
          targetId: venue.id,
          targetName: venue.name,
          meta: {'campus': venue.campus, 'capacity': venue.capacity},
        );
        await batch.commit();
      });

  /// Writes only the changed fields. Deactivating → `venueDeactivated`,
  /// anything else → `venueUpdated` (with the field names).
  Future<void> update({
    required UserModel actor,
    required VenueModel before,
    required VenueModel after,
  }) => safeCall(() async {
    final changes = VenueLogic.changes(before, after);
    if (changes.isEmpty) return;
    final deactivated = before.isActive && !after.isActive;
    final batch = db.batch()
      ..update(_col.doc(before.id), {
        ...changes,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    _audit.addToBatch(
      batch,
      actor: _actor(actor),
      action: deactivated
          ? AuditAction.venueDeactivated
          : AuditAction.venueUpdated,
      targetType: 'venue',
      targetId: before.id,
      targetName: after.name,
      meta: {'fields': changes.keys.toList()},
    );
    await batch.commit();
  });

  /// Card button: Deactivate / Activate.
  Future<void> setActive({
    required UserModel actor,
    required VenueModel venue,
    required bool active,
  }) => update(
    actor: actor,
    before: venue,
    after: venue.copyWith(isActive: active),
  );

  /// Debug seed: several new venues (fresh ids) in one batch + audit logs.
  Future<void> createAll({
    required UserModel actor,
    required List<VenueModel> venues,
  }) => safeCall(() async {
    final batch = db.batch();
    for (final v in venues) {
      final ref = _col.doc();
      batch.set(ref, v.toCreateMap());
      _audit.addToBatch(
        batch,
        actor: _actor(actor),
        action: AuditAction.venueCreated,
        targetType: 'venue',
        targetId: ref.id,
        targetName: v.name,
        meta: {'campus': v.campus, 'capacity': v.capacity, 'seed': true},
      );
    }
    await batch.commit();
  });
}

/// Sample venue for the debug "Venue map" button and tests.
abstract final class DemoVenues {
  static const String auditoriumId = 'demo-auditorium';

  static const VenueModel auditorium = VenueModel(
    id: auditoriumId,
    name: 'IUB Main Auditorium',
    campus: 'Baghdad-ul-Jadeed Campus',
    address: 'Faculty of Computing, IUB Bahawalpur',
    description:
        'The main hall of IUB for seminars, convocations and tech talks. '
        'Entry from the Faculty of Computing side gate.',
    capacity: 800,
    type: 'Auditorium',
    facilities: ['Wi-Fi', 'AC', 'Parking', 'Projector'],
    lat: 29.3779,
    lng: 71.7631,
    phone: AppConfig.supportPhone,
  );

  static VenueModel? byId(String id) => id == auditoriumId ? auditorium : null;
}
