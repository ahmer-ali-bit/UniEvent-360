import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/event_model.dart';
import '../../data/models/user_model.dart';
import '../../data/models/venue_model.dart';
import '../../data/models/volunteer_models.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/analytics/screens/admin_analytics_screen.dart';
import '../../features/analytics/screens/admin_report_screen.dart';
import '../../features/analytics/screens/system_analytics_screen.dart';
import '../../features/approvals/screens/admin_dashboard_screen.dart';
import '../../features/approvals/screens/approvals_screen.dart';
import '../../features/approvals/screens/event_review_screen.dart';
import '../../features/attendance/screens/live_attendance_screen.dart';
import '../../features/audit/screens/audit_logs_screen.dart';
import '../../features/auth/screens/blocked_screen.dart';
import '../../features/auth/screens/complete_profile_screen.dart';
import '../../features/auth/screens/forgot_password_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/onboarding_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/auth/screens/reset_link_sent_screen.dart';
import '../../features/auth/screens/set_password_screen.dart';
import '../../features/auth/screens/verify_email_screen.dart';
import '../../features/booking/screens/booking_screen.dart';
import '../../features/booking/screens/payment_result_screen.dart';
import '../../features/booking/screens/payment_screen.dart';
import '../../features/booking/screens/payout_accounts_screen.dart';
import '../../features/booking/screens/select_tickets_screen.dart';
import '../../features/booking/screens/verify_payments_screen.dart';
import '../../features/bookmarks/screens/saved_events_screen.dart';
import '../../features/certificates/screens/certificate_screen.dart';
import '../../features/certificates/screens/my_certificates_screen.dart';
import '../../features/dev/widget_gallery_screen.dart';
import '../../features/discovery/logic/search_filter_state.dart';
import '../../features/discovery/screens/search_screen.dart';
import '../../features/discovery/screens/student_home_screen.dart';
import '../../features/duty/screens/duty_screen.dart';
import '../../features/event_details/logic/event_details_logic.dart';
import '../../features/event_details/screens/event_details_screen.dart';
import '../../features/event_details/screens/gallery_viewer_screen.dart';
import '../../features/event_details/screens/speaker_detail_screen.dart';
import '../../features/events/screens/drafts_screen.dart';
import '../../features/events/screens/event_form_screen.dart';
import '../../features/events/screens/event_preview_screen.dart';
import '../../features/events/screens/event_status_screen.dart';
import '../../features/events/screens/organizer_dashboard_screen.dart';
import '../../features/feedback/screens/rate_event_screen.dart';
import '../../features/inventory/screens/event_bookings_screen.dart';
import '../../features/inventory/screens/inventory_screen.dart';
import '../../features/inventory/screens/refund_screen.dart';
import '../../features/inventory/screens/walk_in_screen.dart';
import '../../features/lifecycle/screens/cancel_event_screen.dart';
import '../../features/lifecycle/screens/postpone_event_screen.dart';
import '../../features/maps/screens/map_picker_screen.dart';
import '../../features/maps/screens/venue_map_screen.dart';
import '../../features/notifications/screens/notification_center_screen.dart';
import '../../features/profile/screens/change_password_screen.dart';
import '../../features/profile/screens/delete_account_screen.dart';
import '../../features/profile/screens/edit_profile_screen.dart';
import '../../features/profile/screens/interests_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/profile/screens/settings_screen.dart';
import '../../features/qa/screens/qa_moderation_screen.dart';
import '../../features/qa/screens/qa_screen.dart';
import '../../features/reports/screens/event_report_screen.dart';
import '../../features/reports/screens/reports_export_screen.dart';
import '../../features/reports/screens/reports_screen.dart';
import '../../features/scanner/screens/scan_history_screen.dart';
import '../../features/scanner/screens/scanner_screen.dart';
import '../../features/scanner/screens/volunteer_home_screen.dart';
import '../../features/settings/screens/system_settings_screen.dart';
import '../../features/shell/adaptive_shell.dart';
import '../../features/shell/animated_branch_container.dart';
import '../../features/shell/boot_splash_screen.dart';
import '../../features/shell/maintenance_screen.dart';
import '../../features/shell/page_frame.dart';
import '../../features/support/screens/contact_support_screen.dart';
import '../../features/support/screens/help_support_screen.dart';
import '../../features/support/screens/live_chat_screen.dart';
import '../../features/support/screens/report_issue_screen.dart';
import '../../features/support/screens/support_inbox_screen.dart';
import '../../features/support/screens/support_thread_screen.dart';
import '../../features/tickets/screens/my_tickets_screen.dart';
import '../../features/tickets/screens/ticket_detail_screen.dart';
import '../../features/users/screens/admin_scopes_screen.dart';
import '../../features/users/screens/all_organizers_screen.dart';
import '../../features/users/screens/super_overview_screen.dart';
import '../../features/users/screens/user_activity_screen.dart';
import '../../features/users/screens/user_management_screen.dart';
import '../../features/venues/screens/venue_form_screen.dart';
import '../../features/venues/screens/venues_screen.dart';
import '../../features/volunteers/screens/volunteer_performance_screen.dart';
import '../../features/volunteers/screens/volunteers_screen.dart';
import '../../features/waitlist/screens/my_waitlist_screen.dart';
import '../../providers/auth_provider.dart';
import '../../providers/map_picker_provider.dart';
import '../../providers/settings_provider.dart';
import '../constants/enums.dart';
import '../constants/pref_keys.dart';
import '../widgets/widgets.dart';
import 'app_page_transitions.dart';
import 'role_tabs.dart';
import 'route_guard.dart';
import 'route_names.dart';

