import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../data/repositories/approval_repository.dart';
import '../../../data/repositories/stats_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/super_overview_provider.dart';
import '../../analytics/logic/system_analytics_logic.dart';
import '../../analytics/widgets/system_analytics_widgets.dart'
    show openFirebaseConsole;
import '../../notifications/widgets/notification_bell_button.dart';
import '../logic/user_admin_logic.dart';
import '../widgets/create_account_form.dart';
import '../widgets/overview_health.dart';
import '../widgets/overview_widgets.dart';

/// M29 — Super Admin Overview (`/x/overview`).
///
/// Layout, top to bottom:
///   1. System Health hero — status, four headline numbers, refresh.
///   2. Event Workflow — the pipeline and the queues that need a decision.
///   3. Two balanced columns — activity on the left, actions on the right.
///
/// A phone gets the same order, one card per row. Nothing is hidden on a
/// phone: the workflow strip is the only place an operator sees the queue.
class SuperOverviewScreen extends StatelessWidget {
  const SuperOverviewScreen({super.key});

  /// The approvals repository is optional so the screen also renders in a
  /// widget test (and in preview mode) where only the user + stats repos are
  /// provided. Missing it hides nothing: the workflow strip shows zeros.
  static ApprovalRepository? _approvals(BuildContext context) {
    try {
      return Provider.of<ApprovalRepository>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final approvals = _approvals(context);
    return ChangeNotifierProvider(
      create: (c) => SuperOverviewProvider(
        users: c.read<AdminUserRepository?>(),
        stats: c.read<StatsRepository>(),
        approvals: approvals,
      )..load(),
      child: const _OverviewView(),
    );
  }
}

class _OverviewView extends StatelessWidget {
  const _OverviewView();

  void _createAccount(BuildContext context, bool wide) {
    final actor = context.read<AuthProvider>().user;
    final repo = context.read<AdminUserRepository?>();
    if (actor == null || repo == null || actor.uid.startsWith('demo-')) {
      context.showToast(
        'Sign in with a real account to create staff accounts',
        type: ToastType.warning,
      );
      return;
    }
    final overview = context.read<SuperOverviewProvider>();
    showCreateStaffAccount(
      context,
      actor: actor,
      wide: wide,
      onCreate: (d) async {
        final u = await repo.createAccount(actor: actor, data: d);
        overview.load(force: true);
        return u;
      },
    );
  }

  void _onAlert(BuildContext context, SystemAlert a) => switch (a.kind) {
    AlertKind.supportWaiting => context.push(RouteNames.systemSupport),
    AlertKind.maintenanceOn ||
    AlertKind.registrationClosed => context.go(RouteNames.superSettings),
  };

  @override
  Widget build(BuildContext context) {
    final o = context.watch<SuperOverviewProvider>();
    final settings = context.watch<SettingsProvider?>();
    final alerts = OverviewLogic.alerts(
      maintenance: settings?.maintenanceMode ?? false,
      registrationOpen: settings?.registrationOpen ?? true,
      supportWaiting: o.supportWaiting,
    );

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);

        final hero = SystemHealthHero(
          level: HealthLevel.of(alerts),
          metrics: _metrics(context, o),
          attention: [for (final a in alerts) if (!a.isInfo) a.title],
          generatedAt: o.snapshotAt,
          onRefresh: () => o.load(force: true),
        );

        final workflow = WorkflowPipelineCard(
          stages: [
            WorkflowStage(
              label: 'Waiting approval',
              icon: Icons.fact_check_outlined,
              count: o.pendingEvents,
              color: AppColors.warning,
              caption: o.pendingEvents == 0
                  ? 'Nothing to decide'
                  : 'Approve or reject',
              onTap: () => context.go(RouteNames.superApprovals),
              alert: true,
            ),
            WorkflowStage(
              label: 'Change requests',
              icon: Icons.published_with_changes_rounded,
              count: o.changeRequests,
              color: AppColors.accent,
              caption: o.changeRequests == 0
                  ? 'No postpone / cancel'
                  : 'Postpone or cancel',
              onTap: () => context.go(RouteNames.superApprovals),
              alert: true,
            ),
            WorkflowStage(
              label: 'Live now',
              icon: Icons.play_circle_outline_rounded,
              count: o.liveEvents,
              color: AppColors.success,
              caption: 'Approved and not ended',
              onTap: () => context.go(RouteNames.superApprovals),
            ),
            WorkflowStage(
              label: 'Support queue',
              icon: Icons.support_agent_rounded,
              count: o.supportWaiting,
              color: AppColors.info,
              caption: o.supportWaiting == 0
                  ? 'Inbox is clear'
                  : 'Chats waiting',
              onTap: () => context.push(RouteNames.systemSupport),
              alert: true,
            ),
          ],
          empty: !o.hasWorkflow,
        );

        final queues = QuickActionsCard(
          actions: [
            QuickAction(
              Icons.person_add_alt_1_rounded,
              'Create Admin',
              () => _createAccount(context, wide),
            ),
            QuickAction(
              Icons.manage_accounts_rounded,
              'Manage Users',
              () => context.go(RouteNames.superUsers),
            ),
            QuickAction(
              Icons.insights_rounded,
              'Analytics',
              () => context.push(RouteNames.systemAnalytics),
            ),
            QuickAction(
              Icons.file_download_outlined,
              'Export Report',
              () => context.push(RouteNames.systemReportsExport),
            ),
          ],
        );

