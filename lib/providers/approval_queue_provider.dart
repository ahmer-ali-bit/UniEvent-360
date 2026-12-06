import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/audit_log_model.dart';
import '../data/models/event_model.dart';
import '../data/repositories/approval_repository.dart';
import '../data/repositories/base_repository.dart';
import '../features/approvals/logic/approval_logic.dart';
import '../features/users/logic/scope_logic.dart';
import 'auth_provider.dart';

/// M25 — Approvals tab: New Submissions · Re-approval · History (one
/// paginated query per tab) + the two badge counts. Reloads after every
/// decision ([ApprovalRepository.revision]).
///
/// Admin → only the events of ITS organizers + its own decisions.
/// Super Admin → "My approvals" (its organizers' university events) or
/// "All university" (every event + every decision).
class ApprovalQueueProvider extends ChangeNotifier {
  ApprovalQueueProvider({
    required this._repository,
    required this._auth,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _repository.revision.addListener(load);
  }

  final ApprovalRepository _repository;
  final AuthProvider _auth;
  final DateTime Function() _clock;

  ApprovalTab _tab = ApprovalTab.submissions;
  bool _all = false;
  List<Object> _items = const [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loaded = false;
  bool _loadingMore = false;
  int? _pending;
  int? _changes;
  AppException? _error;
  int _token = 0;
  bool _disposed = false;

  ApprovalTab get tab => _tab;
  bool get isSuper => _auth.user?.role == UserRole.superAdmin;

  /// Super Admin is looking at the whole university.
  bool get showAll => isSuper && _all;

  /// Admin whose department / faculty is not set yet.
  bool get needsScope => switch (_auth.user) {
    final u? when u.role == UserRole.admin => ScopeLogic.adminScope(u) == null,
    _ => false,
  };

  /// "Department admin · Department of IT" (null for the Super Admin).
  String? get scopeTitle => switch (_auth.user) {
    final u? when u.role == UserRole.admin => ScopeLogic.adminScope(
      u,
    )?.adminTitle,
    _ => null,
  };

  /// Null = every event / decision.
  String? get _mine => showAll ? null : _auth.user?.uid;
  List<EventModel> get events => _items.whereType<EventModel>().toList();
  List<AuditLogModel> get history => _items.whereType<AuditLogModel>().toList();
  bool get isEmpty => _items.isEmpty;
  bool get hasMore => _hasMore;
  bool get loaded => _loaded;
  bool get loadingMore => _loadingMore;
  int? get pending => _pending;
  int? get changes => _changes;
  AppException? get error => _error;
  DateTime get now => _clock();

  bool get isAvailable {
    final uid = _auth.user?.uid;
    return uid != null && !uid.startsWith('demo-');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<PageResult<Object>> _fetch([
    DocumentSnapshot<Map<String, dynamic>>? after,
  ]) => switch (_tab) {
    ApprovalTab.submissions => _repository.fetchQueue(
      approver: _mine,
      startAfter: after,
    ),
    ApprovalTab.reapproval => _repository.fetchReapprovals(
      approver: _mine,
      startAfter: after,
    ),
    ApprovalTab.history => _repository.fetchHistory(
      actorId: _mine,
      startAfter: after,
    ),
  };

  /// Counts + first page of the current tab.
  Future<void> load() async {
    if (!isAvailable) return;
    final token = ++_token;
    _error = null;
    _notify();
    try {
      final r = await Future.wait<Object>([
        _repository.pendingCount(approver: _mine),
        _repository.reapprovalCount(approver: _mine),
        _fetch(),
      ]);
      if (token != _token) return;
      final page = r[2] as PageResult<Object>;
      _pending = r[0] as int;
      _changes = r[1] as int;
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

  /// Super Admin: "My approvals" ↔ "All university".
  Future<void> setShowAll(bool v) async {
    if (!isSuper || v == _all) return;
    _all = v;
    _items = const [];
    _loaded = false;
    await load();
  }

  Future<void> setTab(ApprovalTab t) async {
    if (t == _tab) return;
    _tab = t;
    _items = const [];
    _loaded = false;
    final token = ++_token;
    _error = null;
    _notify();
    try {
      final page = await _fetch();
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
    if (!_hasMore || _loadingMore) return;
    final token = _token;
    _loadingMore = true;
    _notify();
    try {
      final page = await _fetch(_cursor);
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

  @override
  void dispose() {
    _disposed = true;
    _repository.revision.removeListener(load);
    super.dispose();
  }
}