/// The whole navigation map of the app (go_router).
///
/// - `refreshListenable`: whenever auth or settings change, `redirect` runs
///   again → login/logout/maintenance move the user automatically.
/// - 5 role shells (`StatefulShellRoute`) keep each tab's state alive.
/// - Shared pages are top-level routes → they open ABOVE the shell
///   (full screen, no bottom bar), like a normal "push".
class AppRouter {
  AppRouter({required this.auth, required this.settings, this.prefs});

  final AuthProvider auth;
  final SettingsProvider settings;

  /// Device storage — used for the "onboarding already seen" flag.
  /// Null (tests) = treat onboarding as done.
  final SharedPreferences? prefs;

  final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
    debugLabel: 'root',
  );

  late final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: RouteNames.splash,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: Listenable.merge([auth, settings]),
    redirect: (context, state) => RouteGuard.redirect(
      status: auth.status,
      role: auth.role,
      location: state.matchedLocation,
      maintenance: settings.maintenanceMode,
      onboardingDone: prefs?.getBool(PrefKeys.onboardingDone) ?? prefs == null,
    ),
    errorPageBuilder: (context, state) => AppPageTransitions.fadeThrough(
      key: state.pageKey,
      child: const _NotFoundScreen(),
    ),
    routes: [
      GoRoute(
        path: RouteNames.splash,
        pageBuilder: AppPageTransitions.builder(
          (_, _) => const BootSplashScreen(),
          kind: PageTransitionKind.fadeThrough,
        ),
      ),
      GoRoute(
        path: RouteNames.maintenance,
        pageBuilder: AppPageTransitions.builder(
          (_, _) => const MaintenanceScreen(),
          kind: PageTransitionKind.fadeThrough,
        ),
      ),
      ..._authRoutes(),
      ..._profileRoutes(),
      ..._supportRoutes(),
      // M03 — Notification Center (every role).
      GoRoute(
        path: RouteNames.notifications,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Notifications',
          subtitle: 'Bookings, events, reminders and system updates',
          child: const NotificationCenterScreen(),
        ),
      ),
      // M05 — Search (every role). Home "See all" adds `preset`, the web
      // category tiles add `cat`.
      GoRoute(
        path: RouteNames.search,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Search',
          subtitle: 'Find events by name, speaker, venue or tag',
          child: SearchScreen(
            query: s.uri.queryParameters['q'] ?? '',
            preset: DiscoveryPreset.parse(s.uri.queryParameters['preset']),
            category: s.uri.queryParameters['cat'],
          ),
        ),
      ),
      ..._mapRoutes(),
      ..._eventRoutes(),
      ..._bookingRoutes(),
      // M29 — one user's activity (phone page; web = side panel).
      GoRoute(
        path: RouteNames.systemUserActivityPattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'User Activity',
          subtitle: 'Profile, role history and account events',
          crumbs: const ['Users'],
          child: UserActivityScreen(
            uid: s.pathParameters['uid'] ?? '',
            initial: switch (s.extra) {
              final UserModel u => u,
              _ => null,
            },
          ),
        ),
      ),
      // M26 — All Organizers (Admin; pushed from the Users tab).
      GoRoute(
        path: RouteNames.adminOrganizers,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'All Organizers',
          subtitle: 'Promote, demote and review organizer accounts',
          crumbs: const ['Users'],
          section: 'users',
          child: const AllOrganizersScreen(),
        ),
      ),
      // Super Admin — which department / faculty each Admin approves.
      GoRoute(
        path: RouteNames.superAdminScopes,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Admin Scopes',
          subtitle: 'Department and faculty admins',
          child: const AdminScopesScreen(),
        ),
      ),
      // M27 — Add / Edit venue (Admin; pushed from the Venues tab).
      GoRoute(
        path: RouteNames.adminNewVenue,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Add Venue',
          subtitle: 'Name, capacity, facilities, photos and map location',
          crumbs: const ['Venues'],
          section: 'venues',
          kind: PageTransitionKind.slideUp,
          child: const VenueFormScreen(),
        ),
      ),
      GoRoute(
        path: RouteNames.adminEditVenuePattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Edit Venue',
          subtitle: 'Changes apply to new events right away',
          crumbs: const ['Venues'],
          section: 'venues',
          child: VenueFormScreen(
            venueId: s.pathParameters['id'] ?? '',
            initial: switch (s.extra) {
              final VenueModel v => v,
              _ => null,
            },
          ),
        ),
      ),
      ..._organizerRoutes(),
      ..._inventoryRoutes(),
      ..._volunteerRoutes(),
      ..._scannerRoutes(),
      ..._adminRoutes(),
      _shell(UserRole.student),
      _shell(UserRole.volunteer),
      _shell(UserRole.organizer),
      _shell(UserRole.admin),
      _shell(UserRole.superAdmin),
      // Debug-only widget catalogue (Foundation A). Not registered in release.
      if (kDebugMode)
        GoRoute(
          path: RouteNames.devGallery,
          pageBuilder: AppPageTransitions.builder(
            (_, _) => const WidgetGalleryScreen(),
          ),
        ),
    ],
  );

  /// One role shell: tabs from [RoleTabs], adaptive frame, animated tabs.
  RouteBase _shell(UserRole role) {
    return StatefulShellRoute(
      builder: (context, state, shell) =>
          AdaptiveShell(shell: shell, role: role),
      navigatorContainerBuilder: (context, shell, children) =>
          AnimatedBranchContainer(
            currentIndex: shell.currentIndex,
            children: children,
          ),
      branches: [
        for (final tab in RoleTabs.of(role))
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: tab.path,
                pageBuilder: (context, state) => NoTransitionPage(
                  key: state.pageKey,
                  child: _tabScreen(tab),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// Real screen of every role tab.
  /// M02: every `/x/profile` tab → [ProfileScreen].
  /// M29: Super Admin Overview + User Management (Admin and Super Admin).
  /// M27: Venues. M18: Organizer Dashboard + Create tab.
  /// M25: Admin Dashboard + Approvals (Admin and Super Admin).
  /// M05: Student Home + Explore. M08: Student Tickets.
  /// M15: Volunteer Dashboard (Scanner tab). M16: Duty tab.
  /// M17: Live Attendance tab. M30: Super Admin Audit tab.
  static Widget _tabScreen(RoleTab tab) {
    if (tab.path.endsWith('/profile')) return const ProfileScreen();
    switch (tab.path) {
      case RouteNames.studentHome:
        return const StudentHomeScreen();
      case RouteNames.studentExplore:
        return const SearchScreen(explore: true);
      case RouteNames.studentTickets:
        return const MyTicketsScreen();
      case RouteNames.studentBookmarks:
        return const SavedEventsScreen();
      case RouteNames.superOverview:
        return const SuperOverviewScreen();
      case RouteNames.superUsers:
      case RouteNames.adminUsers:
        return const UserManagementScreen();
      case RouteNames.adminVenues:
        return const VenuesScreen();
      case RouteNames.adminDashboard:
        return const AdminDashboardScreen();
      case RouteNames.adminApprovals:
      case RouteNames.superApprovals:
        return const ApprovalsScreen();
      case RouteNames.organizerDashboard:
        return const OrganizerDashboardScreen();
      case RouteNames.organizerCreate:
        return const CreateEventTab();
      case RouteNames.organizerBookings:
        return const InventoryScreen();
      case RouteNames.organizerReports:
        return const ReportsScreen();
      case RouteNames.superSettings:
        return const SystemSettingsScreen(isTab: true);
      case RouteNames.superAudit:
        return const AuditLogsScreen();
      case RouteNames.volunteerScanner:
        return const VolunteerHomeScreen();
      case RouteNames.volunteerAttendance:
        return const LiveAttendanceScreen();
      case RouteNames.volunteerDuty:
        return const DutyScreen();
    }
    return const _NotFoundScreen();
  }

  /// M02 — profile & account pages opened above the shell (M14:
  /// certificates).
  /// [framedPage] = full screen on phones, inside the sidebar frame on web.
  static List<GoRoute> _profileRoutes() {
    const profile = ['Profile'];
    const settings = ['Profile', 'Settings'];
    GoRoute r(
      String path,
      String title,
      Widget Function(BuildContext c) build, {
      String? subtitle,
      List<String> crumbs = profile,
      String? section = 'profile',
      PageTransitionKind kind = PageTransitionKind.sharedAxis,
    }) => GoRoute(
      path: path,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: title,
        subtitle: subtitle,
        crumbs: crumbs,
        section: section,
        kind: kind,
        child: build(c),
      ),
    );
    return [
      r(
        RouteNames.editProfile,
        'Edit Profile',
        (_) => const EditProfileScreen(),
      ),
      r(RouteNames.interests, 'Interest Tags', (_) => const InterestsScreen()),
      r(RouteNames.settings, 'Settings', (_) => const SettingsScreen()),
      r(
        RouteNames.changePassword,
        'Change Password',
        (_) => const ChangePasswordScreen(),
        crumbs: settings,
      ),
      r(
        RouteNames.deleteAccount,
        'Delete Account',
        (_) => const DeleteAccountScreen(),
        crumbs: settings,
        kind: PageTransitionKind.slideUp,
      ),
      // M14 — My Certificates + the certificate preview.
      r(
        RouteNames.certificates,
        'My Certificates',
        (_) => const MyCertificatesScreen(),
        subtitle: 'Certificates of the events you attended',
      ),
      GoRoute(
        path: RouteNames.certificatePattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Certificate',
          subtitle: 'Download, share or add it to LinkedIn',
          crumbs: const ['Profile', 'Certificates'],
          section: 'profile',
          kind: PageTransitionKind.fadeThrough,
          child: CertificateScreen(
            ticketId: s.pathParameters['ticketId'] ?? '',
          ),
        ),
      ),
      // Super Admin has no Profile tab → the same screen as a pushed page.
      // On web the frame has the back button, so the screen hides its own.
      r(
        RouteNames.me,
        'My Profile',
        (c) => ProfileScreen(isTab: PageFrame.isWide(c)),
        subtitle: 'Your account, preferences and security',
        crumbs: const [],
        section: null,
      ),
    ];
  }

  /// M02 — Help & Support (everyone) + Support Inbox (Admin / Super Admin;
  /// `/system/...` is guarded by [RouteGuard]). M30 — Audit Logs.
  static List<GoRoute> _supportRoutes() {
    const help = ['Profile', 'Help & Support'];
    GoRoute r(
      String path,
      String title,
      Widget Function(BuildContext c, GoRouterState s) build, {
      String? subtitle,
      List<String> crumbs = help,
      String? section = 'profile',
      PageTransitionKind kind = PageTransitionKind.sharedAxis,
    }) => GoRoute(
      path: path,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: title,
        subtitle: subtitle,
        crumbs: crumbs,
        section: section,
        kind: kind,
        child: build(c, s),
      ),
    );
    return [
      r(
        RouteNames.help,
        'Help & Support',
        (_, _) => const HelpSupportScreen(),
        crumbs: const ['Profile'],
      ),
      r(
        RouteNames.helpContact,
        'Contact Support',
        (_, _) => const ContactSupportScreen(),
      ),
      r(
        RouteNames.helpChat,
        'Live Chat',
        (_, _) => const LiveChatScreen(),
        subtitle: 'Talk to the UniEvent 360 support team',
      ),
      r(
        RouteNames.helpReport,
        'Report an Issue',
        (_, _) => const ReportIssueScreen(),
        kind: PageTransitionKind.slideUp,
      ),
      r(
        RouteNames.systemSupport,
        'Support Inbox',
        (_, _) => const SupportInboxScreen(),
        subtitle: 'Live chats and issue reports from users',
        crumbs: const ['System'],
        section: null,
      ),
      // Phone: the chat page. Web: the inbox with this chat selected.
      r(
        RouteNames.systemSupportChatPattern,
        'Support Inbox',
        (c, s) {
          final id = s.pathParameters['chatId'] ?? '';
          return PageFrame.isWide(c)
              ? SupportInboxScreen(initialChatId: id)
              : SupportThreadScreen(chatId: id);
        },
        crumbs: const ['System', 'Support Inbox'],
        section: null,
      ),
      // M30 — Audit Logs for Admins (Super Admin also has the tab).
      r(
        RouteNames.systemAudit,
        'Audit Logs',
        (_, _) => const AuditLogsScreen(),
        subtitle: 'Track all system activities and administrative actions',
        crumbs: const ['System'],
        section: null,
      ),
      // M31 — System Analytics (`?tab=overview|users|events|revenue|firebase`).
      r(
        RouteNames.systemAnalytics,
        'System Analytics',
        (_, s) =>
            SystemAnalyticsScreen(initialTab: s.uri.queryParameters['tab']),
        subtitle: 'Real-time insights and system performance overview',
        crumbs: const ['System'],
        section: null,
      ),
      // M33 — Export Reports (Overview quick action + Settings entry).
      r(
        RouteNames.systemReportsExport,
        'Export Reports',
        (_, _) => const ReportsExportScreen(),
        subtitle: 'PDF and CSV reports for any period',
        crumbs: const ['System'],
        section: null,
      ),
    ];
  }

  /// M18 — event wizard (new / edit / resume draft), preview and drafts.
  /// M20 — inventory, all bookings, walk-in, refund and payments.
  static List<GoRoute> _inventoryRoutes() {
    GoRoute r(
      String path,
      String title,
      String subtitle,
      Widget Function(GoRouterState s) build,
    ) => GoRoute(
      path: path,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: title,
        subtitle: subtitle,
        crumbs: const ['Bookings'],
        section: 'bookings',
        child: build(s),
      ),
    );
    String id(GoRouterState s) => s.pathParameters['id'] ?? '';
    EventModel? event(GoRouterState s) => switch (s.extra) {
      final EventModel e => e,
      _ => null,
    };
    return [
      r(
        RouteNames.organizerPayments,
        'Payments',
        'Live-mode proofs and payout accounts',
        (_) => const VerifyPaymentsScreen(),
      ),
      r(
        RouteNames.organizerInventoryPattern,
        'Inventory',
        'Live seats per tier',
        (s) => InventoryScreen(eventId: id(s)),
      ),
      r(
        RouteNames.organizerEventBookingsPattern,
        'All Bookings',
        'Filter, refund, resend or cancel',
        (s) => EventBookingsScreen(eventId: id(s), initial: event(s)),
      ),
      r(
        RouteNames.organizerWalkInPattern,
        'Issue Walk-in Ticket',
        'Sell at the counter — cash or complimentary',
        (s) => WalkInScreen(eventId: id(s), initial: event(s)),
      ),
      r(
        RouteNames.organizerRefundPattern,
        'Process Refund',
        'Refund or cancel a booking',
        (s) => RefundScreen(bookingId: s.pathParameters['bookingId'] ?? ''),
      ),
    ];
  }

  /// M21 — the event's volunteer team + one volunteer's performance.
  static List<GoRoute> _volunteerRoutes() => [
    GoRoute(
      path: RouteNames.organizerVolunteersPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Volunteers',
        subtitle: 'Gates, duty status and scans',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        child: VolunteersScreen(eventId: s.pathParameters['id'] ?? ''),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerAssignmentPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Volunteer Performance',
        subtitle: 'Duty log and scan activity',
        crumbs: const ['Dashboard', 'Volunteers'],
        section: 'dashboard',
        child: VolunteerPerformanceScreen(
          assignmentId: s.pathParameters['assignmentId'] ?? '',
          initial: switch (s.extra) {
            final VolunteerAssignment a => a,
            _ => null,
          },
        ),
      ),
    ),
  ];

  /// M15 — QR Scanner + Scan History (volunteer).
  static List<GoRoute> _scannerRoutes() => [
    GoRoute(
      path: RouteNames.volunteerScanPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Scan Tickets',
        subtitle: 'Camera or Manual Entry — verified live',
        crumbs: const ['Scanner'],
        section: 'scanner',
        kind: PageTransitionKind.slideUp,
        child: ScannerScreen(eventId: s.pathParameters['eventId'] ?? ''),
      ),
    ),
    GoRoute(
      path: RouteNames.volunteerHistory,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Scan History',
        subtitle: 'Your last 50 scans',
        crumbs: const ['Scanner'],
        section: 'scanner',
        child: const ScanHistoryScreen(),
      ),
    ),
  ];

  static List<GoRoute> _organizerRoutes() => [
    GoRoute(
      path: RouteNames.organizerNewEvent,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Create Event',
        subtitle: 'Basic info, media, tickets and settings',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        kind: PageTransitionKind.slideUp,
        child: const EventFormScreen(),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerEditEventPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Edit Event',
        subtitle: 'Changes are saved as you finish each step',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        child: EventFormScreen(
          eventId: s.pathParameters['id'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerPreviewPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Preview',
        subtitle: 'Exactly what students will see',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        child: EventPreviewScreen(
          eventId: s.pathParameters['id'] ?? '',
          args: switch (s.extra) {
            final EventPreviewArgs a => a,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerStatusPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Event Status',
        subtitle: 'Approval progress, updated live',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        child: EventStatusScreen(
          eventId: s.pathParameters['id'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerReportPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Event Report',
        subtitle: 'Bookings, revenue, attendance and feedback',
        crumbs: const ['Reports'],
        section: 'reports',
        child: EventReportScreen(eventId: s.pathParameters['id'] ?? ''),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerQaPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Q&A Moderation',
        subtitle: 'Reply, pin, hide and review reports',
        crumbs: const ['Dashboard', 'Event Status'],
        section: 'dashboard',
        child: QaModerationScreen(
          eventId: s.pathParameters['id'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerPostponePattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Postpone Event',
        subtitle: 'New schedule — needs admin re-approval',
        crumbs: const ['Dashboard', 'Event Status'],
        section: 'dashboard',
        child: PostponeEventScreen(
          eventId: s.pathParameters['id'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerCancelPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Cancel Event',
        subtitle: 'Full refunds once the admin approves',
        crumbs: const ['Dashboard', 'Event Status'],
        section: 'dashboard',
        child: CancelEventScreen(
          eventId: s.pathParameters['id'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.organizerDrafts,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'My Drafts',
        subtitle: 'Resume or delete unfinished events',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        child: const DraftsScreen(),
      ),
    ),
  ];

  /// M25 — Review Event (Admin + Super Admin). M23 — its Q&A Moderation.
  static List<GoRoute> _adminRoutes() => [
    GoRoute(
      path: RouteNames.adminReviewPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Review Event',
        subtitle: 'Check the details, then approve or reject',
        crumbs: const ['Approvals'],
        section: 'approvals',
        child: EventReviewScreen(
          eventId: s.pathParameters['eventId'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.adminAnalytics,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Analytics',
        subtitle: 'University-wide users, events, revenue and live activity',
        crumbs: const ['Dashboard'],
        section: 'dashboard',
        child: const AdminAnalyticsScreen(),
      ),
    ),
    GoRoute(
      path: RouteNames.adminReportPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Report Detail',
        subtitle: 'Trends by day, week or month with PDF / CSV export',
        crumbs: const ['Dashboard', 'Analytics'],
        section: 'dashboard',
        child: AdminReportScreen(
          metric: ReportMetric.fromName(s.pathParameters['metric']),
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.adminQaPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Q&A Moderation',
        subtitle: 'Reply, pin, hide and review reports',
        crumbs: const ['Approvals', 'Review Event'],
        section: 'approvals',
        child: QaModerationScreen(
          eventId: s.pathParameters['eventId'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
      ),
    ),
  ];

  /// M06 — Event Details, full-screen Gallery and Speaker Detail.
  /// M11 — Rate Event. M12 — Event Q&A.
  static List<GoRoute> _eventRoutes() {
    EventModel? event(GoRouterState s) => switch (s.extra) {
      final EventDetailsArgs a => a.event,
      final EventModel e => e,
      _ => null,
    };
    return [
      GoRoute(
        path: RouteNames.eventPattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Event details',
          subtitle: 'Tickets, speakers, gallery and location',
          section: 'home',
          child: EventDetailsScreen(
            eventId: s.pathParameters['id'] ?? '',
            initial: event(s),
            heroTag: switch (s.extra) {
              final EventDetailsArgs a => a.heroTag,
              _ => null,
            },
          ),
        ),
      ),
      // Immersive black viewer: no web frame.
      GoRoute(
        path: RouteNames.eventGalleryPattern,
        pageBuilder: AppPageTransitions.builder(
          (_, s) => GalleryViewerScreen(
            eventId: s.pathParameters['id'] ?? '',
            initial: event(s),
            index: int.tryParse(s.uri.queryParameters['index'] ?? '') ?? 0,
          ),
          kind: PageTransitionKind.fadeThrough,
        ),
      ),
      GoRoute(
        path: RouteNames.speakerPattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Speaker',
          subtitle: 'Profile, talk topic and other events',
          crumbs: const ['Event details'],
          section: 'home',
          child: SpeakerDetailScreen(
            eventId: s.pathParameters['id'] ?? '',
            speakerId: s.pathParameters['sid'] ?? '',
            initial: event(s),
          ),
        ),
      ),
      GoRoute(
        path: RouteNames.feedbackPattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Rate Event',
          subtitle: 'How was your experience?',
          crumbs: const ['Tickets'],
          section: 'tickets',
          kind: PageTransitionKind.slideUp,
          child: RateEventScreen(
            eventId: s.pathParameters['eventId'] ?? '',
            initial: event(s),
          ),
        ),
      ),
      GoRoute(
        path: RouteNames.eventQaPattern,
        pageBuilder: (c, s) => framedPage(
          c,
          s,
          title: 'Q&A',
          subtitle: 'Ask the organizer, like and follow answers',
          crumbs: const ['Event details'],
          section: 'home',
          child: QaScreen(
            eventId: s.pathParameters['id'] ?? '',
            initial: event(s),
          ),
        ),
      ),
    ];
  }

  /// M07 — Select Tickets → Payment → Result → Ticket, organizer payment
  /// verification extras and System Settings (M32).
  static List<GoRoute> _bookingRoutes() {
    GoRoute r(
      String path,
      String title,
      String subtitle,
      Widget Function(GoRouterState s) build, {
      PageTransitionKind kind = PageTransitionKind.sharedAxis,
    }) => GoRoute(
      path: path,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: title,
        subtitle: subtitle,
        kind: kind,
        child: build(s),
      ),
    );
    String id(GoRouterState s) => s.pathParameters['bookingId'] ?? '';
    return [
      r(
        RouteNames.eventBookPattern,
        'Select Tickets',
        'Choose a tier and quantity',
        (s) => SelectTicketsScreen(
          eventId: s.pathParameters['id'] ?? '',
          initial: switch (s.extra) {
            final EventModel e => e,
            _ => null,
          },
        ),
        kind: PageTransitionKind.slideUp,
      ),
      r(
        RouteNames.paymentPattern,
        'Payment',
        'Secure checkout',
        (s) => PaymentScreen(bookingId: id(s)),
      ),
      r(
        RouteNames.paymentResultPattern,
        'Payment status',
        'Your booking result',
        (s) {
          final q = s.uri.queryParameters;
          final at = int.tryParse(q['at'] ?? '');
          return PaymentResultScreen(
            bookingId: id(s),
            failureCode: q['code'],
            transactionId: q['txn'],
            failedAt: at == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(at),
          );
        },
        kind: PageTransitionKind.fadeThrough,
      ),
      r(
        RouteNames.bookingPattern,
        'Your Ticket',
        'QR, PDF and calendar',
        (s) => BookingScreen(bookingId: id(s)),
      ),
      r(
        RouteNames.ticketPattern,
        'Ticket Details',
        'QR pass, PDF, calendar and cancel',
        (s) => TicketDetailScreen(ticketId: s.pathParameters['ticketId'] ?? ''),
      ),
      r(
        RouteNames.waitlist,
        'My Waitlist',
        'Sold-out events you are queued for',
        (_) => const MyWaitlistScreen(),
      ),
      r(
        RouteNames.organizerPayoutAccounts,
        'Payout accounts',
        'Where students send Live payments',
        (_) => const PayoutAccountsScreen(),
      ),
      r(
        RouteNames.systemSettings,
        'System settings',
        'Payment mode, platform controls and limits',
        (_) => const SystemSettingsScreen(),
      ),
    ];
  }

  /// M04 — Venue Map + Map Picker (every signed-in role).
  static List<GoRoute> _mapRoutes() => [
    GoRoute(
      path: RouteNames.venueMapPattern,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Venue map',
        subtitle: 'Distance, travel time and directions',
        child: VenueMapScreen(
          venueId: s.pathParameters['venueId'] ?? '',
          eventId: s.uri.queryParameters['eventId'],
        ),
      ),
    ),
    GoRoute(
      path: RouteNames.mapPicker,
      pageBuilder: (c, s) => framedPage(
        c,
        s,
        title: 'Pick location',
        subtitle: 'Drag the map to place the pin, or search',
        kind: PageTransitionKind.slideUp,
        child: MapPickerScreen(
          initial: s.extra is PickedLocation ? s.extra as PickedLocation : null,
        ),
      ),
    ),
  ];

  /// M01 — real auth screens (fade-through between them).
  static List<GoRoute> _authRoutes() {
    GoRoute r(String path, Widget Function(GoRouterState s) build) => GoRoute(
      path: path,
      pageBuilder: AppPageTransitions.builder(
        (_, state) => build(state),
        kind: PageTransitionKind.fadeThrough,
      ),
    );
    String? email(GoRouterState s) => s.uri.queryParameters['email'];
    return [
      r(RouteNames.onboarding, (_) => const OnboardingScreen()),
      r(RouteNames.login, (_) => const LoginScreen()),
      r(RouteNames.register, (_) => const RegisterScreen()),
      r(RouteNames.verifyEmail, (_) => const VerifyEmailScreen()),
      r(
        RouteNames.forgotPassword,
        (s) => ForgotPasswordScreen(initialEmail: email(s)),
      ),
      r(
        RouteNames.resetLinkSent,
        (s) => ResetLinkSentScreen(email: email(s) ?? ''),
      ),
      r(RouteNames.completeProfile, (_) => const CompleteProfileScreen()),
      r(RouteNames.blocked, (_) => const BlockedScreen()),
      r(RouteNames.setPassword, (_) => const SetPasswordScreen()),
    ];
  }

  void dispose() => router.dispose();
}

/// Wrong / old link → friendly 404 with a way home.
class _NotFoundScreen extends StatelessWidget {
  const _NotFoundScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: EmptyState(
              icon: Icons.explore_off_rounded,
              title: 'Page not found',
              message: "This link doesn't exist or has moved.",
              actionLabel: 'Go home',
              onAction: () => context.go('/'),
            ),
          ),
        ),
      ),
    );
  }
}
