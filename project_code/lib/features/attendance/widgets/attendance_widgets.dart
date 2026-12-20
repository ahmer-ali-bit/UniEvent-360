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
import '../../../data/models/booking_models.dart';
import '../../../data/models/volunteer_models.dart';
import '../../inventory/widgets/inventory_widgets.dart';
import '../logic/attendance_logic.dart';

Color attendancePhaseColor(AttendancePhase p) => switch (p) {
  AttendancePhase.live => AppColors.error,
  AttendancePhase.upcoming => AppColors.warning,
  AttendancePhase.ended => AppColors.lightTextSecondary,
};

Color feedColor(FeedKind k) => switch (k) {
  FeedKind.valid => AppColors.success,
  FeedKind.walkIn => AppColors.info,
  FeedKind.rejected => AppColors.error,
};

/// Breathing dot (LIVE badge, "Live updates"). Still when [pulse] is off
/// or reduce-motion is on.
class PulseDot extends StatelessWidget {
  const PulseDot({
    super.key,
    required this.color,
    this.size = 8,
    this.pulse = true,
  });

  final Color color;
  final double size;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: size),
        ],
      ),
    );
    if (!pulse || AppMotion.reduced(context)) return dot;
    return dot
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .fade(begin: 1, end: 0.3, duration: 800.ms)
        .scale(
          begin: const Offset(1, 1),
          end: const Offset(0.75, 0.75),
          duration: 800.ms,
        );
  }
}

/// Top-right "● LIVE" / "UPCOMING" / "ENDED" pill.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, required this.phase, required this.listening});

  final AttendancePhase phase;
  final bool listening;

  @override
  Widget build(BuildContext context) {
    final c = attendancePhaseColor(phase);
    final live = phase == AttendancePhase.live;
    return Semantics(
      label: live ? 'Live' : phase.label.toLowerCase(),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.normal),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: c.withValues(alpha: live ? 0.14 : 0.10),
          borderRadius: AppRadius.brPill,
          border: Border.all(color: c.withValues(alpha: 0.45)),
          boxShadow: live
              ? [
                  BoxShadow(
                    color: c.withValues(alpha: 0.25),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PulseDot(color: c, pulse: live && listening),
            AppSpacing.h8,
            Text(
              phase.label,
              style: AppTextStyles.label.copyWith(
                color: c,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded tinted icon square.
class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.icon,
    required this.color,
    this.size = 40,
    this.solid = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final bool solid;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: solid ? color : color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(icon, size: size * 0.55, color: solid ? Colors.white : color),
  );
}

/// Event selector: my assigned event + date; chevron when I have more.
class AttendanceEventCard extends StatelessWidget {
  const AttendanceEventCard({
    super.key,
    required this.assignment,
    required this.onTap,
  });

  final VolunteerAssignment assignment;

  /// Null when this is my only assignment.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assignment;
    return CleanCard(
      onTap: onTap,
      semanticLabel: 'Event ${a.eventTitle}',
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          const _IconTile(
            icon: Icons.calendar_month_outlined,
            color: AppColors.primary,
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.eventTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
                Text(
                  '${Formatters.shortDate(a.eventStartAt)} · '
                  '${Formatters.timeRange(a.eventStartAt, a.eventEndAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          if (onTap != null) ...[
            AppSpacing.h8,
            Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          ],
        ],
      ),
    );
  }
}

/// "Main Hall | Gate 2   YOU".
class MyGateCard extends StatelessWidget {
  const MyGateCard({super.key, required this.assignment});

  final VolunteerAssignment assignment;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assignment;
    final place = a.venueName.trim().isEmpty ? a.eventTitle : a.venueName;
    return CleanCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          const _IconTile(
            icon: Icons.door_front_door_outlined,
            color: AppColors.accent,
            solid: true,
          ),
          AppSpacing.h12,
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: place),
                  TextSpan(
                    text: '  |  ',
                    style: TextStyle(color: p.textHint),
                  ),
                  TextSpan(
                    text: a.gate,
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            ),
          ),
          AppSpacing.h8,
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: AppRadius.brSm,
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              'YOU',
              style: AppTextStyles.micro.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One cell of the 2 × 2 stat grid.
