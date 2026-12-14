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
import '../../analytics/logic/system_analytics_logic.dart';
import '../logic/user_admin_logic.dart';

// ─────────────────────────────────────────────────────────────────────────────
// System Health — the Overview's opening statement.
//
// Design: a deep indigo surface with a soft radial glow, a live status pill, an
// optional "attention" ribbon, and four metric blocks separated by hairlines.
// Every number animates; every block degrades to two columns on a phone.
// ─────────────────────────────────────────────────────────────────────────────

/// One figure inside the health hero.
class HealthMetric {
  const HealthMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.formatter,
    this.caption,
    this.accent,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final num value;
  final String Function(num) formatter;
  final String? caption;

  /// Overrides the white-on-indigo palette (used for "needs attention").
  final Color? accent;
  final VoidCallback? onTap;
}

/// ✨ The Overview hero: overall status + the four headline numbers.
class SystemHealthHero extends StatelessWidget {
  const SystemHealthHero({
    super.key,
    required this.level,
    required this.metrics,
    required this.attention,
    required this.generatedAt,
    this.onRefresh,
    this.compact = false,
  });

  final HealthLevel level;
  final List<HealthMetric> metrics;

  /// One short line per open issue ("Maintenance mode is ON"). Empty = all clear.
  final List<String> attention;
  final DateTime generatedAt;
  final VoidCallback? onRefresh;
  final bool compact;

  static const Color _caution = Color(0xFFFBBF24);
  static const Color _good = Color(0xFF4ADE80);

  @override
  Widget build(BuildContext context) {
    final healthy = level == HealthLevel.optimal;
    final statusColor = healthy ? _good : _caution;
    final statusIcon = healthy
        ? Icons.verified_rounded
        : Icons.report_problem_rounded;
    final statusText = healthy ? 'All systems healthy' : 'Needs your attention';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // Indigo → the brand primary. The dark end is what gives the hero
          // depth on a light page, so it is a deliberate shade, not `primary`.
          colors: [Color(0xFF312E81), AppColors.primaryDark, AppColors.primary],
          stops: [0, 0.55, 1],
        ),
        borderRadius: AppRadius.brXl,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.32),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.brXl,
        child: Stack(
          children: [
            // Soft light pools — cheap, no image assets.
            Positioned(
              top: -90,
              right: -60,
              child: _Glow(
                size: 260,
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
            Positioned(
              bottom: -120,
              left: -40,
              child: _Glow(
                size: 240,
                color: const Color(0xFF22D3EE).withValues(alpha: 0.18),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? AppSpacing.lg : AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, statusColor, statusIcon, statusText),
                  if (attention.isNotEmpty) ...[
                    AppSpacing.v16,
                    _attentionRibbon(statusColor),
                  ],
                  AppSpacing.v24,
                  _metrics(context),
                  AppSpacing.v20,
                  _footer(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(
    BuildContext context,
    Color statusColor,
    IconData statusIcon,
    String statusText,
  ) {
    Widget dot = Icon(statusIcon, size: 18, color: statusColor);
    if (!AppMotion.reduced(context)) {
      dot = dot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scaleXY(begin: 1, end: 1.12, duration: 1400.ms, curve: Curves.easeInOut);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'SYSTEM HEALTH',
                style: AppTextStyles.micro.copyWith(
                  color: Colors.white.withValues(alpha: 0.62),
                  letterSpacing: 1.6,
                ),
              ),
              AppSpacing.v8,
              // The pill: status dot + verdict, on a translucent surface.
              Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: AppRadius.brPill,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    dot,
                    AppSpacing.h8,
                    Flexible(
                      child: Text(
                        statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (onRefresh != null) ...[
          AppSpacing.h12,
          _RefreshButton(onTap: onRefresh!),
        ],
      ],
    ).staggered(0);
  }

  Widget _attentionRibbon(Color tone) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.16),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: tone.withValues(alpha: 0.42)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: tone),
          AppSpacing.h8,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, line) in attention.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpacing.xs),
                    child: Text(
                      line,
                      style: AppTextStyles.caption.copyWith(
                        color: Colors.white.withValues(alpha: 0.94),
                        fontWeight: FontWeight.w600,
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

  Widget _metrics(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Four across when there is room, otherwise 2×2. The two shapes are
        // handled separately on purpose: a ternary between them infers Object,
        // which is how `.indexed` ended up undefined on a List.
        if (c.maxWidth < 620) {
          final rows = _chunk(metrics, 2);
          return Column(
            children: [
              for (final (r, row) in rows.indexed) ...[
                if (r > 0) AppSpacing.v16,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, m) in row.indexed) ...[
                      if (i > 0) AppSpacing.h16,
                      Expanded(child: _metricBlock(m, index: r * 2 + i)),
                    ],
                  ],
                ),
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                if (i > 0) const _Hairline(),
                Expanded(child: _metricBlock(metrics[i], index: i)),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _metricBlock(HealthMetric m, {required int index}) {
    final iconColor = m.accent ?? Colors.white.withValues(alpha: 0.9);
    return AppPressable(
      onTap: m.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.13),
                    borderRadius: AppRadius.brSm,
                  ),
                  child: Icon(m.icon, size: 17, color: iconColor),
                ),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    m.label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.micro.copyWith(
                      color: Colors.white.withValues(alpha: 0.68),
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
              ],
            ),
            AppSpacing.v8,
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedCount(
                value: m.value,
                formatter: (v) => m.formatter(v),
                style: AppTextStyles.stat.copyWith(
                  color: Colors.white,
                  fontSize: 26,
                ),
              ),
            ),
            if (m.caption != null) ...[
              AppSpacing.v4,
              Text(
                m.caption!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ],
          ],
        ),
      ),
    ).staggered(index + 1);
  }

  Widget _footer() {
    final healthy = level == HealthLevel.optimal;
    return Row(
      children: [
        Icon(
          Icons.schedule_rounded,
          size: 14,
          color: Colors.white.withValues(alpha: 0.58),
        ),
        AppSpacing.h4,
        Expanded(
          child: Text(
            'Updated ${Formatters.time(generatedAt)} · counts refresh every load',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.micro.copyWith(
              color: Colors.white.withValues(alpha: 0.58),
            ),
          ),
        ),
        if (healthy)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              color: _good.withValues(alpha: 0.18),
              borderRadius: AppRadius.brPill,
            ),
            child: Text(
              'No incidents',
              style: AppTextStyles.micro.copyWith(color: _good),
            ),
          ),
      ],
    );
  }

  static List<List<HealthMetric>> _chunk(List<HealthMetric> all, int size) => [
    for (var i = 0; i < all.length; i += size)
      all.sublist(i, i + size > all.length ? all.length : i + size),
  ];
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    ),
  );
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    color: Colors.white.withValues(alpha: 0.16),
  );
}

