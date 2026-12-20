import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../models/payment_models.dart';
import 'base_repository.dart';

/// M07 — organizer's receiving accounts for live (manual verify) payments.
class PayoutRepository extends BaseRepository {
  PayoutRepository({super.firestore});

  DocumentReference<Map<String, dynamic>> _doc(String organizerId) =>
      db.doc(FirestorePaths.payoutAccount(organizerId));

  Future<PayoutAccounts?> fetch(String organizerId) => safeCall(() async {
    final s = await _doc(organizerId).get();
    final data = s.data();
    return data == null ? null : PayoutAccounts.fromMap(data, s.id);
  });

  Future<void> save(PayoutAccounts accounts) => safeCall(
    () => _doc(
      accounts.organizerId,
    ).set({...accounts.toMap(), 'updatedAt': FieldValue.serverTimestamp()}),
  );
}