class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.right,
    required this.bottom,
  });

  final IconData icon;
  final String label;
  final int value;
  final Color color;

  /// Draw the divider on this side.
  final bool right;
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = BorderSide(color: p.border);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        border: Border(
          right: right ? line : BorderSide.none,
          bottom: bottom ? line : BorderSide.none,
        ),
      ),
      child: Semantics(
        label: '$label $value',
        excludeSemantics: true,
        child: Column(
          children: [
            Icon(icon, color: color, size: 26),
            AppSpacing.v4,
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: AppTextStyles.caption.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedCount(
                value: value,
                style: AppTextStyles.stat.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Big ring (entered / sold) + Valid / Rejected / Walk-ins / Pending.
class AttendanceRingCard extends StatelessWidget {
  const AttendanceRingCard({super.key, required this.summary});

  final AttendanceSummary summary;

  Widget _ring(BuildContext context, double size) {
    final p = context.palette;
    final s = summary;
    final color = context.isDark ? AppColors.accent : AppColors.primary;
    return Semantics(
      label: '${s.percent} percent. ${s.entered} of ${s.total} tickets entered',
      excludeSemantics: true,
      child: ProgressRing(
        value: s.ratio,
        size: size,
        strokeWidth: size * 0.075,
        color: color,
        center: Padding(
          padding: EdgeInsets.all(size * 0.14),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedCount(
                  value: s.percent,
                  suffix: '%',
                  style: AppTextStyles.display.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${s.entered}',
                        style: const TextStyle(color: AppColors.accent),
                      ),
                      TextSpan(
                        text: ' / ${s.total}',
                        style: TextStyle(color: p.textSecondary),
                      ),
                    ],
                  ),
                  style: AppTextStyles.h3,
                ),
                Text(
                  'Entered / Total Tickets',
                  style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _grid(BuildContext context) {
    final p = context.palette;
    final s = summary;
    return Container(
      decoration: BoxDecoration(
        color: p.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  icon: Icons.person_outline_rounded,
                  label: 'Valid Entries',
                  value: s.entered,
                  color: AppColors.success,
                  right: true,
                  bottom: true,
                ),
              ),
              Expanded(
                child: _StatCell(
                  icon: Icons.gpp_bad_outlined,
                  label: 'Rejected',
                  value: s.rejected,
                  color: AppColors.error,
                  right: false,
                  bottom: true,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  icon: Icons.directions_walk_rounded,
                  label: 'Walk-ins',
                  value: s.walkIns,
                  color: AppColors.info,
                  right: true,
                  bottom: false,
                ),
              ),
              Expanded(
                child: _StatCell(
                  icon: Icons.schedule_rounded,
                  label: 'Pending',
                  value: s.pending,
                  color: AppColors.warning,
                  right: false,
                  bottom: false,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 300) {
            final size = (c.maxWidth * 0.7).clamp(120.0, 200.0);
            return Column(
              children: [_ring(context, size), AppSpacing.v16, _grid(context)],
            );
          }
          final size = (c.maxWidth * 0.44).clamp(120.0, 210.0);
          return Row(
            children: [
              _ring(context, size),
              AppSpacing.h16,
              Expanded(child: _grid(context)),
            ],
          );
        },
      ),
    );
  }
}

/// Card title row with a leading icon.
class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.icon,
    required this.title,
    this.color,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 22, color: color ?? p.textPrimary),
        AppSpacing.h12,
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Animated horizontal bar (0..1).
class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: AppRadius.brPill,
      child: Container(
        height: 10,
        color: p.surfaceVariant,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: ratio.clamp(0.0, 1.0)),
          duration: AppMotion.of(context, AppMotion.slow),
          curve: AppMotion.enter,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: AppRadius.brPill,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Gate 2 (YOU) ████ 77 scans ›" — tap filters Recent Scans.
class GateBarRow extends StatelessWidget {
  const GateBarRow({
    super.key,
    required this.row,
    required this.ratio,
    required this.selected,
    required this.onTap,
  });

  final GateRow row;
  final double ratio;
  final bool selected;
  final VoidCallback onTap;

  Color get _color {
    if (row.mine) return AppColors.accent;
    if (!row.open) return AppColors.lightTextHint;
    return AppColors.info;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = _color;
    final tag = row.mine ? ' (YOU)' : (row.open ? '' : ' (Closed)');
    final count = '${row.scans} ${row.scans == 1 ? 'scan' : 'scans'}';
    final label = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: row.gate),
          if (tag.isNotEmpty)
            TextSpan(
              text: tag,
              style: TextStyle(
                color: row.mine ? AppColors.accent : p.textSecondary,
                fontWeight: row.mine ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
    );
    final countText = Text(
      count,
      maxLines: 1,
      style: AppTextStyles.label.copyWith(
        color: row.mine ? AppColors.accent : p.textPrimary,
        fontWeight: FontWeight.w700,
      ),
    );
    final trailing = Icon(
      row.open ? Icons.chevron_right_rounded : Icons.lock_outline_rounded,
      size: 20,
      color: row.mine ? AppColors.accent : p.textHint,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${row.gate}$tag, $count',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.brMd,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm + 2,
            ),
            decoration: BoxDecoration(
              color: selected ? c.withValues(alpha: 0.10) : Colors.transparent,
              borderRadius: AppRadius.brMd,
              border: Border.all(
                color: selected ? c.withValues(alpha: 0.5) : Colors.transparent,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final tile = _IconTile(
                  icon: Icons.door_front_door_outlined,
                  color: c,
                  size: 36,
                  solid: row.open,
                );
                if (box.maxWidth < 420) {
                  return Row(
                    children: [
                      tile,
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: label),
                                AppSpacing.h8,
                                countText,
                              ],
                            ),
                            AppSpacing.v8,
                            _Bar(ratio: ratio, color: c),
                          ],
                        ),
                      ),
                      AppSpacing.h8,
                      trailing,
                    ],
                  );
                }
                return Row(
                  children: [
                    tile,
                    AppSpacing.h12,
                    Expanded(flex: 4, child: label),
                    AppSpacing.h12,
                    Expanded(
                      flex: 4,
                      child: _Bar(ratio: ratio, color: c),
                    ),
                    AppSpacing.h16,
                    SizedBox(
                      width: 84,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: countText,
                        ),
                      ),
                    ),
                    AppSpacing.h8,
                    trailing,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// "Gate-wise Breakdown" card.
class GateBreakdownCard extends StatelessWidget {
  const GateBreakdownCard({
    super.key,
    required this.rows,
    required this.selected,
    required this.onTap,
  });

  final List<GateRow> rows;

  /// Gate the feed is filtered to.
  final String? selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            icon: Icons.bar_chart_rounded,
            title: 'Gate-wise Breakdown',
            trailing: Tooltip(
              message: 'Tap a gate to see only its scans',
              child: Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: p.textHint,
              ),
            ),
          ),
          AppSpacing.v12,
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) AppSpacing.v4,
            GateBarRow(
              key: ValueKey('gate-${r.gate}'),
              row: r,
              ratio: AttendanceLogic.barRatio(r, rows),
              selected: selected == r.gate,
              onTap: () => onTap(r.gate),
            ).staggered(i),
          ],
        ],
      ),
    );
  }
}

