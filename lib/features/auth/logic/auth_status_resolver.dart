import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';

/// The few facts about the Firebase Auth user that decide the auth status.
/// (A plain class instead of Firebase's `User` → easy to unit test.)
class AuthUserInfo {
  const AuthUserInfo({
    required this.uid,
    required this.email,
    required this.emailVerified,
    required this.isPasswordAccount,
    this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String email;
  final bool emailVerified;

  /// Signed up with email + password (Google accounts are always verified).
  final bool isPasswordAccount;
  final String? displayName;
  final String? photoUrl;
}

/// Pure function: Firebase user + Firestore profile → [AuthStatus].
///
/// Order (first match wins):
/// 1. nobody signed in            → unauthenticated
/// 2. profile not loaded yet      → unknown (keep showing the splash)
/// 3. email account not verified  → emailNotVerified. Staff accounts
///    created by an Admin (M29) verify before setting their password;
///    older staff accounts that already set one are not locked out
/// 4. no profile document         → profileIncomplete
/// 5. profile deactivated         → blocked
/// 6. still on the temp password  → passwordSetupRequired (M29)
/// 7. otherwise                   → authenticated
AuthStatus resolveAuthStatus({
  required AuthUserInfo? user,
  required bool docLoaded,
  UserModel? doc,
}) {
  if (user == null) return AuthStatus.unauthenticated;
  if (!docLoaded) return AuthStatus.unknown;
  if (user.isPasswordAccount &&
      !user.emailVerified &&
      (!(doc?.isStaffCreated ?? false) || (doc?.mustChangePassword ?? false))) {
    return AuthStatus.emailNotVerified;
  }
  if (doc == null) return AuthStatus.profileIncomplete;
  if (!doc.isActive) return AuthStatus.blocked;
  if (doc.mustChangePassword) return AuthStatus.passwordSetupRequired;
  return AuthStatus.authenticated;
}
