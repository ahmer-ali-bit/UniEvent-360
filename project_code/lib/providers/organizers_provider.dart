import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/admin_user_repository.dart';
import '../data/repositories/organizer_repository.dart';
import '../features/users/logic/organizer_logic.dart';
import '../features/users/logic/user_admin_logic.dart';
import 'auth_provider.dart';

/// M26 — All Organizers: one read of every organizer, device-side sort +
/// totals, per-organizer events (cached), demote / (de)activate.
class OrganizersProvider extends ChangeNotifier {
  OrganizersProvider({
    required this._auth,
    required OrganizerRepository? organizers,
    required this._users,
    DateTime Function()? clock,
  }) : _repo = organizers,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final OrganizerRepository? _repo;
  final AdminUserRepository? _users;
  final DateTime Function() _clock;

  List<UserModel> _items = const [];
  OrganizerSort _sort = OrganizerSort.events;
  bool _loading = false;
  bool _loaded = false;
  AppException? _error;
  final Map<String, List<EventModel>> _events = {};
  bool _disposed = false;

  UserModel? get actor => _auth.user;
  OrganizerSort get sort => _sort;
  List<UserModel> get items => OrganizerLogic.sorted(_items, _sort);
  OrganizerSummary get summary => OrganizerLogic.summary(_items);
  bool get loaded => _loaded;
  AppException? get error => _error;

  bool get isAvailable {
    final uid = actor?.uid;
    return _repo != null &&
        _users != null &&
        uid != null &&
        !uid.startsWith('demo-');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final repo = _repo;
    if (!isAvailable || repo == null || _loading) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      _items = await repo.fetchOrganizers();
      _events.clear();
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      _loading = false;
      _loaded = true;
      _notify();
    }
  }

  void setSort(OrganizerSort s) {
    if (s == _sort) return;
    _sort = s;
    _notify();
  }

  /// Latest events of [u] (cached per screen). Throws [AppException].
  Future<List<EventModel>> eventsOf(UserModel u) async {
    final cached = _events[u.uid];
    if (cached != null) return cached;
    final repo = _repo;
    if (repo == null) return const [];
    try {
      return _events[u.uid] = await repo.fetchEventsOf(u.uid);
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  /// Events that are still running / coming up (shown before demoting).
  Future<List<EventModel>> activeUpcoming(UserModel u) async =>
      OrganizerLogic.activeUpcoming(await eventsOf(u), _clock());

  bool can(UserModel u, UserAction action) {
    final a = actor;
    return a != null && UserAdminLogic.allowed(a, u, action);
  }

  /// Demote / deactivate / reactivate one organizer. Returns the toast
  /// text. Throws [AppException].
  Future<String> apply(UserModel u, UserAction action, {String? reason}) async {
    final a = actor;
    final users = _users;
    if (a == null || users == null || !can(u, action)) {
      throw AppException.permission();
    }
    try {
      switch (action) {
        case UserAction.demote:
          await users.changeRole(
            actor: a,
            targets: [u],
            role: action.roleFor(null)!,
            reason: reason,
          );
          _items = [
            for (final x in _items)
              if (x.uid != u.uid) x,
          ];
        case UserAction.deactivate:
        case UserAction.reactivate:
          final active = action == UserAction.reactivate;
          await users.setActive(
            actor: a,
            targets: [u],
            active: active,
            reason: reason,
          );
          _items = [
            for (final x in _items)
              x.uid == u.uid
                  ? x.copyWith(
                      isActive: active,
                      statusReason: active ? null : reason?.trim(),
                    )
                  : x,
          ];
        case UserAction.promoteAdmin:
        case UserAction.makeOrganizer:
        case UserAction.changeRole:
          throw AppException.permission();
      }
      _notify();
      return '${u.name} ${action.pastTense}';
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
