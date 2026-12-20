import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/error_mapper.dart';

/// One page of results + the cursor for the next page.
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.lastDoc,
    required this.hasMore,
  });

  const PageResult.empty() : items = const [], lastDoc = null, hasMore = false;

  final List<T> items;
  final DocumentSnapshot<Map<String, dynamic>>? lastDoc;
  final bool hasMore;
}

typedef FromMap<T> = T Function(Map<String, dynamic> map, String id);

/// Shared helpers for every repository.
/// - Firestore is injected (tests pass a fake), otherwise the default instance.
/// - Every error leaves the repository as an `AppException`.
abstract class BaseRepository {
  BaseRepository({this.firestore});

  /// Injected instance (tests). Null → the default app instance.
  final FirebaseFirestore? firestore;
  FirebaseFirestore get db => firestore ?? FirebaseFirestore.instance;

  /// Runs [action] and converts any error into an `AppException`.
  Future<T> safeCall<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  /// Same as [safeCall] for streams.
  Stream<T> safeStream<T>(Stream<T> source) => source.transform(
    StreamTransformer<T, T>.fromHandlers(
      handleError: (error, stack, sink) =>
          sink.addError(ErrorMapper.map(error, stack), stack),
    ),
  );

  /// Cursor pagination (page size 20 by default). Asks for one extra doc to
  /// know if another page exists — without an extra query.
  Future<PageResult<T>> fetchPage<T>({
    required Query<Map<String, dynamic>> query,
    required FromMap<T> fromMap,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int limit = AppConstants.pageSize,
  }) {
    return safeCall(() async {
      var q = query;
      if (startAfter != null) q = q.startAfterDocument(startAfter);
      final snap = await q.limit(limit + 1).get();
      final docs = snap.docs;
      final hasMore = docs.length > limit;
      final pageDocs = hasMore ? docs.sublist(0, limit) : docs;
      return PageResult<T>(
        items: pageDocs
            .map((d) => fromMap(d.data(), d.id))
            .toList(growable: false),
        lastDoc: pageDocs.isEmpty ? startAfter : pageDocs.last,
        hasMore: hasMore,
      );
    });
  }

  /// Server-side `count()` aggregation (1 read per 1,000 index entries).
  Future<int> count(Query<Map<String, dynamic>> query) => safeCall(() async {
    final snap = await query.count().get();
    return snap.count ?? 0;
  });
}
