import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import '../utils/logger.dart';
import 'app_exception.dart';

/// Converts any error (Firebase, network, timeout…) into an [AppException]
/// with a friendly English message.
abstract final class ErrorMapper {
  static AppException map(Object error, [StackTrace? stack]) {
    if (error is AppException) {
      // Repositories already mapped this one, which means the real Firestore
      // code (failed-precondition, permission-denied, resource-exhausted…) is
      // still sitting in `cause`. Without this log the UI only ever shows
      // "unknown" and the actual reason is lost.
      final cause = error.cause;
      if (cause != null) {
        AppLogger.e(
          'Underlying cause of ${error.code}',
          error: cause,
          stackTrace: stack,
          tag: 'ErrorMapper',
        );
      }
      return error;
    }
    AppLogger.e(
      'Mapped error',
      error: error,
      stackTrace: stack,
      tag: 'ErrorMapper',
    );
    if (error is FirebaseAuthException) return _auth(error);
    if (error is FirebaseException) return fromFirebase(error);
    if (error is SocketException) return AppException.network();
    if (error is TimeoutException) {
      return AppException(
        'timeout',
        'The request timed out. Please try again.',
        cause: error,
      );
    }
    if (error is FormatException) {
      return AppException(
        'format',
        'Received invalid data. Please try again.',
        cause: error,
      );
    }
    return AppException.unknown(error);
  }

  /// Maps a [FirebaseException] (Firestore / Core) by its code.
  static AppException fromFirebase(FirebaseException e) {
    if (e is FirebaseAuthException) return _auth(e);
    final msg = switch (e.code) {
      'permission-denied' => "You don't have permission to do this.",
      'unavailable' =>
        'Service is temporarily unavailable. Check your internet and try again.',
      'not-found' => 'The requested item was not found.',
      'already-exists' => 'This item already exists.',
      'resource-exhausted' =>
        'Daily free limit reached. Please try again later.',
      'deadline-exceeded' => 'The request timed out. Please try again.',
      'cancelled' => 'The operation was cancelled.',
      'failed-precondition' =>
        'This action is not allowed right now. Please refresh and try again.',
      'aborted' => 'Too many people are doing this at once. Please try again.',
      'unauthenticated' => 'Your session has expired. Please log in again.',
      'invalid-argument' =>
        'Some information is invalid. Please check and try again.',
      'out-of-range' => 'A value is out of the allowed range.',
      _ => 'Something went wrong (${e.code}). Please try again.',
    };
    return AppException(e.code, msg, cause: e);
  }

  static AppException _auth(FirebaseAuthException e) {
    final msg = switch (e.code) {
      'wrong-password' ||
      'invalid-credential' ||
      'INVALID_LOGIN_CREDENTIALS' => 'Incorrect email or password.',
      'user-not-found' => 'No account found with this email.',
      'email-already-in-use' => 'An account already exists with this email.',
      'invalid-email' => 'Please enter a valid email address.',
      'weak-password' =>
        'Password is too weak. Use 8+ characters with letters, numbers and symbols.',
      'user-disabled' =>
        'This account has been suspended. Please contact support.',
      'too-many-requests' =>
        'Too many attempts. Please wait a few minutes and try again.',
      'network-request-failed' =>
        'No internet connection. Please check your network and try again.',
      'operation-not-allowed' => 'This sign-in method is not enabled.',
      'requires-recent-login' => 'For security, please log in again and retry.',
      'account-exists-with-different-credential' =>
        'This email is already registered with a different sign-in method.',
      'expired-action-code' =>
        'This link has expired. Please request a new one.',
      'invalid-action-code' => 'This link is invalid or was already used.',
      'user-mismatch' => 'This credential belongs to a different user.',
      'credential-already-in-use' =>
        'This account is already linked to another user.',
      _ => e.message ?? 'Authentication failed. Please try again.',
    };
    return AppException(e.code, msg, cause: e);
  }
}