        // Firebase lives inside the workflow column as a quiet strip: it is
        // context for the operator, not a headline on a super-admin page.
        final firebase = FirebaseUsageStrip(
          storageMb: o.storageMb,
          writesToday: o.writesToday,
          level: o.quotaLevel,
          onDetails: () => context.push(
            '${RouteNames.systemAnalytics}?tab=${SystemTab.firebase.name}',
          ),
          onOpenConsole: () => openFirebaseConsole(context),
        );

        final alertCard = CriticalAlertsCard(
          alerts: alerts,
          onTap: (a) => _onAlert(context, a),
        );
        final roles = RoleDistributionCard(counts: o.roleCounts);
        final audit = RecentAuditCard(
          logs: o.recent,
          onViewAll: () => context.go(RouteNames.superAudit),
        );

        final List<Widget> children;
        if (!o.isAvailable) {
          children = [
            const InfoBanner(
              type: BannerType.info,
              title: 'Preview mode',
              message: 'Live numbers appear when Firebase is connected.',
            ),
            AppSpacing.v16,
            hero.staggered(0),
            AppSpacing.v16,
            queues.staggered(1),
          ];
        } else if (o.error != null && !o.loaded) {
          children = [
            ErrorState(
              message: o.error!.message,
              onRetry: () => o.load(force: true),
            ),
          ];
        } else if (!o.loaded) {
          children = [const ShimmerList(itemCount: 4, shrinkWrap: true)];
        } else if (wide) {
          // Left: what happened and what to do about it (pipeline, alerts,
          // logs). Right: the standing context (users, actions, quota) so the
          // two columns end at a similar height.
          Widget column(List<Widget> cards) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, w) in cards.indexed) ...[
                if (i > 0) AppSpacing.v16,
                w,
              ],
            ],
          );
          children = [
            hero.staggered(0),
            AppSpacing.v16,
            workflow.staggered(1),
            AppSpacing.v16,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: column([
                    alertCard.staggered(2),
                    audit.staggered(3),
                  ]),
                ),
                AppSpacing.h16,
                Expanded(
                  flex: 2,
                  child: column([
                    roles.staggered(2),
                    queues.staggered(3),
                    firebase.staggered(4),
                  ]),
                ),
              ],
            ),
          ];
        } else {
          children = [
            hero.staggered(0),
            AppSpacing.v16,
            workflow.staggered(1),
            AppSpacing.v16,
            alertCard.staggered(2),
            AppSpacing.v16,
            roles.staggered(3),
            AppSpacing.v16,
            audit.staggered(4),
            AppSpacing.v16,
            queues.staggered(5),
            AppSpacing.v16,
            firebase.staggered(6),
          ];
        }

        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: RefreshIndicator(
              onRefresh: () => o.load(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(
                  wide ? AppSpacing.xxl : AppSpacing.page,
                ),
                children: [
                  // Web: the top bar has the title, bell and account menu.
                  if (!wide) ...const [
                    CleanHeader(
                      main: 'Super',
                      soft: 'Admin',
                      subtitle: 'System overview',
                      actions: [NotificationBellButton(), _MeButton()],
                    ),
                  ],
                  if (!wide) AppSpacing.v20,
                  ...children,
                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// The four headline numbers. Labels stay short so the hero never wraps.
  /// [context] is threaded in because two of them navigate.
  List<HealthMetric> _metrics(BuildContext context, SuperOverviewProvider o) => [
    HealthMetric(
      icon: Icons.groups_rounded,
      label: 'Users',
      value: o.totalUsers,
      formatter: Formatters.compact,
      caption: '${Formatters.compact(o.activeToday)} active today',
      onTap: () => context.go(RouteNames.superUsers),
    ),
    HealthMetric(
      icon: Icons.event_available_rounded,
      label: 'Events',
      value: o.totalEvents,
      formatter: Formatters.compact,
      caption: '${Formatters.compact(o.liveEvents)} live now',
    ),
    HealthMetric(
      icon: Icons.payments_rounded,
      label: 'Revenue',
      value: o.revenue,
      formatter: Formatters.currencyCompact,
      caption: 'Live + cash, all time',
    ),
    HealthMetric(
      icon: Icons.pending_actions_rounded,
      label: 'To review',
      value: o.pendingEvents + o.changeRequests,
      formatter: (v) => Formatters.number(v.round()),
      caption: o.pendingEvents + o.changeRequests == 0
          ? 'Nothing waiting'
          : 'Approve or reject',
      accent: o.pendingEvents + o.changeRequests > 0
          ? const Color(0xFFFBBF24)
          : null,
      onTap: () => context.go(RouteNames.superApprovals),
    ),
  ];
}

/// Own avatar → My Profile (settings, sign out).
class _MeButton extends StatelessWidget {
  const _MeButton();

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    return Tooltip(
      message: 'My profile',
      child: AppAvatar(
        imageUrl: user?.photoUrl,
        name: user?.name ?? 'Super Admin',
        size: 42,
        borderColor: AppColors.primary,
        onTap: () => context.push(RouteNames.me),
      ),
    );
  }
}
