import 'package:material_ui/material_ui.dart';

import '../constants/enums.dart';
import '../theme/app_colors.dart';
import 'route_names.dart';

/// One bottom-nav / sidebar tab of a role shell.
class RoleTab {
  const RoleTab({
    required this.path,
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.description = '',
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData activeIcon;

  /// Subtitle in menus (Profile → System).
  final String description;
}

/// The tab list of every role (Context Section 6). Single source of truth
/// for the router branches, the bottom nav, the rail and the web sidebar.
abstract final class RoleTabs {
  static const student = [
    RoleTab(
      path: RouteNames.studentHome,
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      description: 'Featured, trending and recommended campus events.',
    ),
    RoleTab(
      path: RouteNames.studentExplore,
      label: 'Explore',
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore_rounded,
      description:
          'Browse all events by category, date and venue — list or map view.',
    ),
    RoleTab(
      path: RouteNames.studentTickets,
      label: 'Tickets',
      icon: Icons.confirmation_number_outlined,
      activeIcon: Icons.confirmation_number_rounded,
      description: 'Your QR ticket wallet.',
    ),
    RoleTab(
      path: RouteNames.studentBookmarks,
      label: 'Saved',
      icon: Icons.bookmark_border_rounded,
      activeIcon: Icons.bookmark_rounded,
      description: 'Events you bookmarked and your interests.',
    ),
    RoleTab(
      path: RouteNames.studentProfile,
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      description: 'Your profile and settings.',
    ),
  ];

  static const volunteer = [
    RoleTab(
      path: RouteNames.volunteerScanner,
      label: 'Scanner',
      icon: Icons.qr_code_scanner_rounded,
      activeIcon: Icons.qr_code_scanner_rounded,
      description: 'Scan and verify tickets at the gate.',
    ),
    RoleTab(
      path: RouteNames.volunteerAttendance,
      label: 'Attendance',
      icon: Icons.groups_outlined,
      activeIcon: Icons.groups_rounded,
      description: 'Live check-in count of your event.',
    ),
    RoleTab(
      path: RouteNames.volunteerDuty,
      label: 'Duty',
      icon: Icons.badge_outlined,
      activeIcon: Icons.badge_rounded,
      description: 'Check in and out of your duty.',
    ),
    RoleTab(
      path: RouteNames.volunteerProfile,
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      description: 'Your profile and settings.',
    ),
  ];

  static const organizer = [
    RoleTab(
      path: RouteNames.organizerDashboard,
      label: 'Dashboard',
      icon: Icons.space_dashboard_outlined,
      activeIcon: Icons.space_dashboard_rounded,
      description: 'Your events at a glance.',
    ),
    RoleTab(
      path: RouteNames.organizerCreate,
      label: 'Create',
      icon: Icons.add_circle_outline_rounded,
      activeIcon: Icons.add_circle_rounded,
      description: 'Create and edit events.',
    ),
    RoleTab(
      path: RouteNames.organizerBookings,
      label: 'Bookings',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
      description: 'Tickets, inventory and refunds.',
    ),
    RoleTab(
      path: RouteNames.organizerReports,
      label: 'Reports',
      icon: Icons.insights_outlined,
      activeIcon: Icons.insights_rounded,
      description: 'Sales and attendance analytics.',
    ),
    RoleTab(
      path: RouteNames.organizerProfile,
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      description: 'Your profile and settings.',
    ),
  ];

  static const admin = [
    RoleTab(
      path: RouteNames.adminDashboard,
      label: 'Dashboard',
      icon: Icons.space_dashboard_outlined,
      activeIcon: Icons.space_dashboard_rounded,
      description: 'Platform monitoring and reports.',
    ),
    RoleTab(
      path: RouteNames.adminApprovals,
      label: 'Approvals',
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check_rounded,
      description: 'Review and approve events.',
    ),
    RoleTab(
      path: RouteNames.adminVenues,
      label: 'Venues',
      icon: Icons.location_city_outlined,
      activeIcon: Icons.location_city_rounded,
      description: 'Manage campus venues.',
    ),
    RoleTab(
      path: RouteNames.adminUsers,
      label: 'Users',
      icon: Icons.manage_accounts_outlined,
      activeIcon: Icons.manage_accounts_rounded,
      description: 'Promote and manage organizers.',
    ),
    RoleTab(
      path: RouteNames.adminProfile,
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      description: 'Your profile and settings.',
    ),
  ];

  static const superAdmin = [
    RoleTab(
      path: RouteNames.superOverview,
      label: 'Overview',
      icon: Icons.dashboard_customize_outlined,
      activeIcon: Icons.dashboard_customize_rounded,
      description: 'System health at a glance.',
    ),
    RoleTab(
      path: RouteNames.superApprovals,
      label: 'Approvals',
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check_rounded,
      description: 'University events + every event on campus.',
    ),
    RoleTab(
      path: RouteNames.superUsers,
      label: 'Users',
      icon: Icons.admin_panel_settings_outlined,
      activeIcon: Icons.admin_panel_settings_rounded,
      description: 'Create and manage admins.',
    ),
    RoleTab(
      path: RouteNames.superAudit,
      label: 'Audit',
      icon: Icons.policy_outlined,
      activeIcon: Icons.policy_rounded,
      description: 'Audit logs and security.',
    ),
    RoleTab(
      path: RouteNames.superSettings,
      label: 'Settings',
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
      description: 'Payment mode, limits and policies.',
    ),
  ];

  /// M02 — every user's Live Chat + issue reports (Admin AND Super Admin).
  static const supportInbox = RoleTab(
    path: RouteNames.systemSupport,
    label: 'Support inbox',
    icon: Icons.support_agent_outlined,
    activeIcon: Icons.support_agent_rounded,
    description: 'Live chats and issue reports from users.',
  );

  /// Extra "System" links (not tabs) — pushed above the shell.
  /// Admin shares every system power with the Super Admin (see
  /// `Permissions`), so Admin gets links to the same screens. Super Admin
  /// already has Audit / Settings as tabs.
  /// Shown in: web sidebar "SYSTEM" section, tablet rail menu, and the
  /// Profile page (M02) on phones.
  static const adminSystemLinks = [
    supportInbox,
    RoleTab(
      path: RouteNames.systemSettings,
      label: 'System settings',
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
      description: 'Payment mode, limits and policies.',
    ),
    RoleTab(
      path: RouteNames.systemAudit,
      label: 'Audit logs',
      icon: Icons.policy_outlined,
      activeIcon: Icons.policy_rounded,
      description: 'Who changed what, and when.',
    ),
    RoleTab(
      path: RouteNames.systemAnalytics,
      label: 'System analytics',
      icon: Icons.analytics_outlined,
      activeIcon: Icons.analytics_rounded,
      description: 'System-wide analytics.',
    ),
    RoleTab(
      path: RouteNames.systemReportsExport,
      label: 'Export reports',
      icon: Icons.file_download_outlined,
      activeIcon: Icons.file_download_rounded,
      description: 'Download PDF / CSV reports.',
    ),
  ];

  static const superAdminSystemLinks = [
    supportInbox,
    RoleTab(
      path: RouteNames.superAdminScopes,
      label: 'Admin scopes',
      icon: Icons.account_tree_outlined,
      activeIcon: Icons.account_tree_rounded,
      description: 'Which department or faculty each admin approves.',
    ),
    RoleTab(
      path: RouteNames.systemAnalytics,
      label: 'System analytics',
      icon: Icons.analytics_outlined,
      activeIcon: Icons.analytics_rounded,
      description: 'System-wide analytics.',
    ),
    RoleTab(
      path: RouteNames.systemReportsExport,
      label: 'Export reports',
      icon: Icons.file_download_outlined,
      activeIcon: Icons.file_download_rounded,
      description: 'Download PDF / CSV reports.',
    ),
  ];

  static List<RoleTab> systemLinksOf(UserRole role) => switch (role) {
    UserRole.admin => adminSystemLinks,
    UserRole.superAdmin => superAdminSystemLinks,
    _ => const [],
  };

  static List<RoleTab> of(UserRole role) => switch (role) {
    UserRole.student => student,
    UserRole.volunteer => volunteer,
    UserRole.organizer => organizer,
    UserRole.admin => admin,
    UserRole.superAdmin => superAdmin,
  };

  static Color colorOf(UserRole role) => switch (role) {
    UserRole.student => AppColors.roleStudent,
    UserRole.volunteer => AppColors.roleVolunteer,
    UserRole.organizer => AppColors.roleOrganizer,
    UserRole.admin => AppColors.roleAdmin,
    UserRole.superAdmin => AppColors.roleSuperAdmin,
  };
}
