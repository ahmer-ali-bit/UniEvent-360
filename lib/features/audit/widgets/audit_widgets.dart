import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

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
import '../../../data/models/user_model.dart';
import '../logic/audit_logic.dart';

/// Icon + colour of each kind (timeline circle, Action Type pill).
(IconData, Color) auditStyle(AuditKind k) => switch (k) {
  AuditKind.promotion => (Icons.trending_up_rounded, AppColors.success),
  AuditKind.demotion => (Icons.trending_down_rounded, AppColors.accent),
  AuditKind.scope => (Icons.account_tree_rounded, AppColors.info),
  AuditKind.approval => (Icons.verified_user_rounded, AppColors.info),
  AuditKind.rejection => (Icons.cancel_rounded, AppColors.error),
  AuditKind.refund => (Icons.gpp_bad_rounded, AppColors.error),
  AuditKind.cancellation => (Icons.block_rounded, AppColors.accent),
  AuditKind.deactivation => (
    Icons.person_off_rounded,
    AppColors.roleSuperAdmin,
  ),
  AuditKind.reactivation => (Icons.how_to_reg_rounded, AppColors.success),
  AuditKind.account => (Icons.person_add_alt_1_rounded, AppColors.primary),
  AuditKind.venue => (Icons.location_city_rounded, AppColors.roleOrganizer),
  AuditKind.settings => (Icons.tune_rounded, AppColors.primary),
  AuditKind.completion => (Icons.task_alt_rounded, AppColors.success),
};

// ───────────────────────── Header pieces ─────────────────────────

