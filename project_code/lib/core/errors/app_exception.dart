/// The only exception type the UI should ever see.
/// Repositories/services catch low-level errors and throw this instead.
class AppException implements Exception {
  const AppException(this.code, this.message, {this.cause});

  /// Machine-readable code (e.g. `permission-denied`, `network`, `validation`).
  final String code;

  /// Friendly English message safe to show in a toast.
  final String message;

  /// Original error (for logs only).
  final Object? cause;

  factory AppException.network() => const AppException(
    'network',
    'No internet connection. Please check your network and try again.',
  );

  factory AppException.unknown([Object? cause]) => AppException(
    'unknown',
    'Something went wrong. Please try again.',
    cause: cause,
  );

  factory AppException.validation(String message) =>
      AppException('validation', message);

  factory AppException.notFound([String what = 'Item']) =>
      AppException('not-found', '$what not found.');

  factory AppException.permission() => const AppException(
    'permission-denied',
    "You don't have permission to do this.",
  );

  /// Includes [cause] so a mapped-once-then-mapped-again error still shows
  /// what actually went wrong. Every logger in this app prints errors through
  /// toString(), so without this the real Firebase/Dart error is invisible.
  @override
  String toString() => cause == null
      ? 'AppException($code): $message'
      : 'AppException($code): $message <- $cause';
}
