import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/audit_log_model.dart';
import '../../analytics/logic/system_analytics_logic.dart';
import '../logic/user_admin_logic.dart';

/// Card title row used by every Overview card.
class _CardTitle extends StatelessWidget {
  const _CardTitle(this.title, {this.icon, this.color, this.trailing});
  final String title;
  final IconData? icon;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 22, color: color ?? AppColors.primary),
          AppSpacing.h8,
        ],
        Expanded(
          child: Text(
            title,
            style: AppTextStyles.h3.copyWith(color: color ?? p.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Role pie (design "Role Distribution").
class RoleDistributionCard extends StatelessWidget {
  const RoleDistributionCard({super.key, required this.counts});
  final Map<UserRole, int> counts;

  @override
  Widget build(BuildContext context) {
    final total = OverviewLogic.total(counts);
    return DonutChartCard(
      title: 'Role Distribution',
      centerLabel: 'Users',
      centerValue: Formatters.compact(total),
      points: [
        for (final r in UserRole.values)
          ChartPoint(
            '${r.label}s',
            (counts[r] ?? 0).toDouble(),
            color: RoleBadge.colorFor(r.value),
          ),
      ],
    );
  }
}

/// One Quick Action.
class QuickAction {
  const QuickAction(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// ✨ Tiles lift + tint on hover / press.
class QuickActionsCard extends StatelessWidget {
  const QuickActionsCard({super.key, required this.actions});
  final List<QuickAction> actions;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle('Quick Actions'),
          AppSpacing.v12,
          LayoutBuilder(
            builder: (context, c) {
              final perRow = c.maxWidth >= 560 ? 4 : 2;
              final w = (c.maxWidth - AppSpacing.sm * (perRow - 1)) / perRow;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final (i, a) in actions.indexed)
                    SizedBox(
                      width: w,
                      child: _ActionTile(action: a),
                    ).staggered(i),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatefulWidget {
  const _ActionTile({required this.action});
  final QuickAction action;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedScale(
        scale: _hover ? 1.04 : 1,
        duration: AppMotion.of(context, AppMotion.fast),
        child: Material(
          color: _hover ? p.primarySoft.withValues(alpha: 0.5) : p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.brMd,
            side: BorderSide(color: p.border),
          ),
          child: InkWell(
            borderRadius: AppRadius.brMd,
            onTap: widget.action.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.lg,
                horizontal: AppSpacing.sm,
              ),
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.fast),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _hover ? AppColors.primary : p.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      widget.action.icon,
                      color: _hover ? Colors.white : AppColors.primary,
                      size: 24,
                    ),
                  ),
                  AppSpacing.v8,
                  Text(
                    widget.action.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Critical Alerts" — red card with live alerts, or an all-clear row.
class CriticalAlertsCard extends StatelessWidget {
  const CriticalAlertsCard({
    super.key,
    required this.alerts,
    required this.onTap,
  });

  final List<SystemAlert> alerts;
  final ValueChanged<SystemAlert> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final has = alerts.any((a) => !a.isInfo);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: has ? AppColors.error.withValues(alpha: 0.05) : p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(
          color: has
              ? AppColors.error.withValues(alpha: 0.25)
              : p.border.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle('Critical Alerts', color: has ? AppColors.error : null),
          AppSpacing.v12,
          if (alerts.isEmpty)
            Row(
              children: [
                const Icon(
                  Icons.verified_rounded,
                  color: AppColors.success,
                ).animate().scale(curve: Curves.elasticOut, duration: 800.ms),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    'All clear — nothing needs your attention.',
                    style: AppTextStyles.body.copyWith(color: p.textSecondary),
                  ),
                ),
              ],
            )
          else
            for (final (i, a) in alerts.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: _AlertRow(alert: a, onTap: () => onTap(a)),
              ).staggered(i),
        ],
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.alert, required this.onTap});
  final SystemAlert alert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (alert.kind) {
      AlertKind.maintenanceOn => AppColors.error,
      AlertKind.supportWaiting => AppColors.warning,
      AlertKind.registrationClosed => AppColors.info,
    };
    final icon = switch (alert.kind) {
      AlertKind.maintenanceOn => Icons.construction_rounded,
      AlertKind.supportWaiting => Icons.warning_amber_rounded,
      AlertKind.registrationClosed => Icons.person_off_rounded,
    };
    return Material(
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.brMd,
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        borderRadius: AppRadius.brMd,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Icon(icon, color: color),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  alert.title,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// Latest 5 audit logs.
class RecentAuditCard extends StatelessWidget {
  const RecentAuditCard({
    super.key,
    required this.logs,
    required this.onViewAll,
  });

  final List<AuditLogModel> logs;
  final VoidCallback onViewAll;

  static (IconData, Color) styleOf(AuditAction a) => switch (a) {
    AuditAction.roleChanged => (Icons.arrow_upward_rounded, AppColors.primary),
    AuditAction.userDeactivated => (Icons.block_rounded, AppColors.error),
    AuditAction.userReactivated => (
      Icons.check_circle_rounded,
      AppColors.success,
    ),
    AuditAction.accountCreated => (
      Icons.person_add_alt_1_rounded,
      AppColors.info,
    ),
    _ => (Icons.policy_rounded, AppColors.accent),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(
            'Recent Audit Logs',
            trailing: TextButton(
              onPressed: onViewAll,
              child: const Text('View all'),
            ),
          ),
          AppSpacing.v8,
          if (logs.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.policy_outlined,
              title: 'No logs yet',
              message: 'Every admin action is recorded here.',
            )
          else
            for (final (i, l) in logs.indexed) ...[
              if (i > 0) Divider(height: 1, color: p.border),
              _AuditRow(log: l).staggered(i),
            ],
        ],
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.log});
  final AuditLogModel log;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = RecentAuditCard.styleOf(log.action);
    final email = log.meta['email'];
    final detail = log.action == AuditAction.roleChanged
        ? '${log.action.label} → '
              '${UserRole.fromValue('${log.newValue}').label}'
        : log.action.label;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  detail,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                Text.rich(
                  TextSpan(
                    text: log.targetName,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      if (email is String)
                        TextSpan(
                          text: '  ($email)',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textHint,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'by ${log.actorName}',
                style: AppTextStyles.micro.copyWith(color: p.textSecondary),
              ),
              Text(
                Formatters.relative(log.createdAt),
                style: AppTextStyles.micro.copyWith(color: p.textHint),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