/// Web heading button: icon above label (Export / Search).
class AuditSquareButton extends StatelessWidget {
  const AuditSquareButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = active ? AppColors.primary : p.textPrimary;
    return Tooltip(
      message: label,
      child: AppPressable(
        onTap: busy ? null : onTap,
        borderRadius: AppRadius.brMd,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: active ? p.primarySoft : p.surface,
            borderRadius: AppRadius.brMd,
            border: Border.all(color: active ? AppColors.primary : p.border),
            boxShadow: cleanShadow(context),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              else
                Icon(icon, size: 26, color: color),
              AppSpacing.v4,
              Text(label, style: AppTextStyles.caption.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Web filter: label above a dropdown-like box.
class AuditFilterField extends StatelessWidget {
  const AuditFilterField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final String value;
  final IconData? icon;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v8,
        Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Material(
            color: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.brSm,
              side: BorderSide(color: p.border),
            ),
            child: InkWell(
              borderRadius: AppRadius.brSm,
              onTap: enabled ? onTap : null,
              child: SizedBox(
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      if (icon case final i?) ...[
                        Icon(i, size: 20, color: p.textSecondary),
                        AppSpacing.h8,
                      ],
                      Expanded(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: p.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Phone filter chip with a chevron (tinted when a filter is set).
class AuditFilterPill extends StatelessWidget {
  const AuditFilterPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = active ? AppColors.primary : p.textPrimary;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: AppPressable(
        onTap: enabled ? onTap : null,
        borderRadius: AppRadius.brPill,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          constraints: const BoxConstraints(maxWidth: 230),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: active ? p.primarySoft : p.surface,
            borderRadius: AppRadius.brPill,
            border: Border.all(
              color: active
                  ? AppColors.primary.withValues(alpha: 0.4)
                  : p.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              AppSpacing.h4,
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// "2,345 logged events this month".
class AuditCountBanner extends StatelessWidget {
  const AuditCountBanner({
    super.key,
    required this.total,
    required this.phrase,
    required this.matching,
  });

  final int? total;
  final String phrase;

  /// Action / actor / search set → "matching events".
  final bool matching;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = total;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.infoSoft,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: AppColors.info.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF3B82F6), AppColors.info],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Icon(
              Icons.bar_chart_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          AppSpacing.h16,
          Expanded(
            child: n == null
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: SkeletonBox(width: 180, height: 18),
                  )
                : Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      AnimatedCount(
                        value: n,
                        formatter: (v) => Formatters.number(v.round()),
                        style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                      ),
                      Text(
                        ' ${matching ? 'matching' : 'logged'} '
                        '${n == 1 ? 'event' : 'events'} ',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        phrase,
                        style: AppTextStyles.body.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Amber "Logs cannot be edited or deleted".
class AuditLockBanner extends StatelessWidget {
  const AuditLockBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.warningSoft,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_rounded, size: 20, color: p.textPrimary),
          AppSpacing.h8,
          Expanded(
            child: Text(
              'Logs cannot be edited or deleted',
              style: AppTextStyles.bodyMedium.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Timeline ─────────────────────────

/// One timeline row: rail + dot, coloured circle, card (expands inline).
class AuditTimelineTile extends StatelessWidget {
  const AuditTimelineTile({
    super.key,
    required this.log,
    required this.expanded,
    required this.onToggle,
    required this.compact,
    this.first = false,
    this.last = false,
    this.actor,
    this.target,
  });

  final AuditLogModel log;
  final bool expanded;
  final VoidCallback onToggle;

  /// Phone: narrower rail, time under the text.
  final bool compact;
  final bool first;
  final bool last;

  /// Loaded users (emails) — null until read.
  final UserModel? actor;
  final UserModel? target;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = auditStyle(AuditLogic.kind(log));
    final rail = compact ? 12.0 : 40.0;
    final circle = compact ? 40.0 : 56.0;
    final dotTop = compact ? 22.0 : 28.0;
    return Stack(
      children: [
        Positioned(
          left: rail / 2 - 1,
          top: first ? dotTop : 0,
          bottom: last ? null : 0,
          height: last ? dotTop : null,
          width: 2,
          child: ColoredBox(color: p.border),
        ),
        Positioned(
          left: rail / 2 - 5,
          top: dotTop - 5,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: expanded ? AppColors.primary : p.textHint,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            left: rail + (compact ? 6 : 12),
            bottom: AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedScale(
                scale: expanded ? 1.08 : 1,
                duration: AppMotion.of(context, AppMotion.normal),
                curve: Curves.easeOutBack,
                child: Container(
                  width: circle,
                  height: circle,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: circle * 0.48),
                ),
              ),
              SizedBox(width: compact ? AppSpacing.sm : AppSpacing.xl),
              Expanded(
                child: _TileCard(
                  log: log,
                  expanded: expanded,
                  compact: compact,
                  onToggle: onToggle,
                  actor: actor,
                  target: target,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TileCard extends StatefulWidget {
  const _TileCard({
    required this.log,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.actor,
    required this.target,
  });

  final AuditLogModel log;
  final bool expanded;
  final bool compact;
  final VoidCallback onToggle;
  final UserModel? actor;
  final UserModel? target;

  @override
  State<_TileCard> createState() => _TileCardState();
}

class _TileCardState extends State<_TileCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final log = widget.log;
    final expanded = widget.expanded;
    final compact = widget.compact;
    final detail = AuditLogic.detail(log);
    final roleLine = switch (AuditLogic.kind(log)) {
      AuditKind.promotion || AuditKind.demotion => true,
      _ => false,
    };
    final time = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule_rounded, size: 16, color: p.textSecondary),
        AppSpacing.h4,
        Flexible(
          child: Text(
            compact
                ? AuditLogic.whenShort(log.createdAt)
                : AuditLogic.when(log.createdAt),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
    final toggle = _ToggleLabel(expanded: expanded, compact: compact);
    final summary = Padding(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AuditLogic.title(log),
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
                AppSpacing.v4,
                Text.rich(
                  TextSpan(
                    style: AppTextStyles.body.copyWith(color: p.textPrimary),
                    children: [
                      TextSpan(text: log.actorName),
                      TextSpan(
                        text: '  →  ',
                        style: TextStyle(color: p.textSecondary),
                      ),
                      TextSpan(
                        text: '${AuditLogic.verb(log)} ',
                        style: TextStyle(color: p.textSecondary),
                      ),
                      TextSpan(
                        text: log.targetName,
                        style: const TextStyle(
                          color: AppColors.info,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (detail case (final k, final v)) ...[
                  AppSpacing.v4,
                  Text.rich(
                    TextSpan(
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                      children: [
                        TextSpan(text: '$k: '),
                        TextSpan(
                          text: v,
                          style: TextStyle(
                            color: roleLine ? AppColors.success : p.textPrimary,
                            fontWeight: roleLine ? FontWeight.w600 : null,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (compact) ...[
                  AppSpacing.v8,
                  Row(
                    children: [
                      Expanded(child: time),
                      AppSpacing.h8,
                      toggle,
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!compact) ...[
            AppSpacing.h16,
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [time, AppSpacing.v24, toggle],
            ),
          ],
        ],
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brMd,
          border: Border.all(
            color: expanded
                ? AppColors.info.withValues(alpha: 0.5)
                : _hover
                ? AppColors.primary.withValues(alpha: 0.3)
                : p.border,
            width: expanded ? 1.4 : 1,
          ),
          boxShadow: cleanShadow(context, raised: _hover || expanded),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: widget.onToggle,
                child: Semantics(
                  button: true,
                  label: expanded ? 'View less' : 'View details',
                  child: summary,
                ),
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.normal),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: expanded
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Divider(height: 1, color: p.border),
                          Padding(
                            padding: EdgeInsets.all(
                              compact ? AppSpacing.sm : AppSpacing.md,
                            ),
                            child: AuditDetailsPanel(
                              log: log,
                              actor: widget.actor,
                              target: widget.target,
                            ).fadeInUp(),
                          ),
                          InkWell(
                            onTap: widget.onToggle,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.xs,
                                bottom: AppSpacing.md,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'View Less',
                                    style: AppTextStyles.bodyMedium.copyWith(
                                      color: AppColors.info,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  AppSpacing.h4,
                                  const Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    color: AppColors.info,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToggleLabel extends StatelessWidget {
  const _ToggleLabel({required this.expanded, required this.compact});

  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          expanded ? 'Hide' : 'View Details',
          style: (compact ? AppTextStyles.caption : AppTextStyles.bodyMedium)
              .copyWith(color: p.textPrimary, fontWeight: FontWeight.w600),
        ),
        AnimatedRotation(
          turns: expanded ? 0.25 : 0,
          duration: AppMotion.of(context, AppMotion.fast),
          child: Icon(
            Icons.chevron_right_rounded,
            size: compact ? 18 : 22,
            color: p.textPrimary,
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Details ─────────────────────────

/// "Log Details" (2 columns on wide cards) + "Changes (Diff View)".
class AuditDetailsPanel extends StatelessWidget {
  const AuditDetailsPanel({
    super.key,
    required this.log,
    this.actor,
    this.target,
  });

  final AuditLogModel log;
  final UserModel? actor;
  final UserModel? target;

  static String _person(String name, String? email) =>
      email == null || email.isEmpty ? name : '$name ($email)';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final kind = AuditLogic.kind(log);
    final (_, color) = auditStyle(kind);
    final targetEmail = AuditLogic.targetEmail(log) ?? target?.email;
    final left = <Widget>[
      _Row(
        label: 'Event ID',
        child: Row(
          children: [
            Flexible(
              child: SelectableText(
                log.id,
                style: AppTextStyles.caption.copyWith(
                  color: p.textPrimary,
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Inter'],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Copy event ID',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: log.id));
                context.showToast('Event ID copied');
              },
              icon: Icon(Icons.copy_rounded, color: p.textSecondary),
            ),
          ],
        ),
      ),
      _Row(
        label: 'Action Type',
        child: Align(
          alignment: Alignment.centerLeft,
          child: SoftPill(label: kind.label, color: color),
        ),
      ),
      _Row(
        label: 'Actor (User)',
        icon: Icons.person_outline_rounded,
        text: _person(log.actorName, actor?.email),
      ),
      _Row(
        label: 'Target',
        icon: log.targetType == 'user'
            ? Icons.person_outline_rounded
            : Icons.label_outline_rounded,
        text: _person(log.targetName, targetEmail),
      ),
      _Row(label: 'Description', text: AuditLogic.description(log)),
    ];
    final right = <Widget>[
      _Row(label: 'Timestamp', text: '${AuditLogic.when(log.createdAt)} (PKT)'),
      _Row(label: 'Actor Role', text: log.actorRole.label),
      _Row(
        label: 'Device',
        icon: Icons.devices_rounded,
        text: AuditLogic.device(log),
      ),
      _Row(label: 'Target ID', text: log.targetId),
    ];
    final changes = AuditLogic.diff(log);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.infoSoft.withValues(alpha: 0.45),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: AppColors.info.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _PanelTitle(icon: Icons.shield_rounded, title: 'Log Details'),
          AppSpacing.v12,
          LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth < 600) {
                return Column(children: [...left, ...right]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 11, child: Column(children: left)),
                  Container(
                    width: 1,
                    height: 190,
                    margin: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    color: p.border,
                  ),
                  Expanded(flex: 9, child: Column(children: right)),
                ],
              );
            },
          ),
          Divider(height: AppSpacing.xxl, color: p.border),
          const _PanelTitle(
            icon: Icons.balance_rounded,
            title: 'Changes (Diff View)',
          ),
          AppSpacing.v12,
          if (changes.isEmpty)
            Text(
              'No field values were stored for this action.',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            )
          else
            AuditDiffTable(changes: changes),
        ],
      ),
    );
  }
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.info),
        AppSpacing.h8,
        Flexible(
          child: Text(
            title,
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.info,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, this.text, this.icon, this.child});

  final String label;
  final String? text;
  final IconData? icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          AppSpacing.h8,
          Expanded(
            child:
                child ??
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (icon case final i?) ...[
                      Icon(i, size: 16, color: p.textSecondary),
                      AppSpacing.h4,
                    ],
                    Expanded(
                      child: Text(
                        text ?? '—',
                        style: AppTextStyles.caption.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
          ),
        ],
      ),
    );
  }
}

/// Field | Old (red pill) → New (green pill).
class AuditDiffTable extends StatelessWidget {
  const AuditDiffTable({super.key, required this.changes});

  final List<AuditChange> changes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 480;
        TextStyle head() => AppTextStyles.caption.copyWith(
          color: p.textPrimary,
          fontWeight: FontWeight.w700,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!narrow)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(flex: 3, child: Text('Field', style: head())),
                    Expanded(flex: 4, child: Text('Old Value', style: head())),
                    const SizedBox(width: 32),
                    Expanded(flex: 4, child: Text('New Value', style: head())),
                  ],
                ),
              ),
            Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: AppRadius.brSm,
                border: Border.all(color: p.border),
              ),
              child: Column(
                children: [
                  for (final (i, ch) in changes.indexed) ...[
                    if (i > 0) Divider(height: 1, color: p.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm + 2,
                      ),
                      child: narrow ? _narrow(context, ch) : _wide(context, ch),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _field(BuildContext context, AuditChange ch) => Text(
    ch.field,
    style: AppTextStyles.caption.copyWith(
      color: context.palette.textPrimary,
      fontWeight: FontWeight.w600,
    ),
  );

  Widget _arrow(BuildContext context) => Icon(
    Icons.arrow_forward_rounded,
    size: 16,
    color: context.palette.textSecondary,
  );

  Widget _wide(BuildContext context, AuditChange ch) => Row(
    children: [
      Expanded(flex: 3, child: _field(context, ch)),
      Expanded(
        flex: 4,
        child: Align(
          alignment: Alignment.centerLeft,
          child: _Value(ch.oldValue, color: AppColors.error),
        ),
      ),
      SizedBox(width: 32, child: _arrow(context)),
      Expanded(
        flex: 4,
        child: Align(
          alignment: Alignment.centerLeft,
          child: _Value(ch.newValue, color: AppColors.success),
        ),
      ),
    ],
  );

  Widget _narrow(BuildContext context, AuditChange ch) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _field(context, ch),
      AppSpacing.v4,
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Value(ch.oldValue, color: AppColors.error),
          _arrow(context),
          _Value(ch.newValue, color: AppColors.success),
        ],
      ),
    ],
  );
}

class _Value extends StatelessWidget {
  const _Value(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (text == '—') {
      return Text(
        text,
        style: AppTextStyles.caption.copyWith(
          color: context.palette.textSecondary,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppRadius.brSm,
      ),
      child: Text(text, style: AppTextStyles.caption.copyWith(color: color)),
    );
  }
}

// ───────────────────────── Pickers ─────────────────────────

/// "All Actors" choice in the actor picker.
const allActors = AuditActor(
  uid: '',
  name: 'All Actors',
  role: UserRole.student,
);

/// Actor picker body: search staff by name, "All Actors" first.
class ActorPicker extends StatefulWidget {
  const ActorPicker({super.key, required this.search, required this.selected});

  final Future<List<UserModel>> Function(String query) search;
  final String? selected;

  @override
  State<ActorPicker> createState() => _ActorPickerState();
}

class _ActorPickerState extends State<ActorPicker> {
  late Future<List<UserModel>> _results = widget.search('');

  void _query(String q) => setState(() => _results = widget.search(q));

  Widget _tile(AuditActor a, {String? subtitle, required bool all}) {
    final p = context.palette;
    final selected = (widget.selected ?? '') == a.uid;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: all
          ? CircleAvatar(
              backgroundColor: p.primarySoft,
              child: const Icon(Icons.groups_rounded, color: AppColors.primary),
            )
          : AppAvatar(name: a.name, size: 40),
      title: Text(
        a.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
      trailing: selected
          ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
          : null,
      onTap: () => Navigator.of(context).pop(a),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchBar(hint: 'Search staff by name', onChanged: _query),
        AppSpacing.v8,
        _tile(allActors, subtitle: 'Every staff member', all: true),
        Divider(height: 1, color: p.border),
        FutureBuilder<List<UserModel>>(
          future: _results,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: ShimmerList(
                  itemCount: 3,
                  layout: ShimmerLayout.compact,
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                ),
              );
            }
            if (s.hasError) {
              return const ErrorState(
                compact: true,
                message: 'Could not load staff. Try again.',
              );
            }
            final users = s.data ?? const [];
            if (users.isEmpty) {
              return const EmptyState(
                compact: true,
                icon: Icons.person_search_outlined,
                title: 'No staff found',
                message: 'Only organizers and admins appear here.',
              );
            }
            return Column(
              children: [
                for (final (i, u) in users.indexed)
                  _tile(
                    AuditActor(uid: u.uid, name: u.name, role: u.role),
                    subtitle: '${u.role.label} · ${u.email}',
                    all: false,
                  ).staggered(i < 8 ? i : 8),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One option in the action / date / export pickers.
class AuditOptionTile extends StatelessWidget {
  const AuditOptionTile({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color,
    this.subtitle,
    this.selected = false,
  });

  final String label;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = color ?? AppColors.primary;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: icon == null
          ? null
          : Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: c),
            ),
      title: Text(
        label,
        style: AppTextStyles.bodyMedium.copyWith(
          color: selected ? AppColors.primary : p.textPrimary,
          fontWeight: selected ? FontWeight.w700 : null,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: AppColors.primary)
          : null,
      onTap: onTap,
    );
  }
}

/// Timeline loading placeholder.
class AuditTimelineSkeleton extends StatelessWidget {
  const AuditTimelineSkeleton({super.key, required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: compact ? 18 : 52),
                SkeletonBox(
                  width: compact ? 40 : 56,
                  height: compact ? 40 : 56,
                  circle: true,
                ),
                SizedBox(width: compact ? AppSpacing.sm : AppSpacing.xl),
                Expanded(
                  child: SkeletonBox(
                    height: compact ? 96 : 104,
                    radius: AppRadius.md,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
