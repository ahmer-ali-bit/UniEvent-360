import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';

/// #11 — whose private data (bookings, tickets, revenue) [viewer] may
/// read: its own and the organizers it manages (`users.managerId`).
Future<List<String>> managedOrganizerIds(
  FirebaseFirestore db,
  String viewer,
) async {
  if (viewer.isEmpty) return const [];
  final s = await db
      .collection(FirestorePaths.users)
      .where('managerId', isEqualTo: viewer)
      .get();
  return [viewer, for (final d in s.docs) d.id];
}
