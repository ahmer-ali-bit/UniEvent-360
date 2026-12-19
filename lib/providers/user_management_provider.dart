import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/user_model.dart';
import '../data/repositories/admin_user_repository.dart';
import '../data/repositories/base_repository.dart';
import '../features/users/logic/user_admin_logic.dart';
import 'auth_provider.dart';

/// M29 — User Management list (Admin + Super Admin).
///
/// Filters → one Firestore query, 20 users per page (cursor paging), a
/// server `count()` for the total. Selection + bulk actions run through
/// [UserAdminLogic.plan] so users the actor may not touch are skipped.
class UserManagementProvider extends ChangeNotifier {
  UserManagementProvider({
    required this._auth,
    required AdminUserRepository? repository,
    DateTime Function()? clock,
  }) : _repo = repository,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final AdminUserRepository? _repo;
  final DateTime Function() _clock;

  UserFilter _filter = const UserFilter();
  List<UserModel> _items = const [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _busy = false;
  AppException? _error;
  int? _total;
  int? _newThisMonth;
  final Set<String> _selected = {};
  int _generation = 0;
  bool _disposed = false;

  UserFilter get filter => _filter;
  List<UserModel> get items => _items;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;

  /// A role change / (de)activation / account creation is running.
  bool get busy => _busy;
  AppException? get error => _error;
  int? get total => _total;
  int? get newThisMonth => _newThisMonth;
  Set<String> get selected => Set.unmodifiable(_selected);
  UserModel? get actor => _auth.user;

  /// No backend (Firebase off) or the debug role preview (demo uid).
  bool get isAvailable {
    final uid = actor?.uid;
    return _repo != null && uid != null && !uid.startsWith('demo-');
  }

  bool get canCreateAdmins => UserAdminLogic.creatableRoles(
    actor?.role ?? UserRole.student,
  ).contains(UserRole.admin);

  DateTime get _monthStart => UserAdminLogic.monthStart(_clock());

  AdminUserRepository get _r {
    final r = _repo;
    if (r == null || !isAvailable) {
      throw const AppException(
        'unavailable',
        'Sign in with a real Admin account to manage users.',
      );
    }
    return r;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ───────────────────────── Loading ─────────────────────────

  /// First page + counts for the current filter.
  Future<void> load() async {
    if (!isAvailable) return;
    final gen = ++_generation;
    _loading = true;
    _error = null;
    _selected.clear();
    _notify();
    try {
      final f = _filter;
      final results = await Future.wait<Object>([
        _r.fetchUsers(f, monthStart: _monthStart),
        _r.countUsers(f, monthStart: _monthStart),
        if (_newThisMonth == null) _r.countJoinedSince(_monthStart),
      ]);
      if (gen != _generation) return;
      final page = results[0] as PageResult<UserModel>;
      _items = [
        for (final u in page.items)
          if (f.matches(u, _monthStart)) u,
      ];
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
      _total = results[1] as int;
      if (results.length > 2) _newThisMonth = results[2] as int;
    } catch (e, st) {
      if (gen != _generation) return;
      _error = ErrorMapper.map(e, st);
    } finally {
      if (gen == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    if (!_hasMore || _loading || _loadingMore) return;
    final gen = _generation;
    _loadingMore = true;
    _notify();
    try {
      final page = await _r.fetchUsers(
        _filter,
        monthStart: _monthStart,
        startAfter: _cursor,
      );
      if (gen != _generation) return;
      _items = [
        ..._items,
        for (final u in page.items)
          if (_filter.matches(u, _monthStart)) u,
      ];
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      if (gen == _generation) {
        _loadingMore = false;
        _notify();
      }
    }
  }

  Future<void> refresh() {
    _newThisMonth = null;
    return load();
  }

  void _setFilter(UserFilter f) {
    _filter = f;
    load();
  }

  void setRole(UserRole? role) =>
      _setFilter(_filter.copyWith(role: () => role));

  void setStatus(UserStatusFilter status) =>
      _setFilter(_filter.copyWith(status: status));

  void setThisMonth(bool value) =>
      _setFilter(_filter.copyWith(thisMonth: value));

  void search(String text) {
    final s = UserSearch.parse(text);
    if (s.kind == _filter.search.kind && s.value == _filter.search.value) {
      return;
    }
    _setFilter(_filter.copyWith(search: s));
  }

  void clearFilters() => _setFilter(UserFilter(search: _filter.search));

  // ───────────────────────── Selection ─────────────────────────

  /// Users the actor may act on at all (checkbox enabled).
  bool canSelect(UserModel u) {
    final a = actor;
    if (a == null) return false;
    return UserAdminLogic.canSetActive(a, u) ||
        UserAdminLogic.rolesFor(a, u).isNotEmpty;
  }

  bool isSelected(String uid) => _selected.contains(uid);

  void toggle(UserModel u) {
    if (!canSelect(u)) return;
    _selected.contains(u.uid) ? _selected.remove(u.uid) : _selected.add(u.uid);
    _notify();
  }

  bool get allVisibleSelected {
    final selectable = _items.where(canSelect);
    return selectable.isNotEmpty &&
        selectable.every((u) => _selected.contains(u.uid));
  }

  void toggleAllVisible() {
    if (allVisibleSelected) {
      _selected.clear();
    } else {
      _selected.addAll([
        for (final u in _items)
          if (canSelect(u)) u.uid,
      ]);
    }
    _notify();
  }

  void clearSelection() {
    _selected.clear();
    _notify();
  }

  List<UserModel> get selectedUsers => [
    for (final u in _items)
      if (_selected.contains(u.uid)) u,
  ];

  // ───────────────────────── Actions ─────────────────────────

  BulkPlan plan(List<UserModel> targets, UserAction action, {UserRole? role}) {
    final a = actor;
    if (a == null) return BulkPlan(const [], targets);
    return UserAdminLogic.plan(a, targets, action, role: role);
  }

  /// Runs [action] for every allowed target. Returns the result line,
  /// e.g. "2 promoted, 1 skipped". Throws [AppException].
  Future<String> apply(
    List<UserModel> targets,
    UserAction action, {
    UserRole? role,
    String? reason,
  }) async {
    final a = actor;
    final p = plan(targets, action, role: role);
    if (a == null || p.valid.isEmpty) {
      return UserAdminLogic.resultText(action, 0, p.skipped.length);
    }
    final to = action.roleFor(role);
    _busy = true;
    _notify();
    try {
      switch (action) {
        case UserAction.promoteAdmin:
        case UserAction.makeOrganizer:
        case UserAction.demote:
        case UserAction.changeRole:
          await _r.changeRole(
            actor: a,
            targets: p.valid,
            role: to!,
            reason: reason,
          );
        case UserAction.deactivate:
        case UserAction.reactivate:
          await _r.setActive(
            actor: a,
            targets: p.valid,
            active: action == UserAction.reactivate,
            reason: reason,
          );
      }
      final done = {for (final u in p.valid) u.uid};
      final updatedItems = <UserModel>[];
      var removedFromFilter = 0;
      for (final u in _items) {
        if (!done.contains(u.uid)) {
          updatedItems.add(u);
          continue;
        }
        final updated = switch (action) {
          UserAction.promoteAdmin ||
          UserAction.makeOrganizer ||
          UserAction.demote ||
          UserAction.changeRole => u.copyWith(role: to),
          UserAction.deactivate => u.copyWith(
            isActive: false,
            statusReason: reason?.trim(),
          ),
          UserAction.reactivate => u.copyWith(isActive: true),
        };
        if (_filter.matches(updated, _monthStart)) {
          updatedItems.add(updated);
        } else if (_filter.matches(u, _monthStart)) {
          removedFromFilter++;
        }
      }
      _items = updatedItems;
      if (removedFromFilter > 0 && _total != null) {
        _total = _total! > removedFromFilter
            ? _total! - removedFromFilter
            : 0;
      }
      _selected.removeAll(done);
      return UserAdminLogic.resultText(
        action,
        p.valid.length,
        p.skipped.length,
      );
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Creates a staff login + profile. Throws [AppException].
  Future<UserModel> createAccount(NewStaffAccount data) async {
    final a = actor;
    if (a == null) throw AppException.permission();
    _busy = true;
    _notify();
    try {
      final user = await _r.createAccount(actor: a, data: data);
      if (_filter.search.kind == UserSearchKind.none &&
          _filter.matches(user, _monthStart)) {
        _items = [user, ..._items];
      }
      _total = (_total ?? 0) + 1;
      _newThisMonth = (_newThisMonth ?? 0) + 1;
      return user;
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Every user of the current filter (max 2,000) for the CSV export.
  Future<List<UserModel>> exportUsers() async {
    try {
      return await _r.fetchForExport(_filter, monthStart: _monthStart);
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
