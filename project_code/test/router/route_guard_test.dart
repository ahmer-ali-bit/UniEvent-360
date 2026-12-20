import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/router/route_guard.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/providers/auth_provider.dart';

String? guard(
  AuthStatus s,
  String loc, {
  UserRole? role,
  bool maintenance = false,
  bool onboardingDone = true,
}) => RouteGuard.redirect(
  status: s,
  role: role,
  location: loc,
  maintenance: maintenance,
  onboardingDone: onboardingDone,
);

void main() {
  test('unknown → splash', () {
    expect(
      guard(AuthStatus.unknown, RouteNames.studentHome),
      RouteNames.splash,
    );
    expect(guard(AuthStatus.unknown, RouteNames.splash), isNull);
  });

  test('signed out → only public pages', () {
    expect(guard(AuthStatus.unauthenticated, RouteNames.login), isNull);
    expect(guard(AuthStatus.unauthenticated, RouteNames.register), isNull);
    expect(
      guard(AuthStatus.unauthenticated, RouteNames.studentHome),
      RouteNames.login,
    );
    expect(
      guard(AuthStatus.unauthenticated, RouteNames.event('e1')),
      RouteNames.login,
    );
  });

  test('half-finished accounts are held on their step', () {
    expect(
      guard(AuthStatus.emailNotVerified, RouteNames.studentHome),
      RouteNames.verifyEmail,
    );
    expect(
      guard(AuthStatus.profileIncomplete, RouteNames.login),
      RouteNames.completeProfile,
    );
    expect(
      guard(AuthStatus.blocked, RouteNames.studentHome),
      RouteNames.blocked,
    );
    expect(guard(AuthStatus.blocked, RouteNames.blocked), isNull);
    expect(
      guard(AuthStatus.passwordSetupRequired, RouteNames.adminDashboard),
      RouteNames.setPassword,
    );
    expect(
      guard(AuthStatus.passwordSetupRequired, RouteNames.setPassword),
      isNull,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.setPassword,
        role: UserRole.organizer,
      ),
      RouteNames.organizerDashboard,
    );
  });

  test('signed in → role home, never back to login', () {
    for (final role in UserRole.values) {
      expect(
        guard(AuthStatus.authenticated, RouteNames.login, role: role),
        RouteNames.homeFor(role),
      );
      expect(
        guard(AuthStatus.authenticated, RouteNames.homeFor(role), role: role),
        isNull,
      );
    }
  });

  test("can't open another role's pages, shared pages are fine", () {
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.adminDashboard,
        role: UserRole.student,
      ),
      RouteNames.studentHome,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.volunteerScan('e1'),
        role: UserRole.organizer,
      ),
      RouteNames.organizerDashboard,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.event('e1'),
        role: UserRole.volunteer,
      ),
      isNull,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.settings,
        role: UserRole.student,
      ),
      isNull,
    );
    expect(
      guard(AuthStatus.authenticated, RouteNames.search, role: UserRole.admin),
      isNull,
    );
  });

  test('/system pages: Admin + Super Admin only', () {
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.systemSettings,
        role: UserRole.admin,
      ),
      isNull,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.systemAudit,
        role: UserRole.superAdmin,
      ),
      isNull,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.systemSettings,
        role: UserRole.organizer,
      ),
      RouteNames.organizerDashboard,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.systemReportsExport,
        role: UserRole.student,
      ),
      RouteNames.studentHome,
    );
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.systemUserActivity('u1'),
        role: UserRole.volunteer,
      ),
      RouteNames.volunteerScanner,
    );
  });

  test(
    'maintenance blocks everyone except Admin / Super Admin (and the login page)',
    () {
      expect(
        guard(
          AuthStatus.authenticated,
          RouteNames.studentHome,
          role: UserRole.student,
          maintenance: true,
        ),
        RouteNames.maintenance,
      );
      expect(
        guard(
          AuthStatus.authenticated,
          RouteNames.organizerDashboard,
          role: UserRole.organizer,
          maintenance: true,
        ),
        RouteNames.maintenance,
      );
      expect(
        guard(
          AuthStatus.authenticated,
          RouteNames.adminDashboard,
          role: UserRole.admin,
          maintenance: true,
        ),
        isNull,
      );
      expect(
        guard(
          AuthStatus.authenticated,
          RouteNames.superOverview,
          role: UserRole.superAdmin,
          maintenance: true,
        ),
        isNull,
      );
      expect(
        guard(AuthStatus.unauthenticated, RouteNames.login, maintenance: true),
        isNull,
      );
      expect(
        guard(
          AuthStatus.unauthenticated,
          RouteNames.forgotPassword,
          maintenance: true,
        ),
        isNull,
      );
      expect(
        guard(
          AuthStatus.unauthenticated,
          RouteNames.resetLinkSent,
          maintenance: true,
        ),
        isNull,
      );
      expect(
        guard(
          AuthStatus.unauthenticated,
          RouteNames.register,
          maintenance: true,
        ),
        RouteNames.maintenance,
      );
      // Maintenance switched off → leave the maintenance page.
      expect(
        guard(
          AuthStatus.authenticated,
          RouteNames.maintenance,
          role: UserRole.student,
        ),
        RouteNames.studentHome,
      );
      expect(
        guard(AuthStatus.unauthenticated, RouteNames.maintenance),
        RouteNames.login,
      );
    },
  );

  test('first launch → onboarding before login / register', () {
    expect(
      guard(
        AuthStatus.unauthenticated,
        RouteNames.login,
        onboardingDone: false,
      ),
      RouteNames.onboarding,
    );
    expect(
      guard(
        AuthStatus.unauthenticated,
        RouteNames.register,
        onboardingDone: false,
      ),
      RouteNames.onboarding,
    );
    expect(
      guard(
        AuthStatus.unauthenticated,
        RouteNames.onboarding,
        onboardingDone: false,
      ),
      isNull,
    );
    // Already signed in (e.g. reinstall with a saved session) → skip it.
    expect(
      guard(
        AuthStatus.authenticated,
        RouteNames.onboarding,
        role: UserRole.student,
        onboardingDone: false,
      ),
      RouteNames.studentHome,
    );
  });
}
