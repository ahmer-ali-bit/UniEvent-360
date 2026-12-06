import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../data/models/app_settings.dart';
import '../data/models/audit_log_model.dart';
import '../data/repositories/settings_repository.dart';
import '../features/settings/logic/settings_logic.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';

/// M32 — System Settings editor. Keeps a draft on top of the live
/// settings ([SettingsProvider], no extra reads), validates every field
/// and saves all changes in one audited batch.
class SettingsEditorProvider extends ChangeNotifier {
  SettingsEditorProvider({
    required this._auth,
    required SettingsRepository? repository,
    required this._settings,
  }) : _repo = repository {
    _base = _draft = _settings.settings;
    _settings.addListener(_onRemote);
  }

  final AuthProvider _auth;
  final SettingsRepository? _repo;
  final SettingsProvider _settings;

  AppSettings _base = AppSettings.defaults;
  AppSettings _draft = AppSettings.defaults;

  /// Typed text that is not a valid number yet.
  final Map<SettingField, String> _text = {};
  String _reason = '';
  bool _saving = false;
  bool _remoteChanged = false;
  bool _disposed = false;
  int _version = 0;

  /// Saved settings.
  AppSettings get base => _base;

  /// Settings with the unsaved edits.
  AppSettings get draft => _draft;
  bool get saving => _saving;

  /// Someone else saved while this user had unsaved edits.
  bool get remoteChanged => _remoteChanged;

  /// Bumped when the fields must show new values (discard / remote save).
  int get version => _version;

  /// Reason typed when switching the payment mode (pre-fills the review).
  String get reason => _reason;

  String textOf(SettingField f) => _text[f] ?? '${f.of(_draft)}';

  Map<SettingField, String> get errors => {
    for (final f in SettingField.values) f: ?_error(f),
  };

  String? _error(SettingField f) {
    final t = _text[f];
    if (t == null) return SettingsLogic.rangeError(f, f.of(_draft));
    return SettingsLogic.numberError(f, t) ?? 'Enter a number';
  }

  List<SettingChange> get changes => SettingsLogic.diff(_base, _draft);
  bool get dirty => _text.isNotEmpty || changes.isNotEmpty;
  bool get canSave =>
      _repo != null && !_saving && changes.isNotEmpty && errors.isEmpty;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ───────────────────────── Edits ─────────────────────────

  void setNumber(SettingField f, String text) {
    final v = int.tryParse(text.trim());
    if (v != null && SettingsLogic.rangeError(f, v) == null) {
      _text.remove(f);
      _draft = f.apply(_draft, v);
    } else {
      _text[f] = text;
    }
    _notify();
  }

  void setMode(PaymentMode mode, {String? reason}) {
    _draft = _draft.copyWith(paymentMode: mode);
    if (reason != null) _reason = reason.trim();
    _notify();
  }

  void setRegistration(bool v) {
    _draft = _draft.copyWith(registrationOpen: v);
    _notify();
  }

  void setMaintenance(bool v) {
    _draft = _draft.copyWith(maintenanceMode: v);
    _notify();
  }

  void setCriticalAlerts(bool v) {
    _draft = _draft.copyWith(criticalAlerts: v);
    _notify();
  }

  void discard() {
    _draft = _base;
    _text.clear();
    _reason = '';
    _remoteChanged = false;
    _version++;
    _notify();
  }

  // ───────────────────────── Save ─────────────────────────

  /// Throws `AppException` (bad reason, invalid value, rules, network).
  Future<void> save(String reason) async {
    final error = SettingsLogic.reasonError(reason);
    if (error != null) throw AppException.validation(error);
    final repo = _repo;
    final u = _auth.user;
    if (repo == null || u == null) throw AppException.permission();
    if (!canSave) return;
    _saving = true;
    _notify();
    try {
      final next = _draft;
      await repo.update(
        next,
        AuditActor(uid: u.uid, name: u.name, role: u.role),
        previous: _base,
        reason: reason.trim(),
      );
      _base = next;
      _reason = '';
      _remoteChanged = false;
    } finally {
      _saving = false;
      _notify();
    }
  }

  /// Live update from Firestore. Unsaved edits are kept on top of the
  /// new values.
  void _onRemote() {
    final s = _settings.settings;
    if (SettingsLogic.changes(_base, s).$2.isEmpty) {
      final stamped = s != _base;
      _base = s;
      if (stamped) _notify();
      return;
    }
    if (!dirty) {
      _base = s;
      _draft = s;
    } else {
      final (_, edits) = SettingsLogic.changes(_base, _draft);
      _base = s;
      _draft = AppSettings.fromMap({...s.toMap(), ...edits});
      _remoteChanged = true;
    }
    _version++;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.removeListener(_onRemote);
    super.dispose();
  }
}