class _RefreshButton extends StatefulWidget {
  const _RefreshButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<_RefreshButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Refresh now',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: _hover ? 0.26 : 0.13),
              borderRadius: AppRadius.brMd,
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: Icon(
              Icons.refresh_rounded,
              size: 20,
              color: Colors.white.withValues(alpha: 0.95),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Workflow pipeline
// ─────────────────────────────────────────────────────────────────────────────

/// One stage of the event pipeline. [count] is what is sitting in that stage
/// right now, which is the number an operator acts on.
class WorkflowStage {
  const WorkflowStage({
    required this.label,
    required this.icon,
    required this.count,
    required this.color,
    required this.caption,
    required this.onTap,
    this.alert = false,
  });

  final String label;
  final IconData icon;
  final int count;
  final Color color;
  final String caption;
  final VoidCallback onTap;

  /// Draws the stage as needing a decision (pending approvals, changes).
  final bool alert;
}

/// The pipeline strip: Draft → Pending → Live → Completed, with the queue
/// that needs a decision called out. Reads like a funnel, not a list.
class WorkflowPipelineCard extends StatelessWidget {
  const WorkflowPipelineCard({
    super.key,
    required this.stages,
    required this.empty,
    this.trailing,
  });

  final List<WorkflowStage> stages;
  final bool empty;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_tree_rounded,
                size: 22,
                color: AppColors.primary,
              ),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  'Event Workflow',
                  style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                ),
              ),
              ?trailing,
            ],
          ),
          AppSpacing.v4,
          Text(
            'Where events are right now, and what is waiting on you.',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v16,
          if (empty)
            _pipelineEmpty(context)
          else
            LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 640
                  ? _pipelineRow(context)
                  : _pipelineGrid(context),
            ),
        ],
      ),
    );
  }

  Widget _pipelineEmpty(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      decoration: BoxDecoration(
        color: p.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        children: [
          Icon(
            Icons.hourglass_empty_rounded,
            size: 26,
            color: p.textHint,
          ),
          AppSpacing.v8,
          Text(
            'No events in the pipeline yet.',
            style: AppTextStyles.bodyMedium.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v4,
          Text(
            'Organizers create events; they appear here from Draft onwards.',
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: p.textHint),
          ),
        ],
      ),
    );
  }

  Widget _pipelineRow(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < stages.length; i++) ...[
            if (i > 0) const _StageConnector(),
            Expanded(child: _stageTile(context, stages[i], index: i)),
          ],
        ],
      ),
    );
  }

  Widget _pipelineGrid(BuildContext context) {
    return Column(
      children: [
        for (final (r, row) in _rows(stages, 2).indexed) ...[
          if (r > 0) AppSpacing.v12,
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, s) in row.indexed) ...[
                  if (i > 0) AppSpacing.h12,
                  Expanded(child: _stageTile(context, s, index: r * 2 + i)),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _stageTile(BuildContext context, WorkflowStage s, {required int index}) {
    final p = context.palette;
    final highlight = s.alert && s.count > 0;
    return AppPressable(
      onTap: s.onTap,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: highlight ? s.color.withValues(alpha: 0.08) : p.surfaceVariant.withValues(alpha: 0.42),
          borderRadius: AppRadius.brMd,
          border: Border.all(
            color: highlight ? s.color.withValues(alpha: 0.45) : p.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: s.color.withValues(alpha: 0.14),
                    borderRadius: AppRadius.brSm,
                  ),
                  child: Icon(s.icon, size: 16, color: s.color),
                ),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    s.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label.copyWith(color: p.textSecondary),
                  ),
                ),
                if (highlight)
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: s.color,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
            AppSpacing.v8,
            AnimatedCount(
              value: s.count,
              formatter: (v) => Formatters.number(v.round()),
              style: AppTextStyles.stat.copyWith(
                color: highlight ? s.color : p.textPrimary,
              ),
            ),
            AppSpacing.v4,
            Text(
              s.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textHint),
            ),
          ],
        ),
      ),
    ).staggered(index);
  }

  static List<List<T>> _rows<T>(List<T> all, int size) => [
    for (var i = 0; i < all.length; i += size)
      all.sublist(i, i + size > all.length ? all.length : i + size),
  ];
}

