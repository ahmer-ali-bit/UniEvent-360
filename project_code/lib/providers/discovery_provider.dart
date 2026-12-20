import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/discovery_repository.dart';
import '../features/discovery/logic/discovery_logic.dart';
import 'auth_provider.dart';

/// M05 — app-wide cache of published events (ONE Firestore listener).
/// Student Home, Explore and Search all read from here, so switching
/// screens or sections costs zero extra reads. Null repository (no
/// Firebase, e.g. tests) → an empty, loaded list.
class DiscoveryProvider extends ChangeNotifier {
  DiscoveryProvider({
    required AuthProvider auth,
    DiscoveryRepository? repository,
    DateTime Function()? clock,
  }) : _auth = auth,
       _repo = repository,
       _clock = clock ?? DateTime.now {
    _uid = auth.user?.uid;
    _auth.addListener(_onAuth);
  }

  final AuthProvider _auth;
  final DiscoveryRepository? _repo;
  final DateTime Function() _clock;

  StreamSubscription<DiscoveryBatch>? _sub;
  Completer<void>? _firstSnapshot;
  String? _uid;
  bool _started = false;

  List<EventModel> _streamed = const [];
  final List<EventModel> _more = [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  DateTime _queryNow = DateTime.now();
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loaded = false;
  AppException? _error;
  final Map<String, List<EventModel>> _searchCache = {};

  List<EventModel>? _visible;
  HomeSections? _sections;
  UserModel? _memoUser;

  bool get loaded => _loaded;
  AppException? get error => _error;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  UserModel? get user => _auth.user;
  DateTime get now => _clock();

  /// Published, not ended, open to this student — soonest first.
  List<EventModel> get events {
    _checkMemo();
    return _visible ??= DiscoveryLogic.visible(
      [..._streamed, ..._more],
      user,
      now,
    );
  }

  HomeSections get sections {
    _checkMemo();
    return _sections ??= DiscoveryLogic.sections(events, user, now);
  }

  void _checkMemo() {
    if (!identical(_memoUser, user)) {
      _memoUser = user;
      _invalidate();
    }
  }

  void _invalidate() {
    _visible = null;
    _sections = null;
  }

  /// Starts the listener once. Deferred, so it is safe to call while
  /// widgets are building.
  void start() {
    if (_started) return;
    _started = true;
    scheduleMicrotask(_subscribe);
  }

  /// Pull-to-refresh: re-subscribes and waits for fresh data.
  Future<void> refresh() {
    _started = true;
    _searchCache.clear();
    return _subscribe();
  }

  /// Stops the listener (a pending refresh is released).
  void _cancel() {
    _sub?.cancel();
    _sub = null;
    final first = _firstSnapshot;
    if (first != null && !first.isCompleted) first.complete();
  }

  Future<void> _subscribe() {
    _cancel();
    final repo = _repo;
    if (repo == null || user == null) {
      _loaded = true;
      notifyListeners();
      return Future.value();
    }
    final first = _firstSnapshot = Completer<void>();
    _queryNow = now;
    _sub = repo
        .watchUpcoming(_queryNow)
        .listen(
          (b) {
            _streamed = b.events;
            _more.clear();
            _cursor = b.lastDoc;
            _hasMore = b.hasMore;
            _loaded = true;
            _error = null;
            _invalidate();
            notifyListeners();
            if (!first.isCompleted) first.complete();
          },
          onError: (Object e) {
            _error = e is AppException
                ? e
                : const AppException('unknown', 'Could not load events.');
            _loaded = true;
            notifyListeners();
            if (!first.isCompleted) first.complete();
          },
        );
    return first.future;
  }

  /// Next page after the first 100 (Search / Explore end of list).
  Future<void> loadMore() async {
    final repo = _repo, cursor = _cursor;
    if (repo == null || cursor == null || !_hasMore || _loadingMore) return;
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await repo.more(_queryNow, cursor);
      _more.addAll(page.items);
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
      _invalidate();
    } on AppException catch (e) {
      _error = e;
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  /// Server search for one token (cached per token until refresh).
  /// Returns only events this student may see.
  Future<List<EventModel>> searchServer(String token) async {
    final repo = _repo;
    if (repo == null || user == null) return const [];
    final hit = _searchCache[token];
    if (hit != null) return DiscoveryLogic.visible(hit, user, now);
    final found = await repo.search(token, now);
    _searchCache[token] = found;
    return DiscoveryLogic.visible(found, user, now);
  }

  void _onAuth() {
    final uid = _auth.user?.uid;
    if (uid == _uid) {
      notifyListeners(); // interests / department may have changed
      return;
    }
    _uid = uid;
    _cancel();
    _streamed = const [];
    _more.clear();
    _cursor = null;
    _hasMore = false;
    _error = null;
    _loaded = false;
    _searchCache.clear();
    _invalidate();
    if (uid != null && _started) {
      _subscribe();
    } else {
      _started = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuth);
    _cancel();
    super.dispose();
  }
}