/// Valid / Walk-in / Rejected chip.
class FeedChip extends StatelessWidget {
  const FeedChip({super.key, required this.kind});

  final FeedKind kind;

  @override
  Widget build(BuildContext context) {
    final c = feedColor(kind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: AppRadius.brSm,
      ),
      child: Text(
        kind.label,
        maxLines: 1,
        style: AppTextStyles.label.copyWith(
          color: c,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Green "NEW" tag on the newest live row.
class _NewTag extends StatelessWidget {
  const _NewTag();

  @override
  Widget build(BuildContext context) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: AppColors.success,
          borderRadius: AppRadius.brSm,
        ),
        child: Text(
          'NEW',
          style: AppTextStyles.micro.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
      ).animate().scale(
        begin: const Offset(0.6, 0.6),
        duration: AppMotion.of(context, AppMotion.normal),
        curve: Curves.easeOutBack,
      );
}

/// One Recent Scans line. [wide] = table row (web).
class FeedRow extends StatelessWidget {
  const FeedRow({
    super.key,
    required this.scan,
    required this.isNew,
    required this.onTap,
    this.wide = false,
  });

  final ScanModel scan;
  final bool isNew;
  final VoidCallback onTap;
  final bool wide;

  Widget _cell(String text, TextStyle style) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = scan;
    final name = AttendanceLogic.title(s);
    final time = AttendanceLogic.clock(s.at);
    final kind = AttendanceLogic.kind(s);
    final nameStyle = AppTextStyles.bodyMedium.copyWith(
      color: p.textPrimary,
      fontWeight: FontWeight.w600,
    );
    final sub = AppTextStyles.caption.copyWith(color: p.textSecondary);
    final chevron = Icon(
      Icons.chevron_right_rounded,
      color: p.textHint,
      size: 20,
    );
    final Widget content;
    if (wide) {
      content = Row(
        children: [
          SizedBox(
            width: 44,
            child: isNew ? const _NewTag() : const SizedBox.shrink(),
          ),
          AppAvatar(name: name, size: 36),
          AppSpacing.h12,
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cell(name, nameStyle),
                _cell(s.ticketCode ?? s.result.label, sub),
              ],
            ),
          ),
          Expanded(flex: 2, child: _cell(s.tierName ?? '—', sub)),
          Expanded(flex: 2, child: _cell(time, sub)),
          Expanded(flex: 2, child: _cell(s.gate, nameStyle)),
          Expanded(flex: 3, child: _cell(s.volunteerName, sub)),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FeedChip(kind: kind),
            ),
          ),
          chevron,
        ],
      );
    } else {
      content = LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 290;
          return Row(
            children: [
              // NEW sits on the avatar → every row keeps its columns.
              SizedBox(
                width: 40,
                height: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    AppAvatar(name: name, size: 36),
                    if (isNew) const Positioned(bottom: -2, child: _NewTag()),
                  ],
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _cell(name, nameStyle),
                    _cell(narrow ? '$time · ${s.gate}' : time, sub),
                  ],
                ),
              ),
              AppSpacing.h8,
              // Fixed columns → chips and gates line up row to row.
              SizedBox(
                width: 72,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: FeedChip(kind: kind),
                  ),
                ),
              ),
              if (!narrow) ...[
                AppSpacing.h8,
                SizedBox(
                  width: 48,
                  child: _cell(
                    s.gate,
                    AppTextStyles.caption.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              AppSpacing.h4,
              chevron,
            ],
          );
        },
      );
    }
    return Semantics(
      button: true,
      label: '$name, ${kind.label}, ${s.gate}, $time',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.slow),
            padding: EdgeInsets.symmetric(
              horizontal: wide ? AppSpacing.md : AppSpacing.sm,
              vertical: AppSpacing.sm + 2,
            ),
            decoration: BoxDecoration(
              color: isNew
                  ? AppColors.success.withValues(alpha: 0.08)
                  : Colors.transparent,
              border: Border(
                left: BorderSide(
                  color: isNew ? AppColors.success : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Column titles above the web feed table.
class _FeedHeader extends StatelessWidget {
  const _FeedHeader();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.micro.copyWith(
      color: p.textSecondary,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    );
    Widget cell(String t, int flex) => Expanded(
      flex: flex,
      child: Text(t, maxLines: 1, style: style),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: p.surfaceVariant.withValues(alpha: 0.6),
        borderRadius: AppRadius.brSm,
      ),
      child: Row(
        children: [
          const SizedBox(width: 44 + 36 + AppSpacing.md + 3),
          cell('TICKET HOLDER', 4),
          cell('TIER', 2),
          cell('TIME', 2),
          cell('GATE', 2),
          cell('SCANNED BY', 3),
          cell('RESULT', 2),
          const SizedBox(width: 20),
        ],
      ),
    );
  }
}

/// "Recent Scans" card: live feed, gate filter, Load more.
class RecentScansCard extends StatelessWidget {
  const RecentScansCard({
    super.key,
    required this.scans,
    required this.isNew,
    required this.loading,
    required this.listening,
    required this.gateFilter,
    required this.onClearFilter,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
    required this.onTap,
    this.wide = false,
  });

  final List<ScanModel> scans;
  final bool Function(ScanModel) isNew;
  final bool loading;
  final bool listening;
  final String? gateFilter;
  final VoidCallback onClearFilter;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;
  final ValueChanged<ScanModel> onTap;
  final bool wide;

  Widget _live(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          listening ? 'Live updates' : 'Paused',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.h8,
        PulseDot(
          color: listening ? AppColors.success : p.textHint,
          size: 7,
          pulse: listening,
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final p = context.palette;
    if (loading) {
      return const ShimmerList(
        itemCount: 4,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (scans.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: EmptyState(
          compact: true,
          icon: Icons.qr_code_2_rounded,
          title: gateFilter == null
              ? 'No scans yet'
              : 'No scans at $gateFilter yet',
          message: 'Scans from the gates appear here as they happen.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide) ...[const _FeedHeader(), AppSpacing.v4],
        for (final (i, s) in scans.indexed) ...[
          if (i > 0) Divider(height: 1, color: p.border),
          FeedRow(scan: s, isNew: isNew(s), wide: wide, onTap: () => onTap(s))
              .animate(key: ValueKey('scan-${s.id}'))
              .fadeIn(duration: AppMotion.of(context, AppMotion.normal))
              .slideY(
                begin: -0.25,
                end: 0,
                duration: AppMotion.of(context, AppMotion.normal),
                curve: AppMotion.enter,
              ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            icon: Icons.monitor_heart_outlined,
            title: 'Recent Scans',
            color: AppColors.success,
            trailing: _live(context),
          ),
          AnimatedSize(
            duration: AppMotion.of(context, AppMotion.normal),
            curve: AppMotion.enter,
            alignment: Alignment.topLeft,
            child: gateFilter == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InputChip(
                        label: Text('Only $gateFilter'),
                        avatar: const Icon(Icons.filter_alt_outlined, size: 16),
                        onDeleted: onClearFilter,
                        deleteButtonTooltipMessage: 'Show all gates',
                        onPressed: onClearFilter,
                      ),
                    ),
                  ),
          ),
          AppSpacing.v12,
          _body(context),
          if (!loading && hasMore) ...[
            Divider(height: 1, color: p.border),
            AppSpacing.v4,
            Center(
              child: loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.sm),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    )
                  : TextButton.icon(
                      onPressed: onLoadMore,
                      icon: const Icon(
                        Icons.keyboard_double_arrow_down_rounded,
                        size: 18,
                      ),
                      label: const Text('Load more'),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Event chooser (bottom sheet on phones, dialog on web).
Future<VolunteerAssignment?> showAttendanceEventPicker(
  BuildContext context, {
  required bool wide,
  required List<VolunteerAssignment> assignments,
  required VolunteerAssignment? selected,
  required DateTime now,
}) => showInventoryPanel<VolunteerAssignment>(
  context,
  wide: wide,
  title: 'Choose event',
  builder: (ctx) {
    final p = ctx.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, a) in assignments.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Material(
              color: a.id == selected?.id
                  ? AppColors.primary.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: AppRadius.brMd,
              child: InkWell(
                borderRadius: AppRadius.brMd,
                onTap: () => Navigator.of(ctx).pop(a),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.eventTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${Formatters.shortDate(a.eventStartAt)} · '
                              '${a.gate}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AppSpacing.h8,
                      SoftPill(
                        label: AttendanceLogic.phase(a, now).label,
                        color: attendancePhaseColor(
                          AttendanceLogic.phase(a, now),
                        ),
                      ),
                      if (a.id == selected?.id) ...[
                        AppSpacing.h8,
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ).staggered(i),
      ],
    );
  },
);