class _StageConnector extends StatelessWidget {
  const _StageConnector();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Icon(Icons.chevron_right_rounded, size: 18, color: p.textHint),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Firebase — a compact strip, not a full card.
// ─────────────────────────────────────────────────────────────────────────────

/// Spark usage in one line: severity dot, two meters, and a way into the
/// full Firebase tab. Deliberately not a card — it is context, not a headline.
class FirebaseUsageStrip extends StatelessWidget {
  const FirebaseUsageStrip({
    super.key,
    required this.storageMb,
    required this.writesToday,
    required this.level,
    required this.onDetails,
    required this.onOpenConsole,
  });

  final double storageMb;
  final int writesToday;
  final QuotaLevel level;
  final VoidCallback onDetails;
  final VoidCallback? onOpenConsole;

  Color get _color => switch (level) {
    QuotaLevel.ok => AppColors.success,
    QuotaLevel.warning => AppColors.warning,
    QuotaLevel.over => AppColors.error,
  };

  String get _verdict => switch (level) {
    QuotaLevel.ok => 'Comfortable',
    QuotaLevel.warning => 'Watch the writes',
    QuotaLevel.over => 'Close to the free limit',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final writes = writesToday / OverviewLogic.sparkWritesPerDay;
    final storage = storageMb / OverviewLogic.sparkStorageMb;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: AppRadius.brSm,
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  size: 19,
                  color: AppColors.accent,
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Firebase Spark',
                      style: AppTextStyles.title.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      _verdict,
                      style: AppTextStyles.caption.copyWith(color: _color),
                    ),
                  ],
                ),
              ),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _color,
                  shape: BoxShape.circle,
                ),
              ),
              AppSpacing.h8,
              TextButton(
                onPressed: onDetails,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                ),
                child: const Text('Details'),
              ),
            ],
          ),
          AppSpacing.v12,
          LayoutBuilder(
            builder: (context, c) {
              final meters = [
                _meter(
                  'Writes today',
                  writes,
                  '${Formatters.compact(writesToday)} / '
                      '${Formatters.compact(OverviewLogic.sparkWritesPerDay)}',
                ),
                _meter(
                  'Stored data',
                  storage,
                  '${OverviewLogic.mb(storageMb)} / 1 GB',
                ),
              ];
              if (c.maxWidth < 420) {
                return Column(
                  children: [
                    meters[0],
                    AppSpacing.v12,
                    meters[1],
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: meters[0]),
                  AppSpacing.h24,
                  Expanded(child: meters[1]),
                ],
              );
            },
          ),
          if (onOpenConsole != null) ...[
            AppSpacing.v8,
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onOpenConsole,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Open Firebase Console'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _meter(
    String label,
    double ratio,
    String trailing,
  ) {
    final clamped = ratio.clamp(0.0, 1.0).toDouble();
    return LabeledProgressBar(
      label: label,
      value: clamped * 100,
      max: 100,
      trailing: trailing,
      color: _color,
      height: 6,
    );
  }
}
