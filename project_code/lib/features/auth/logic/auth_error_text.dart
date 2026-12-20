import '../../../core/errors/error_mapper.dart';

/// Turns any error thrown by an auth action into one friendly sentence
/// for a toast. (`StateError` = Firebase not configured on this build.)
String authErrorText(Object error, [StackTrace? stack]) {
  if (error is StateError) {
    return 'Sign-in is not available in this build (Firebase not set up).';
  }
  return ErrorMapper.map(error, stack).message;
}

/// True for "wrong email or password" style errors — these count towards
/// the login cooldown.
bool isCredentialError(Object error) {
  final code = ErrorMapper.map(error).code;
  return const {
    'wrong-password',
    'invalid-credential',
    'INVALID_LOGIN_CREDENTIALS',
    'user-not-found',
  }.contains(code);
}
