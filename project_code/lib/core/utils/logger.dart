import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Tiny logger. Prints only in debug/profile builds. Never use `print`.
abstract final class AppLogger {
  static void d(String message, {String tag = 'APP'}) =>
      _log('🐛', tag, message);
  static void i(String message, {String tag = 'APP'}) =>
      _log('ℹ️', tag, message);
  static void w(String message, {String tag = 'APP'}) =>
      _log('⚠️', tag, message);

  static void e(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String tag = 'APP',
  }) {
    if (kReleaseMode) return;
    developer.log(
      '❌ $message',
      name: tag,
      error: error,
      stackTrace: stackTrace,
      level: 1000,
    );
  }

  static void _log(String emoji, String tag, String message) {
    if (kReleaseMode) return;
    developer.log('$emoji $message', name: tag);
  }
}
