import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'user_agent_stub.dart'
    if (dart.library.js_interop) 'user_agent_web.dart';

/// M30 — "iOS 18.2 · v1.0.0 (1)" or "Chrome · Web (macOS) · v1.0.0",
/// saved as `meta.device` in every audit log. Read once at start-up
/// (free, on-device, no native plugin).
abstract final class DeviceMeta {
  static String? _label;

  /// Null until [load] finished (or when the device can't tell).
  static String? get label => _label;

  @visibleForTesting
  static set label(String? v) => _label = v;

  /// Never throws: a missing plugin (tests) simply leaves [label] null.
  static Future<void> load() async {
    try {
      final app = await PackageInfo.fromPlatform();
      final platform = defaultTargetPlatform;
      final (model, os) = kIsWeb
          ? (browser(userAgent() ?? ''), 'Web (${osName(platform)})')
          : ('', nativeOs(platform, Platform.operatingSystemVersion));
      _label = format(model, os, app.version, app.buildNumber);
    } catch (_) {
      _label = null;
    }
  }

  /// Browser name from a user agent (order matters: Edge and Opera also
  /// say "Chrome", Chrome also says "Safari").
  static String browser(String ua) {
    const names = [
      ('Edg', 'Edge'),
      ('OPR/', 'Opera'),
      ('SamsungBrowser', 'Samsung Internet'),
      ('Firefox/', 'Firefox'),
      ('FxiOS', 'Firefox'),
      ('CriOS', 'Chrome'),
      ('Chrome/', 'Chrome'),
      ('Safari/', 'Safari'),
    ];
    for (final (key, name) in names) {
      if (ua.contains(key)) return name;
    }
    return 'Browser';
  }

  static String osName(TargetPlatform p) => switch (p) {
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.linux => 'Linux',
    TargetPlatform.fuchsia => 'Fuchsia',
  };

  /// "iOS 18.2" from "Version 18.2 (Build 22C150)". Android only reports
  /// a kernel string here, so it stays "Android".
  static String nativeOs(TargetPlatform p, String raw) {
    final name = osName(p);
    if (p != TargetPlatform.iOS && p != TargetPlatform.macOS) return name;
    final v = RegExp(r'\d+(\.\d+)*').firstMatch(raw)?.group(0);
    return v == null ? name : '$name $v';
  }

  /// Model · OS · app version (empty parts are skipped).
  static String format(String model, String os, String version, String build) {
    final v = version.isEmpty
        ? ''
        : build.isEmpty || build == version
        ? 'v$version'
        : 'v$version ($build)';
    return [model.trim(), os.trim(), v].where((s) => s.isNotEmpty).join(' · ');
  }
}
