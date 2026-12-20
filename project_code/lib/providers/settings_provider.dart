import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/logger.dart';
import '../data/models/app_settings.dart';
import '../data/repositories/settings_repository.dart';

/// Listens to settings ONCE for the whole app (1 listener = minimal reads).
///
/// - `settings/public` is always watched (allowed without login).
/// - `settings/app` is watched only while someone is signed in
///   ([signedInChanges] emits true/false), because rules require login.
/// Until data arrives (or if Firebase is unavailable) defaults are used.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(
    this._repo, {
    Stream<bool>? signedInChanges,
    bool enabled = true,
  }) {
    if (!enabled) {
      _loaded = true;
      return;
    }
    _publicSub = _repo.publicStream().listen(_onPublic, onError: _onError);
    _authSub = signedInChanges?.distinct().listen(_onSignedIn);
  }

  final SettingsRepository _repo;
  StreamSubscription<PublicSettings>? _publicSub;
  StreamSubscription<AppSettings>? _appSub;
  StreamSubscription<bool>? _authSub;

  AppSettings _settings = AppSettings.defaults;
  PublicSettings _public = PublicSettings.defaults;
  bool _loaded = false;

  AppSettings get settings => _settings;
  PublicSettings get publicSettings => _public;

  /// True after the first public snapshot, or at once without Firebase.
  bool get isLoaded => _loaded;

  /// Maintenance flag from whichever doc we can read.
  bool get maintenanceMode => _public.maintenanceMode;
  bool get registrationOpen => _public.registrationOpen;

  void _onPublic(PublicSettings value) {
    _public = value;
    _loaded = true;
    notifyListeners();
  }

  void _onSignedIn(bool signedIn) {
    _appSub?.cancel();
    _appSub = null;
    if (signedIn) {
      _appSub = _repo.stream().listen((value) {
        _settings = value;
        notifyListeners();
      }, onError: _onError);
    } else if (_settings != AppSettings.defaults) {
      _settings = AppSettings.defaults;
      notifyListeners();
    }
  }

  void _onError(Object error) {
    AppLogger.w('Settings stream error: $error', tag: 'Settings');
    if (!_loaded) {
      _loaded = true;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _publicSub?.cancel();
    _appSub?.cancel();
    _authSub?.cancel();
    super.dispose();
  }
}
