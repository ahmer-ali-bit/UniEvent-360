import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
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
import '../widgets/overview_widgets.dart';

/// M29 — Super Admin Overview (`/x/overview`): system health, role
/// split, Spark usage, quick actions, live alerts, latest audit logs.
/// Web: health banner over two balanced columns.
class SuperOverviewScreen extends StatelessWidget {
  const SuperOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => SuperOverviewProvider(
        users: c.read<AdminUserRepository?>(),
        stats: c.read<StatsRepository>(),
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
        final err = o.error;

        final health = SystemHealthCard(
          level: HealthLevel.of(alerts),
          users: o.totalUsers,
          events: o.totalEvents,
          revenue: o.revenue,
          activeToday: o.activeToday,
        );
        final roles = RoleDistributionCard(counts: o.roleCounts);
        final usage = FirebaseUsageCard(
          storageMb: o.storageMb,
          writesToday: o.writesToday,
          level: o.quotaLevel,
          onDetails: () => context.push(
            '${RouteNames.systemAnalytics}?tab=${SystemTab.firebase.name}',
          ),
          onOpenConsole: () => openFirebaseConsole(context),
        );
        final quick = QuickActionsCard(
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
        final alertCard = CriticalAlertsCard(
          alerts: alerts,
          onTap: (a) => _onAlert(context, a),
        );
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
            health,
            AppSpacing.v16,
            quick,
          ];
        } else if (err != null && !o.loaded) {
          children = [
            ErrorState(
              message: err.message,
              onRetry: () => o.load(force: true),
            ),
          ];
        } else if (!o.loaded) {
          children = [const ShimmerList(itemCount: 4, shrinkWrap: true)];
        } else if (wide) {
          // Two balanced columns: activity on the left, actions + system
          // status on the right — no empty gaps between uneven cards.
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
            health.staggered(0),
            AppSpacing.v16,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: column([audit.staggered(1), usage.staggered(3)]),
                ),
                AppSpacing.h16,
                Expanded(
                  flex: 2,
                  child: column([
                    alertCard.staggered(1),
                    quick.staggered(2),
                    roles.staggered(3),
                  ]),
                ),
              ],
            ),
          ];
        } else {
          children = [
            health.staggered(0),
            AppSpacing.v16,
            roles.staggered(1),
            AppSpacing.v16,
            usage.staggered(2),
            AppSpacing.v16,
            quick.staggered(3),
            AppSpacing.v16,
            alertCard.staggered(4),
            AppSpacing.v16,
            audit.staggered(5),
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
                  if (!wide) ...[
                    const CleanHeader(
                      main: 'Super',
                      soft: 'Admin',
                      subtitle: 'System overview',
                      actions: [NotificationBellButton(), _MeButton()],
                    ),
                    AppSpacing.v20,
                  ],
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
