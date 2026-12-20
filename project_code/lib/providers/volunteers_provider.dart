import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/enums.dart';
import '../core/constants/pref_keys.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/models/volunteer_models.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/volunteer_repository.dart';
import '../features/events/logic/event_form_logic.dart';
import '../features/volunteers/logic/volunteer_logic.dart';
import 'auth_provider.dart';

/// M21 — Manage Volunteers (`/o/event/:id/volunteers`): the event's team
/// (gate, on/off duty, scans today), search + Make Volunteer / Assign to
/// Event, gate changes and removal.
class VolunteersProvider extends ChangeNotifier {
  VolunteersProvider({
    required this._auth,
    required this._repository,
    required this._eventId,
    this._events,
    this._prefs,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VolunteerRepository? _repository;
  final EventRepository? _events;

  /// Keeps the event's gate list (added / removed) on this device.
  final SharedPreferences? _prefs;
  final DateTime Function() _clock;

  String _eventId;
  List<EventModel> _list = const [];
  EventModel? _event;
  List<VolunteerAssignment> _team = const [];
  Set<String> _onDuty = const {};
  Map<String, int> _scans = const {};
  bool _loading = true;
  AppException? _error;
  String _filter = '';
  List<String> _gateList = VolunteerLogic.defaultGates;
  String _gate = VolunteerLogic.defaultGates.first;
  String _query = '';
  List<UserModel>? _results;
  bool _searching = false;
  String? _searchError;
  final Set<String> _busy = {};
  bool _disposed = false;

  String get eventId => _eventId;
  List<EventModel> get events => _list;
  EventModel? get event => _event;
  bool get loading => _loading;
  AppException? get error => _error;
  String get filter => _filter;
  String get gate => _gate;
  String get query => _query;
  List<UserModel>? get results => _results;
  bool get searching => _searching;
  String? get searchError => _searchError;
  DateTime get now => _clock();
  bool get isAvailable => _repository != null && _actor != null;

  UserModel? get _actor {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  /// Other live events to switch to.
  bool get canSwitch => _list.any((e) => e.id != _eventId);

  (bool, String?) get manage => switch (_event) {
    final e? => VolunteerLogic.canManage(e, now),
    null => (false, null),
  };

  List<VolunteerAssignment> get team => _team;
  List<VolunteerAssignment> get visible =>
      VolunteerLogic.visible(_team, _filter);
  List<String> get gates => VolunteerLogic.mergeGates(_gateList, _usedGates);
  bool get canAddGate => gates.length < VolunteerLogic.maxGates;
  Set<String> get _usedGates => {for (final a in _team) a.gate};

  /// Empty gates can go (one gate always stays).
  bool canRemoveGate(String g) => gates.length > 1 && !_usedGates.contains(g);

  bool isOnDuty(String uid) => _onDuty.contains(uid);
  int scansToday(String uid) => _scans[uid] ?? 0;
  int get onDutyCount => _team.where((a) => isOnDuty(a.volunteerId)).length;
  int get scansTotal => _scans.values.fold(0, (s, n) => s + n);
  int get gatesInUse => {for (final a in _team) a.gate}.length;
  bool isBusy(String id) => _busy.contains(id);

  VolunteerCandidate candidateFor(UserModel u) =>
      VolunteerLogic.candidate(u, {for (final a in _team) a.volunteerId});

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    _restoreGates();
    if (!isAvailable) {
      _loading = false;
      _notify();
      return;
    }
    await Future.wait([_loadEvents(), _load()]);
  }

  /// My approved / postponed events that haven't ended (switcher).
  Future<void> _loadEvents() async {
    final repo = _events, uid = _actor?.uid;
    if (repo == null || uid == null) return;
    try {
      final r = await Future.wait([
        repo.fetchMine(uid: uid, tab: OrganizerTab.active, now: now),
        repo.fetchMine(uid: uid, tab: OrganizerTab.postponed, now: now),
      ]);
      _list = [for (final p in r) ...p.items]
        ..sort((a, b) {
          final c = a.startAt.compareTo(b.startAt);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
      _notify();
    } catch (_) {
      // The switcher just stays hidden.
    }
  }

  Future<void> _load() async {
    final repo = _repository;
    if (repo == null) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      final e = await repo.fetchEvent(_eventId);
      if (e == null) {
        throw const AppException('not-found', 'This event no longer exists.');
      }
      if (e.organizerId != _actor?.uid &&
          (_actor?.role.rank ?? 0) < UserRole.admin.rank) {
        throw const AppException(
          'permission-denied',
          'Only the organizer of this event can manage its volunteers.',
        );
      }
      _event = e;
      _team = await repo.fetchTeam(e);
      _loading = false;
      _notify();
      await _loadLive();
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
      _loading = false;
      _notify();
    }
  }

  /// On duty + scans today (extra reads, never blocks the list).
  Future<void> _loadLive() async {
    final repo = _repository, e = _event;
    if (repo == null || e == null || _team.isEmpty) {
      _onDuty = const {};
      _scans = const {};
      _notify();
      return;
    }
    try {
      final r = await Future.wait([
        repo.onDuty(e),
        repo.scansToday(e, [for (final a in _team) a.volunteerId]),
      ]);
      _onDuty = r[0] as Set<String>;
      _scans = r[1] as Map<String, int>;
      _notify();
    } catch (_) {
      // Figures stay at zero.
    }
  }

  Future<void> refresh() => _load();

  Future<void> select(String id) async {
    if (id == _eventId) return;
    _eventId = id;
    _event = _list.where((e) => e.id == id).firstOrNull;
    _team = const [];
    _filter = '';
    _restoreGates();
    _results = null;
    _query = '';
    await _load();
  }

  void setFilter(String q) {
    _filter = q;
    _notify();
  }

  void setGate(String g) {
    _gate = g;
    _notify();
  }

  /// Adds "Gate N" (next number) and selects it.
  void addGate() {
    if (!canAddGate) return;
    final list = gates;
    _gateList = VolunteerLogic.gates(list, 1);
    _gate = _gateList.last;
    _saveGates();
    _notify();
  }

  /// Deletes an empty gate. False = volunteers still work there.
  bool removeGate(String g) {
    if (!canRemoveGate(g)) return false;
    _gateList = [
      for (final x in gates)
        if (x != g) x,
    ];
    if (_gate == g) _gate = _gateList.first;
    _saveGates();
    _notify();
    return true;
  }

  void _restoreGates() {
    final saved = _prefs?.getStringList(PrefKeys.eventGates(_eventId));
    final valid = saved?.where(VolunteerLogic.isGate).toList() ?? const [];
    _gateList = valid.isEmpty ? VolunteerLogic.defaultGates : valid;
    _gate = _gateList.first;
  }

  void _saveGates() =>
      _prefs?.setStringList(PrefKeys.eventGates(_eventId), _gateList);

  /// Search box of "Add New Volunteer" (2+ characters).
  Future<void> search(String raw) async {
    final repo = _repository;
    final q = raw.trim();
    _query = q;
    _searchError = null;
    if (repo == null || q.length < 2) {
      _results = null;
      _searching = false;
      _notify();
      return;
    }
    _searching = true;
    _notify();
    try {
      final list = await repo.searchUsers(q);
      if (_query != q) return;
      _results = list;
    } catch (e, st) {
      if (_query != q) return;
      _results = const [];
      _searchError = ErrorMapper.map(e, st).message;
    }
    _searching = false;
    _notify();
  }

  Future<T> _run<T>(String id, Future<T> Function() action) async {
    if (_busy.contains(id)) throw const AppException('busy', 'Please wait…');
    _busy.add(id);
    _notify();
    try {
      return await action();
    } finally {
      _busy.remove(id);
      _notify();
    }
  }

  /// Make Volunteer / Assign to Event at the selected gate.
  Future<VolunteerAssignment> assign(UserModel u) {
    final repo = _repository, e = _event, actor = _actor;
    if (repo == null || e == null || actor == null) {
      throw const AppException('unavailable', 'Volunteers are unavailable.');
    }
    return _run(u.uid, () async {
      final a = await repo.assign(
        event: e,
        actor: actor,
        volunteer: u,
        gate: _gate,
      );
      _team = [..._team.where((x) => x.id != a.id), a];
      _results = [
        for (final r in _results ?? const <UserModel>[])
          r.uid == u.uid ? r.copyWith(role: UserRole.volunteer) : r,
      ];
      return a;
    });
  }

  Future<void> changeGate(VolunteerAssignment a, String gate) {
    final repo = _repository, e = _event, actor = _actor;
    if (repo == null || e == null || actor == null) return Future.value();
    return _run(a.id, () async {
      final moved = await repo.changeGate(
        event: e,
        actor: actor,
        assignment: a,
        gate: gate,
      );
      _team = [for (final x in _team) x.id == a.id ? moved : x];
    });
  }

  /// True when the volunteer may go back to Student after removal.
  Future<bool> canRevert(VolunteerAssignment a) async {
    final repo = _repository;
    if (repo == null) return false;
    try {
      return await repo.canRevert(a);
    } catch (_) {
      return false;
    }
  }

  Future<void> remove(VolunteerAssignment a, {required bool backToStudent}) {
    final repo = _repository, actor = _actor;
    if (repo == null || actor == null) return Future.value();
    return _run(a.id, () async {
      await repo.remove(actor: actor, a: a, backToStudent: backToStudent);
      _team = [
        for (final x in _team)
          if (x.id != a.id) x,
      ];
      if (backToStudent) {
        _results = [
          for (final r in _results ?? const <UserModel>[])
            r.uid == a.volunteerId ? r.copyWith(role: UserRole.student) : r,
        ];
      }
    });
  }

  /// After the performance page removed someone.
  void removedElsewhere(String assignmentId) {
    _team = [
      for (final x in _team)
        if (x.id != assignmentId) x,
    ];
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
