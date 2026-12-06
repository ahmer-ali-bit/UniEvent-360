import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/services/connectivity_service.dart';

/// App-wide online/offline state (drives the global offline banner).
///
/// * Going ONLINE shows at once.
/// * Going OFFLINE must last [offlineGrace] and be re-confirmed first —
///   phones often report "no network" for a moment at launch or while
///   switching Wi-Fi ↔ mobile data (this used to flash over the splash).
/// * While offline, the internet is re-checked every [offlineRecheck], so
///   the banner hides even if the OS never sends a "back online" event.
///   (Online → no polling at all, so no battery/data cost.)
class ConnectivityProvider extends ChangeNotifier {
  ConnectivityProvider(this._service) {
    _init();
  }

  static const Duration offlineGrace = Duration(seconds: 3);
  static const Duration offlineRecheck = Duration(seconds: 5);

  final ConnectivityService _service;
  StreamSubscription<bool>? _sub;
  Timer? _confirm;
  Timer? _recheck;
  bool _isOnline = true;
  bool _disposed = false;

  bool get isOnline => _isOnline;

  Future<void> _init() async {
    _onSignal(await _service.hasInternet());
    if (_disposed) return;
    _sub = _service.onStatusChange.listen(_onSignal, onError: (_) {});
  }

  void _onSignal(bool online) {
    if (online) {
      _confirm?.cancel();
      _set(true);
      return;
    }
    if (!_isOnline || (_confirm?.isActive ?? false)) return;
    _confirm = Timer(offlineGrace, () async {
      if (!await _service.hasInternet()) _set(false);
    });
  }

  /// One re-check at a time; the next is scheduled only after it finishes.
  void _scheduleRecheck() {
    _recheck?.cancel();
    _recheck = Timer(offlineRecheck, () async {
      final online = await _service.hasInternet();
      if (online) {
        _set(true);
      } else if (!_disposed && !_isOnline) {
        _scheduleRecheck();
      }
    });
  }

  /// Manual re-check (e.g. a "Retry" button).
  Future<bool> refresh() async {
    final online = await _service.hasInternet();
    _confirm?.cancel();
    _set(online);
    return online;
  }

  void _set(bool value) {
    if (_disposed || value == _isOnline) return;
    _isOnline = value;
    if (value) {
      _recheck?.cancel();
    } else {
      _scheduleRecheck();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _confirm?.cancel();
    _recheck?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
