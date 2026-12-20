import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../data/repositories/approval_repository.dart';
import '../../../data/repositories/stats_repository.dart';
import '../../../providers/admin_dashboard_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../widgets/admin_dashboard_widgets.dart';

/// M25 — Admin Dashboard (`/a/dashboard`): pending banner, 4 KPIs, quick
/// actions, recent activity and live events — events + activity are the
/// admin's own (its organizers / its decisions).
class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => AdminDashboardProvider(
        auth: c.read<AuthProvider>(),
        approvals: c.read<ApprovalRepository>(),
        stats: c.read<StatsRepository>(),
        users: c.read<AdminUserRepository?>(),
      )..load(),
      child: const _DashboardView(),
    );
  }
}

class _DashboardView extends StatelessWidget {
  const _DashboardView();

  List<Widget> _kpis(BuildContext context, AdminDashboardProvider d) => [
    AdminKpiCard(
      label: 'Total Users',
      icon: Icons.group_rounded,
      color: AppColors.info,
      value: d.totalUsers,
      onTap: () => context.go(RouteNames.adminUsers),
    ),
    AdminKpiCard(
      label: 'Active Events',
      icon: Icons.event_available_rounded,
      color: AppColors.success,
      value: d.activeEvents,
      onTap: () => context.push(RouteNames.adminAnalytics),
    ),
    AdminKpiCard(
      label: 'Pending Approvals',
      icon: Icons.pending_actions_rounded,
      color: AppColors.accent,
      value: d.pending,
      onTap: () => context.go(RouteNames.adminApprovals),
    ),
    AdminKpiCard(
      label: 'Revenue (This Month)',
      icon: Icons.payments_rounded,
      color: AppColors.primary,
      value: d.revenue,
      money: true,
      onTap: () => context.push(RouteNames.adminAnalytics),
    ),
  ];

  Widget _actions(BuildContext context) => AdminQuickActions(
    actions: [
      AdminAction(
        Icons.fact_check_rounded,
        'Review Pending',
        AppColors.accent,
        () => context.go(RouteNames.adminApprovals),
        filled: true,
      ),
      AdminAction(
        Icons.add_location_alt_rounded,
        'Add New Venue',
        AppColors.primary,
        () => context.push(RouteNames.adminNewVenue),
      ),
      AdminAction(
        Icons.upgrade_rounded,
        'Promote User',
        AppColors.success,
        () => context.go(RouteNames.adminUsers),
      ),
      AdminAction(
        Icons.insights_rounded,
        'View Analytics',
        AppColors.info,
        () => context.push(RouteNames.adminAnalytics),
      ),
    ],
  );

  Widget _activity(BuildContext context, AdminDashboardProvider d) =>
      RecentActivityCard(
        logs: d.recent,
        myUid: context.read<AuthProvider>().user?.uid,
        onViewAll: () => context.push(RouteNames.systemAudit),
      );

  /// Shown until a Super Admin sets this admin's department / faculty.
  Widget? _scopeNote(AdminDashboardProvider d) => d.scope != null
      ? null
      : const InfoBanner(
          type: BannerType.warning,
          title: 'Your admin scope is not set',
          message:
              'Ask a Super Admin to choose your department or faculty. '
              'Until then you cannot make organizers or approve events.',
        );

  /// Preview / first-load error, or null.
  Widget? _state(AdminDashboardProvider d) {
    final err = d.error;
    if (!d.isAvailable) {
      return const EmptyState(
        icon: Icons.lock_person_outlined,
        title: 'Not available in preview',
        message: 'Sign in with a real Admin account to see the dashboard.',
      );
    }
    if (err != null && !d.loaded) {
      return ErrorState(
        message: err.message,
        onRetry: () => d.load(force: true),
      );
    }
    return null;
  }

  Widget _phone(BuildContext context, AdminDashboardProvider d) {
    final state = _state(d);
    final kpis = _kpis(context, d);
    final sections = <Widget>[
      ?_scopeNote(d),
      PendingApprovalBanner(
        count: d.pending ?? 0,
        onTap: () => context.go(RouteNames.adminApprovals),
      ),
      LayoutBuilder(
        builder: (context, c) {
          final w = (c.maxWidth - AppSpacing.md) / 2;
          return Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [for (final k in kpis) SizedBox(width: w, child: k)],
          );
        },
      ),
      _actions(context),
      _activity(context, d),
      LiveEventsCard(live: d.live),
    ];
    return RefreshIndicator(
      onRefresh: () => d.load(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.huge,
        ),
        children: [
          const CleanHeader(
            main: 'Admin',
            soft: 'Dashboard',
            actions: [NotificationBellButton()],
          ),
          AppSpacing.v20,
          if (state != null)
            state
          else
            for (final (i, s) in sections.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                child: s.staggered(i),
              ),
        ],
      ),
    );
  }

  Widget _web(BuildContext context, AdminDashboardProvider d) {
    final p = context.palette;
    final state = _state(d);
    final name = context.read<AuthProvider>().user?.name ?? 'Admin';
    final kpis = _kpis(context, d);
    return RefreshIndicator(
      onRefresh: () => d.load(force: true),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome back, ${name.split(' ').first}',
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                    AppSpacing.v4,
                    Text(
                      [
                        ?d.scope?.adminTitle,
                        Formatters.date(DateTime.now()),
                      ].join('  ·  '),
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (d.isAvailable)
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () => d.load(force: true),
                  icon: const Icon(Icons.refresh_rounded),
                ),
            ],
          ),
          AppSpacing.v20,
          if (state != null)
            state
          else ...[
            if (_scopeNote(d) case final note?) ...[
              note.fadeInUp(),
              AppSpacing.v20,
            ],
            PendingApprovalBanner(
              count: d.pending ?? 0,
              onTap: () => context.go(RouteNames.adminApprovals),
            ).fadeInUp(),
            AppSpacing.v20,
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 1000 ? 4 : 2;
                final w = (c.maxWidth - AppSpacing.lg * (cols - 1)) / cols;
                return Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.lg,
                  children: [
                    for (final (i, k) in kpis.indexed)
                      SizedBox(width: w, child: k.staggered(i)),
                  ],
                );
              },
            ),
            AppSpacing.v20,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _actions(context),
                      AppSpacing.v20,
                      _activity(context, d),
                    ],
                  ).staggered(4),
                ),
                AppSpacing.h24,
                Expanded(
                  flex: 2,
                  child: LiveEventsCard(live: d.live).staggered(5),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.watch<AdminDashboardProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        // Web: the top bar has the title and bell.
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide ? _web(context, d) : _phone(context, d),
          ),
        );
      },
    );
  }
}
