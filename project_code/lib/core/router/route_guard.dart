import '../../providers/auth_provider.dart';
import '../constants/enums.dart';
import '../constants/permissions.dart';
import 'route_names.dart';

/// Decides where a person may go. Pure function → easy to unit test.
///
/// Returns the path to redirect to, or `null` to allow [location].
/// Order matters (first matching rule wins):
/// 1. Unknown auth state → splash.
/// 2. Maintenance mode → maintenance page (Admin / Super Admin, plus the
///    login + forgot-password pages so staff can still sign in).
/// 3. Signed-out → only public pages; everything else → login.
///    First launch (onboarding not done yet) → onboarding first.
/// 4. Half-finished accounts → verify-email / complete-profile / blocked /
///    set-password (staff account on its temporary password).
/// 5. Signed-in → never see splash/login again; can't open another
///    role's private pages (e.g. a student typing `/a/dashboard` on web).
///    `/system/...` pages are for Admin + Super Admin only.
abstract final class RouteGuard {
  static String? redirect({
    required AuthStatus status,
    required UserRole? role,
    required String location,
    bool maintenance = false,
    bool onboardingDone = true,
  }) {
    String? go(String target) => location == target ? null : target;

    if (status == AuthStatus.unknown) return go(RouteNames.splash);

    final isStaff =
        status == AuthStatus.authenticated &&
        Permissions.bypassesMaintenance(role);
    if (maintenance && !isStaff) {
      if (status == AuthStatus.unauthenticated &&
          _staffEntry.contains(location)) {
        return null;
      }
      return go(RouteNames.maintenance);
    }

    switch (status) {
      case AuthStatus.unknown:
        return go(RouteNames.splash);
      case AuthStatus.unauthenticated:
        if (!onboardingDone) return go(RouteNames.onboarding);
        return RouteNames.publicRoutes.contains(location)
            ? null
            : RouteNames.login;
      case AuthStatus.emailNotVerified:
        return go(RouteNames.verifyEmail);
      case AuthStatus.profileIncomplete:
        return go(RouteNames.completeProfile);
      case AuthStatus.blocked:
        return go(RouteNames.blocked);
      case AuthStatus.passwordSetupRequired:
        return go(RouteNames.setPassword);
      case AuthStatus.authenticated:
        final myRole = role ?? UserRole.student;
        final home = RouteNames.homeFor(myRole);
        if (_entryOnly.contains(location) || location == '/') {
          return home;
        }
        if (RouteNames.isSystemPath(location) && !Permissions.isStaff(myRole)) {
          return home;
        }
        final owner = RouteNames.ownerOf(location);
        if (owner != null && owner != myRole) return home;
        return null;
    }
  }

  /// Pages a signed-out person may still open during maintenance.
  static const Set<String> _staffEntry = {
    RouteNames.login,
    RouteNames.forgotPassword,
    RouteNames.resetLinkSent,
  };

  /// Pages a fully signed-in person should never stay on.
  static const Set<String> _entryOnly = {
    RouteNames.splash,
    RouteNames.onboarding,
    RouteNames.login,
    RouteNames.register,
    RouteNames.verifyEmail,
    RouteNames.forgotPassword,
    RouteNames.resetLinkSent,
    RouteNames.completeProfile,
    RouteNames.blocked,
    RouteNames.setPassword,
    RouteNames.maintenance,
  };
}
