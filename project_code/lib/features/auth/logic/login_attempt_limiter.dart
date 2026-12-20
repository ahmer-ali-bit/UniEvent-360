/// Client-side brute-force brake for the login button:
/// after [maxFailures] wrong attempts in a row the button is locked for
/// [cooldown]. (Firebase also blocks abuse on the server with
/// `too-many-requests`; this just gives a clear, friendly UX.)
class LoginAttemptLimiter {
  LoginAttemptLimiter({
    this.maxFailures = 5,
    this.cooldown = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final int maxFailures;
  final Duration cooldown;
  final DateTime Function() _now;

  int _failures = 0;
  DateTime? _lockedUntil;

  int get failures => _failures;

  /// Seconds left in the cooldown (0 when the button may be used).
  int get secondsLeft {
    final until = _lockedUntil;
    if (until == null) return 0;
    final left = until.difference(_now()).inMilliseconds;
    if (left <= 0) {
      _lockedUntil = null;
      _failures = 0;
      return 0;
    }
    return (left / 1000).ceil();
  }

  bool get isLocked => secondsLeft > 0;

  /// Call after a wrong email/password. Returns true when this failure
  /// started a cooldown.
  bool recordFailure() {
    _failures++;
    if (_failures >= maxFailures) {
      _lockedUntil = _now().add(cooldown);
      return true;
    }
    return false;
  }

  /// Call after a successful sign-in.
  void reset() {
    _failures = 0;
    _lockedUntil = null;
  }
}
