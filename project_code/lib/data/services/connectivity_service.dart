import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

/// Tells the app whether it can actually reach the internet.
///
/// Wi-Fi/mobile being "connected" doesn't always mean internet works, so on
/// mobile we also do a tiny reachability check — only when the network
/// changes, or while offline (see ConnectivityProvider). No polling while
/// online → saves battery and data.
/// On Web the browser's online/offline state is used (no cross-site pings).
class ConnectivityService {
  ConnectivityService({Connectivity? connectivity, this.checker})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  /// Injected checker (tests). Null → the package singleton.
  final InternetConnection? checker;

  InternetConnection get _internet => checker ?? InternetConnection();

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  Future<bool> _verify(List<ConnectivityResult> results) async {
    if (!_hasNetwork(results)) return false;
    if (kIsWeb) return true;
    try {
      return await _internet.hasInternetAccess;
    } catch (_) {
      return true; // Don't show "offline" because the checker itself failed.
    }
  }

  /// One-time check. On mobile it asks the internet directly: right after
  /// Wi-Fi comes back, the OS network state can still say "none" (and the
  /// iOS Simulator often never updates it), which kept the app "offline".
  Future<bool> hasInternet() async {
    try {
      if (kIsWeb) return _hasNetwork(await _connectivity.checkConnectivity());
      return await _internet.hasInternetAccess;
    } catch (_) {
      return true;
    }
  }

  /// Emits `true`/`false` whenever reachability changes (distinct values).
  Stream<bool> get onStatusChange =>
      _connectivity.onConnectivityChanged.asyncMap(_verify).distinct();
}
