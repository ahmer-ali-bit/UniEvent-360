import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/repositories/approval_repository.dart';
import '../logic/approval_logic.dart';
import 'approval_widgets.dart';

/// "⚠ 5 events awaiting your approval" (tap → Approvals), or an
/// all-clear strip when the queue is empty.
class PendingApprovalBanner extends StatelessWidget {
  const PendingApprovalBanner({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final has = count > 0;
    final color = has ? AppColors.accent : AppColors.success;
    Widget icon = Icon(
      has ? Icons.warning_rounded : Icons.verified_rounded,
      color: color,
      size: 26,
    );
    if (has && !AppMotion.reduced(context)) {
      icon = icon
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scaleXY(end: 1.15, duration: 900.ms, curve: Curves.easeInOut);
    }
    return Material(
      color: has ? p.accentSoft : p.successSoft,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.brMd,
        side: BorderSide(color: color.withValues(alpha: 0.45)),
      ),
      child: InkWell(
        borderRadius: AppRadius.brMd,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              AppSpacing.h12,
              Flexible(
                child: Text(
                  has
                      ? '$count ${count == 1 ? 'event' : 'events'} awaiting '
                            'your approval'
                      : 'All caught up — no events waiting',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (has) ...[
                AppSpacing.h8,
                Icon(Icons.chevron_right_rounded, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// KPI card (design): soft icon circle, label, big coloured value.
/// Narrow card → icon above the text.
class AdminKpiCard extends StatelessWidget {
  const AdminKpiCard({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    this.value,
    this.money = false,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;

  /// Null = still loading.
  final int? value;

  /// Show as "Rs. 1.2M".
  final bool money;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    final style = AppTextStyles.h2.copyWith(color: color);
    final number = v == null
        ? const SkeletonBox(width: 56, height: 26)
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: money
                ? Text(Formatters.currencyCompact(v), style: style)
                : AnimatedCount(value: v, style: style),
          );
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 170;
          final circle = Container(
            width: narrow ? 40 : 56,
            height: narrow ? 40 : 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: narrow ? 22 : 28),
          );
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              AppSpacing.v4,
              SizedBox(height: 32, child: number),
            ],
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [circle, AppSpacing.v8, text],
            );
          }
          return Row(
            children: [
              circle,
              AppSpacing.h16,
              Expanded(child: text),
            ],
          );
        },
      ),
    );
  }
}

/// One Quick Action button.
class AdminAction {
  const AdminAction(
    this.icon,
    this.label,
    this.color,
    this.onTap, {
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool filled;
}

/// Quick Actions: wide → buttons in one row; phone → tiles (rows of two
/// when there are more than three).
class AdminQuickActions extends StatelessWidget {
  const AdminQuickActions({super.key, required this.actions});
  final List<AdminAction> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Quick Actions',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v12,
          LayoutBuilder(
            builder: (context, c) {
              final row = c.maxWidth >= 520;
              final per = row || actions.length <= 3 ? actions.length : 2;
              return Column(
                children: [
                  for (var from = 0; from < actions.length; from += per) ...[
                    if (from > 0) AppSpacing.v8,
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = from; i < from + per; i++) ...[
                            if (i > from) AppSpacing.h8,
                            Expanded(
                              child: i < actions.length
                                  ? _ActionButton(
                                      action: actions[i],
                                      row: row,
                                    ).staggered(i)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.action, required this.row});

  final AdminAction action;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final a = action;
    final fg = a.filled ? Colors.white : a.color;
    final label = Text(
      a.label,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodyMedium.copyWith(
        color: fg,
        fontWeight: FontWeight.w600,
      ),
    );
    return AppPressable(
      onTap: a.onTap,
      borderRadius: AppRadius.brMd,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: row ? AppSpacing.md : AppSpacing.lg,
        ),
        decoration: BoxDecoration(
          color: a.filled ? a.color : a.color.withValues(alpha: 0.04),
          borderRadius: AppRadius.brMd,
          border: Border.all(color: a.color.withValues(alpha: 0.6)),
          boxShadow: a.filled
              ? [
                  BoxShadow(
                    color: a.color.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: row
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(a.icon, color: fg, size: 22),
                  AppSpacing.h8,
                  Flexible(child: label),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(a.icon, color: fg, size: 26),
                  AppSpacing.v8,
                  label,
                ],
              ),
      ),
    );
  }
}

/// "Recent Activity" timeline (latest 3 audit logs).
class RecentActivityCard extends StatelessWidget {
  const RecentActivityCard({
    super.key,
    required this.logs,
    required this.myUid,
    required this.onViewAll,
  });

  final List<AuditLogModel> logs;
  final String? myUid;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 20, color: p.textPrimary),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  'Recent Activity',
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
              ),
            ],
          ),
          AppSpacing.v16,
          if (logs.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.history_rounded,
              title: 'No activity yet',
              message: 'Admin actions show here.',
            )
          else
            for (final (i, l) in logs.indexed)
              _TimelineItem(
                log: l,
                myUid: myUid,
                last: i == logs.length - 1,
              ).staggered(i),
          AppSpacing.v8,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onViewAll,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('View all activity'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({
    required this.log,
    required this.myUid,
    required this.last,
  });

  final AuditLogModel log;
  final String? myUid;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = activityStyle(log.action);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, size: 16, color: Colors.white),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: p.border,
                  ),
                ),
            ],
          ),
          AppSpacing.h12,
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: last ? 0 : AppSpacing.lg,
                top: 4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ApprovalLogic.activityText(log, myUid),
                    style: AppTextStyles.body.copyWith(color: p.textPrimary),
                  ),
                  Text(
                    Formatters.relative(log.createdAt),
                    style: AppTextStyles.caption.copyWith(color: p.textHint),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Active Events (Live)": top 3 with attendance progress.
class LiveEventsCard extends StatelessWidget {
  const LiveEventsCard({super.key, required this.live});

  final List<LiveEvent> live;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget dot = Container(
      width: 10,
      height: 10,
      decoration: const BoxDecoration(
        color: AppColors.success,
        shape: BoxShape.circle,
      ),
    );
    if (live.isNotEmpty && !AppMotion.reduced(context)) {
      dot = dot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .fade(begin: 1, end: 0.3, duration: 800.ms);
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              dot,
              AppSpacing.h12,
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Active Events ',
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                    children: [
                      TextSpan(
                        text: '(Live)',
                        style: AppTextStyles.body.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.v16,
          if (live.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.sensors_off_rounded,
              title: 'No live events right now',
              message: 'Events that are happening show here.',
            )
          else
            for (final (i, l) in live.indexed) _LiveRow(live: l).staggered(i),
        ],
      ),
    );
  }
}

class _LiveRow extends StatelessWidget {
  const _LiveRow({required this.live});

  final LiveEvent live;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = live.event;
    final cap = e.totalCapacity;
    final came = live.stats.valid;
    final ratio = cap == 0 ? 0.0 : (came / cap).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          EventThumb(event: e, size: 56),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    AppSpacing.h8,
                    const StatusBadge.custom(
                      label: 'LIVE',
                      color: AppColors.error,
                      dense: true,
                    ),
                  ],
                ),
                AppSpacing.v4,
                Text(
                  '${Formatters.number(came)} / ${Formatters.number(cap)} '
                  'attending',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v4,
                Row(
                  children: [
                    Expanded(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: ratio),
                        duration: AppMotion.of(context, AppMotion.slow),
                        curve: AppMotion.enter,
                        builder: (_, v, _) => ClipRRect(
                          borderRadius: AppRadius.brSm,
                          child: LinearProgressIndicator(
                            value: v,
                            minHeight: 6,
                            color: AppColors.success,
                            backgroundColor: p.surfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    AppSpacing.h8,
                    Text(
                      '${(ratio * 100).round()}%',
                      style: AppTextStyles.micro.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
