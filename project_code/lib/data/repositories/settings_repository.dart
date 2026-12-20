import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../features/settings/logic/settings_logic.dart';
import '../models/app_settings.dart';
import '../models/audit_log_model.dart';
import 'audit_repository.dart';
import 'base_repository.dart';

/// `settings/app` (signed-in users) + `settings/public` (everyone).
/// Only Admin and Super Admin can save; `firestore.rules` checks every
/// field's type and range (M32).
class SettingsRepository extends BaseRepository {
  SettingsRepository({super.firestore, AuditRepository? audit})
    : _audit = audit ?? AuditRepository(firestore: firestore);

  final AuditRepository _audit;

  DocumentReference<Map<String, dynamic>> get _app =>
      db.doc(FirestorePaths.settingsApp);
  DocumentReference<Map<String, dynamic>> get _public =>
      db.doc(FirestorePaths.settingsPublic);

  /// Live settings. Missing document → defaults (app works before seeding).
  Stream<AppSettings> stream() => safeStream(
    _app.snapshots().map(
      (s) => s.exists
          ? AppSettings.fromMap(s.data() ?? const {})
          : AppSettings.defaults,
    ),
  );

  Stream<PublicSettings> publicStream() => safeStream(
    _public.snapshots().map(
      (s) => s.exists
          ? PublicSettings.fromMap(s.data() ?? const {})
          : PublicSettings.defaults,
    ),
  );

  Future<AppSettings> fetch() => safeCall(() async {
    final s = await _app.get();
    return s.exists
        ? AppSettings.fromMap(s.data() ?? const {})
        : AppSettings.defaults;
  });

  Future<PublicSettings> fetchPublic() => safeCall(() async {
    final s = await _public.get();
    return s.exists
        ? PublicSettings.fromMap(s.data() ?? const {})
        : PublicSettings.defaults;
  });

  /// Saves `settings/app` (whole doc) + `settings/public` + audit log(s)
  /// in ONE batch, so the two docs always agree. The audit log keeps only
  /// the changed fields; a payment mode switch gets its own log too.
  /// Nothing changed → nothing is written.
  Future<void> update(
    AppSettings next,
    AuditActor actor, {
    required AppSettings previous,
    String? reason,
  }) {
    return safeCall(() async {
      final invalid = SettingsLogic.validate(next);
      if (invalid.isNotEmpty) {
        final e = invalid.entries.first;
        throw AppException.validation('${e.key.label}: ${e.value}');
      }
      final (oldValue, newValue) = SettingsLogic.changes(previous, next);
      if (newValue.isEmpty) return;
      final batch = db.batch();
      batch.set(_app, {
        ...next.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': actor.uid,
      });
      batch.set(_public, next.publicPart.toMap());
      _audit.addToBatch(
        batch,
        actor: actor,
        action: AuditAction.settingsChanged,
        targetType: 'settings',
        targetId: 'app',
        targetName: 'System settings',
        oldValue: oldValue,
        newValue: newValue,
        reason: reason,
      );
      if (previous.paymentMode != next.paymentMode) {
        _audit.addToBatch(
          batch,
          actor: actor,
          action: AuditAction.paymentModeChanged,
          targetType: 'settings',
          targetId: 'app',
          targetName: 'Payment mode',
          oldValue: previous.paymentMode.value,
          newValue: next.paymentMode.value,
          reason: reason,
        );
      }
      await batch.commit();
    });
  }
}
