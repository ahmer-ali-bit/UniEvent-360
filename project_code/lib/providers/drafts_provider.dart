import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/repositories/event_repository.dart';
import 'auth_provider.dart';

/// M18 — My Drafts: newest edited first, paginated, delete with confirm.
class DraftsProvider extends ChangeNotifier {
  DraftsProvider({required this._auth, required this._repository}) {
    _repository.revision.addListener(load);
  }

  final AuthProvider _auth;
  final EventRepository _repository;

  List<EventModel> _items = const [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loaded = false;
  bool _loadingMore = false;
  AppException? _error;
  final Set<String> _deleting = {};
  int _token = 0;
  bool _disposed = false;

  List<EventModel> get items => _items;
  bool get hasMore => _hasMore;
  bool get loaded => _loaded;
  bool get loadingMore => _loadingMore;
  AppException? get error => _error;
  bool isDeleting(String id) => _deleting.contains(id);

  String? get _uid {
    final uid = _auth.user?.uid;
    return uid == null || uid.startsWith('demo-') ? null : uid;
  }

  bool get isAvailable => _uid != null;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final uid = _uid;
    if (uid == null) return;
    final token = ++_token;
    _error = null;
    try {
      final page = await _repository.fetchDrafts(uid);
      if (token != _token) return;
      _items = page.items;
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      if (token == _token) _error = ErrorMapper.map(e, st);
    } finally {
      if (token == _token) {
        _loaded = true;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    final uid = _uid;
    if (uid == null || !_hasMore || _loadingMore) return;
    final token = _token;
    _loadingMore = true;
    _notify();
    try {
      final page = await _repository.fetchDrafts(uid, startAfter: _cursor);
      if (token != _token) return;
      _items = [..._items, ...page.items];
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      if (token == _token) _error = ErrorMapper.map(e, st);
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  /// Removes the card at once; puts it back if the delete fails.
  Future<void> delete(EventModel draft) async {
    if (_deleting.contains(draft.id)) return;
    final before = _items;
    _deleting.add(draft.id);
    _items = [
      for (final e in _items)
        if (e.id != draft.id) e,
    ];
    _notify();
    try {
      await _repository.deleteDraft(draft);
    } catch (e, st) {
      _items = before;
      throw ErrorMapper.map(e, st);
    } finally {
      _deleting.remove(draft.id);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.revision.removeListener(load);
    super.dispose();
  }
}
