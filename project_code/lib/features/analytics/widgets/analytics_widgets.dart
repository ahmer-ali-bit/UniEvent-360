import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/repositories/approval_repository.dart';
import '../../approvals/widgets/approval_widgets.dart' show EventThumb;
import '../../attendance/widgets/attendance_widgets.dart' show PulseDot;
import '../../reports/logic/report_logic.dart';
import '../../reports/widgets/report_widgets.dart';
import '../logic/analytics_logic.dart';

/// KPI card of the design: filled rounded icon, label, big value, trend.
class AnalyticsKpi extends StatelessWidget {
  const AnalyticsKpi({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.note,
    this.value,
    this.formatter,
    this.text,
    this.trend,
    this.onTap,
    this.compact = false,
  }) : assert(value != null || text != null, 'Provide value or text');

  final String label;
  final IconData icon;
  final Color color;
  final num? value;
  final String Function(num)? formatter;
  final String? text;
  final double? trend;
  final String note;
  final VoidCallback? onTap;

  /// Half-width phone tile: icon on top, trend and note on two lines.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = (compact ? AppTextStyles.h3 : AppTextStyles.h2).copyWith(
      color: p.textPrimary,
    );
    final t = trend;
    final size = compact ? 42.0 : 52.0;
    final trendSpan = t == null
        ? null
        : TextSpan(
            text: '${ReportLogic.trendLabel(t)}  ',
            style: TextStyle(
              color: t >= 0 ? AppColors.success : AppColors.error,
              fontWeight: FontWeight.w700,
            ),
          );
    final caption = AppTextStyles.caption.copyWith(color: p.textHint);
    final icon = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.85), color],
        ),
        borderRadius: AppRadius.brMd,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(this.icon, color: Colors.white, size: compact ? 22 : 26),
    );
    final texts = [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (compact ? AppTextStyles.caption : AppTextStyles.bodyMedium)
            .copyWith(color: p.textSecondary),
      ),
      AppSpacing.v4,
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: value != null
            ? AnimatedCount(value: value!, style: style, formatter: formatter)
            : Text(text!, style: style, maxLines: 1),
      ),
      AppSpacing.v4,
      if (compact) ...[
        Text.rich(
          trendSpan ?? const TextSpan(text: ' '),
          maxLines: 1,
          style: caption,
        ),
        Text(
          note,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.micro.copyWith(color: p.textHint),
        ),
      ] else
        Text.rich(
          TextSpan(
            children: [
              ?trendSpan,
              TextSpan(text: note),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: caption,
        ),
    ];
    return CleanCard(
      onTap: onTap,
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      semanticLabel: label,
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [icon, AppSpacing.v12, ...texts],
            )
          : Row(
              children: [
                icon,
                AppSpacing.h16,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: texts,
                  ),
                ),
              ],
            ),
    );
  }
}

/// "● Users" style legend chip.
class LegendDot extends StatelessWidget {
  const LegendDot({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        AppSpacing.h4,
        Text(
          label,
          style: AppTextStyles.micro.copyWith(color: p.textSecondary),
        ),
      ],
    );
  }
}

/// Events by Department: top rows as animated bars (full name on hover).
class DepartmentBars extends StatelessWidget {
  const DepartmentBars({super.key, required this.rows});

  final List<(String, int)> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const ChartEmpty(
        message: 'No events held in this period.',
        icon: Icons.bar_chart_rounded,
      );
    }
    final max = rows.first.$2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (code, n)) in rows.indexed)
          Tooltip(
            message: AnalyticsLogic.rowName(code),
            child: BarRow(
              label: AnalyticsLogic.rowLabel(code),
              value: n,
              max: max,
              trailing: Formatters.number(n),
              color: AppColors.chartSeries[i % AppColors.chartSeries.length],
              labelWidth: 76,
            ),
          ).staggered(i),
      ],
    );
  }
}

/// Live Events Now: cover, title, department • venue, % of seats checked in.
class LiveNowList extends StatelessWidget {
  const LiveNowList({super.key, required this.live, required this.onOpen});

  final List<LiveEvent> live;
  final ValueChanged<LiveEvent> onOpen;

  @override
  Widget build(BuildContext context) {
    if (live.isEmpty) {
      return const ChartEmpty(
        message: 'No event is running right now.',
        icon: Icons.sensors_off_rounded,
        height: 120,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, l) in live.indexed) ...[
          if (i > 0) Divider(height: 1, color: context.palette.border),
          _LiveRow(item: l, onTap: () => onOpen(l)).staggered(i),
        ],
      ],
    );
  }
}

class _LiveRow extends StatelessWidget {
  const _LiveRow({required this.item, required this.onTap});

  final LiveEvent item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = item.event;
    final cap = e.totalCapacity;
    final valid = item.stats.valid;
    final f = cap <= 0 ? 0.0 : (valid / cap).clamp(0, 1).toDouble();
    final color = f >= 0.6
        ? AppColors.success
        : f >= 0.3
        ? AppColors.warning
        : AppColors.primary;
    final where = [
      e.departmentCode ?? e.level.label,
      if (e.venueName.isNotEmpty) e.venueName,
    ].join(' • ');
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.brMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: [
            EventThumb(event: e, size: 44),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    where,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  ReportLogic.percent(f),
                  style: AppTextStyles.label.copyWith(color: p.textPrimary),
                ),
                Text(
                  '$valid / $cap',
                  style: AppTextStyles.micro.copyWith(color: p.textHint),
                ),
              ],
            ),
            AppSpacing.h8,
            ProgressRing(
              value: f,
              size: 32,
              strokeWidth: 4,
              color: color,
              center: const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

/// "● LIVE" pill of the Live Events card.
class LivePill extends StatelessWidget {
  const LivePill({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const PulseDot(color: AppColors.success, size: 7),
        AppSpacing.h4,
        Text(
          'LIVE',
          style: AppTextStyles.micro.copyWith(
            color: AppColors.success,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }
}

/// One row of Pending Items.
class PendingTile extends StatelessWidget {
  const PendingTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.brMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: AppRadius.brMd,
              ),
              child: Icon(icon, color: color),
            ),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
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
            AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.fast),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Container(
                key: ValueKey(count),
                constraints: const BoxConstraints(minWidth: 32),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: count > 0 ? 0.14 : 0.06),
                  borderRadius: AppRadius.brSm,
                ),
                child: Text(
                  Formatters.compact(count),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.label.copyWith(
                    color: count > 0 ? color : p.textHint,
                  ),
                ),
              ),
            ),
            AppSpacing.h4,
            Icon(Icons.chevron_right_rounded, color: p.textHint),
          ],
        ),
      ),
    );
  }
}

/// Underlined tabs (Events · Users · Revenue · Attendance).
class MetricTabs extends StatelessWidget {
  const MetricTabs({super.key, required this.value, required this.onChanged});

  final ReportMetric value;
  final ValueChanged<ReportMetric> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const tabs = ReportMetric.values;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth / tabs.length;
        return SizedBox(
          height: 46,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(height: 1, color: p.border),
              ),
              AnimatedPositioned(
                duration: AppMotion.of(context, AppMotion.normal),
                curve: AppMotion.emphasized,
                left: w * value.index + w * 0.15,
                width: w * 0.7,
                bottom: 0,
                child: Container(
                  height: 3,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(3),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final m in tabs)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: m == value,
                        child: InkWell(
                          onTap: () {
                            if (m == value) return;
                            HapticFeedback.selectionClick();
                            onChanged(m);
                          },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: AppMotion.of(context, AppMotion.fast),
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: m == value
                                    ? AppColors.primary
                                    : p.textSecondary,
                                fontWeight: m == value
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(m.label, maxLines: 1),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Outlined chip with an icon, a label and a ▾, opening a menu.
class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.items,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final List<PopupMenuEntry<T>> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<T>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      itemBuilder: (_) => items,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brSm,
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: AppColors.primary),
            AppSpacing.h8,
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label.copyWith(color: p.textPrimary),
              ),
            ),
            AppSpacing.h4,
            Icon(Icons.expand_more_rounded, size: 18, color: p.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// "📅 1 May – 31 Oct 2026 ▾" → the range presets.
class SpanButton extends StatelessWidget {
  const SpanButton({super.key, required this.window, required this.onSelected});

  final AnalyticsWindow window;
  final ValueChanged<AnalyticsSpan> onSelected;

  @override
  Widget build(BuildContext context) => _MenuChip<AnalyticsSpan>(
    icon: Icons.calendar_month_rounded,
    label: window.dates,
    tooltip: 'Date range',
    onSelected: onSelected,
    items: [
      for (final s in AnalyticsSpan.values)
        CheckedPopupMenuItem(
          value: s,
          checked: s == window.span,
          child: Text(s.label),
        ),
    ],
  );
}

/// "📊 Monthly ▾" → the bucket sizes this range allows.
class GranularityButton extends StatelessWidget {
  const GranularityButton({
    super.key,
    required this.value,
    required this.allowed,
    required this.onSelected,
  });

  final Granularity value;
  final List<Granularity> allowed;
  final ValueChanged<Granularity> onSelected;

  @override
  Widget build(BuildContext context) => _MenuChip<Granularity>(
    icon: Icons.insert_chart_outlined_rounded,
    label: value.label,
    tooltip: 'Group by',
    onSelected: onSelected,
    items: [
      for (final g in Granularity.values)
        CheckedPopupMenuItem(
          value: g,
          checked: g == value,
          enabled: allowed.contains(g),
          child: Text(g.label),
        ),
    ],
  );
}

String _axis(double v) => Formatters.compact(v);

/// Bottom labels: about 7 visible, the last always kept.
Widget _bottom(List<String> labels, double v, TitleMeta meta, Color color) {
  final i = v.toInt();
  final every = (labels.length / 7).ceil().clamp(1, labels.length);
  if (i < 0 ||
      i >= labels.length ||
      v != i.toDouble() ||
      (i % every != 0 && i != labels.length - 1) ||
      (i == labels.length - 1 && i % every != 0 && i % every < every / 2)) {
    return const SizedBox.shrink();
  }
  return SideTitleWidget(
    meta: meta,
    child: Text(labels[i], style: AppTextStyles.micro.copyWith(color: color)),
  );
}

Color _tooltipBg(BuildContext context) =>
    context.isDark ? AppColors.darkSurfaceVariant : AppColors.lightTextPrimary;

/// Revenue Overview: stacked cash · sandbox · live areas, refunds below 0.
/// Straight segments: fl_chart fills between curved lines inexactly.
class RevenueChart extends StatelessWidget {
  const RevenueChart({super.key, required this.report, this.height = 260});

  static const live = AppColors.primary;
  static const sandbox = AppColors.info;
  static const cash = Color(0xFF14B8A6);
  static const refunds = AppColors.error;

  final AnalyticsReport report;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = report.money;
    final labels = [for (final b in report.buckets) b.label];
    List<FlSpot> spots(double Function(RevenueAgg r) y) => [
      for (final (i, r) in m.indexed) FlSpot(i.toDouble(), y(r)),
    ];
    final top = m.fold<double>(
      0,
      (a, r) => (r.cash + r.sandbox + r.live) > a
          ? (r.cash + r.sandbox + r.live).toDouble()
          : a,
    );
    final low = m.fold<double>(
      0,
      (a, r) => r.refunds > a ? r.refunds * 1.0 : a,
    );
    final peak = report.peak(ReportMetric.revenue);
    LineChartBarData line(List<FlSpot> s, Color c, {BarAreaData? below}) =>
        LineChartBarData(
          spots: s,
          color: c,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: below ?? BarAreaData(),
        );
    final bars = [
      line(
        spots((r) => r.cash.toDouble()),
        cash,
        below: BarAreaData(
          show: true,
          color: cash.withValues(alpha: 0.75),
          cutOffY: 0,
          applyCutOffY: true,
        ),
      ),
      line(spots((r) => (r.cash + r.sandbox).toDouble()), sandbox),
      LineChartBarData(
        spots: spots((r) => (r.cash + r.sandbox + r.live).toDouble()),
        color: live,
        barWidth: 2.5,
        dotData: FlDotData(
          show: peak != null,
          checkToShowDot: (s, _) => s.x.toInt() == peak,
          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
            radius: 5,
            color: live,
            strokeWidth: 3,
            strokeColor: Colors.white,
          ),
        ),
      ),
      LineChartBarData(
        spots: spots((r) => -r.refunds.toDouble()),
        color: refunds,
        barWidth: 1.5,
        dotData: const FlDotData(show: false),
        aboveBarData: BarAreaData(
          show: true,
          color: refunds.withValues(alpha: 0.6),
          cutOffY: 0,
          applyCutOffY: true,
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.center,
          children: [
            LegendDot(label: 'Live Payments', color: live),
            LegendDot(label: 'Sandbox', color: sandbox),
            LegendDot(label: 'Cash', color: cash),
            LegendDot(label: 'Refunds', color: refunds),
          ],
        ),
        AppSpacing.v12,
        SizedBox(
          height: height,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: (m.length - 1).clamp(1, 999).toDouble(),
              maxY: top <= 0 ? 1 : top * 1.15,
              minY: low <= 0 ? 0 : -low * 1.4,
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (v) => FlLine(
                  color: v == 0 ? p.textHint : p.border,
                  strokeWidth: 1,
                  dashArray: v == 0 ? null : [4, 4],
                ),
              ),
              borderData: FlBorderData(show: false),
              betweenBarsData: [
                BetweenBarsData(
                  fromIndex: 0,
                  toIndex: 1,
                  color: sandbox.withValues(alpha: 0.75),
                ),
                BetweenBarsData(
                  fromIndex: 1,
                  toIndex: 2,
                  color: live.withValues(alpha: 0.6),
                ),
              ],
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (v, meta) => v == meta.max || v == meta.min
                        ? const SizedBox.shrink()
                        : SideTitleWidget(
                            meta: meta,
                            child: Text(
                              _axis(v),
                              style: AppTextStyles.micro.copyWith(
                                color: p.textHint,
                              ),
                            ),
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: 24,
                    getTitlesWidget: (v, meta) =>
                        _bottom(labels, v, meta, p.textHint),
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => _tooltipBg(context),
                  getTooltipItems: (spots) => [
                    for (final (k, s) in spots.indexed)
                      k > 0
                          ? null
                          : LineTooltipItem(
                              '${labels[s.x.toInt()]}\n'
                              'Revenue ${Formatters.currency(m[s.x.toInt()].total)}\n'
                              'Live ${Formatters.currency(m[s.x.toInt()].live)}'
                              ' • Cash ${Formatters.currency(m[s.x.toInt()].cash)}\n'
                              'Sandbox ${Formatters.currency(m[s.x.toInt()].sandbox)}'
                              ' • Refunds ${Formatters.currency(m[s.x.toInt()].refunds)}',
                              AppTextStyles.micro.copyWith(color: Colors.white),
                            ),
                  ],
                ),
              ),
              lineBarsData: bars,
            ),
            duration: const Duration(milliseconds: 600),
          ),
        ),
      ],
    );
  }
}

/// Events per bucket as rounded bars (peak in green).
class CountBarChart extends StatelessWidget {
  const CountBarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.tooltip,
    this.peak,
    this.height = 240,
  });

  final List<double> values;
  final List<String> labels;
  final String Function(int i) tooltip;
  final int? peak;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = values.fold<double>(0, (m, v) => v > m ? v : m);
    return LayoutBuilder(
      builder: (context, c) {
        final slot = (c.maxWidth - 40) / values.length.clamp(1, 999);
        final width = (slot * 0.55).clamp(3.0, 28.0);
        return SizedBox(
          height: height,
          child: BarChart(
            BarChartData(
              maxY: maxY <= 0 ? 1 : maxY * 1.2,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: p.border, strokeWidth: 1, dashArray: [4, 4]),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    getTitlesWidget: (v, meta) => v == meta.max
                        ? const SizedBox.shrink()
                        : SideTitleWidget(
                            meta: meta,
                            child: Text(
                              _axis(v),
                              style: AppTextStyles.micro.copyWith(
                                color: p.textHint,
                              ),
                            ),
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (v, meta) =>
                        _bottom(labels, v, meta, p.textHint),
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => _tooltipBg(context),
                  getTooltipItem: (g, _, _, _) => BarTooltipItem(
                    tooltip(g.x),
                    AppTextStyles.label.copyWith(color: Colors.white),
                  ),
                ),
              ),
              barGroups: [
                for (final (i, v) in values.indexed)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: v,
                        width: width,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: i == peak
                              ? [AppColors.success, const Color(0xFF4ADE80)]
                              : [AppColors.primary, const Color(0xFF818CF8)],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            duration: const Duration(milliseconds: 600),
          ),
        );
      },
    );
  }
}

/// Month · Events · Bookings · Revenue · Refunds, peak row in green.
class BucketTable extends StatelessWidget {
  const BucketTable({super.key, required this.report, required this.peak});

  final AnalyticsReport report;
  final int? peak;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = report;
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 560;
        String money(int v) =>
            narrow ? Formatters.compact(v) : Formatters.number(v);
        Widget row(
          List<String> cells, {
          Color? color,
          FontWeight weight = FontWeight.w500,
        }) => Padding(
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? AppSpacing.sm : AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          child: Row(
            children: [
              for (final (i, t) in cells.indexed) ...[
                if (i > 0) AppSpacing.h4,
                Expanded(
                  flex: i == 0 ? 3 : (i == 1 ? 2 : 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: i == 0
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: Text(
                      t,
                      maxLines: 1,
                      style: AppTextStyles.caption.copyWith(
                        color: color ?? p.textPrimary,
                        fontWeight: weight,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
        return ClipRRect(
          borderRadius: AppRadius.brMd,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: p.border),
              borderRadius: AppRadius.brMd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: AppColors.primary,
                  child: row(
                    [
                      r.granularity.unit,
                      'Events',
                      'Bookings',
                      narrow ? 'Revenue' : 'Revenue (Rs.)',
                      narrow ? 'Refunds' : 'Refunds (Rs.)',
                    ],
                    color: Colors.white,
                    weight: FontWeight.w700,
                  ),
                ),
                for (final (i, b) in r.buckets.indexed) ...[
                  if (i > 0) Divider(height: 1, color: p.border),
                  AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.normal),
                    color: i == peak
                        ? AppColors.success.withValues(alpha: 0.07)
                        : Colors.transparent,
                    child: row(
                      [
                        b.label,
                        Formatters.number(r.events[i].count),
                        Formatters.number(r.money[i].bookings),
                        money(r.money[i].total),
                        money(-r.money[i].refunds),
                      ],
                      color: i == peak ? AppColors.success : null,
                      weight: i == peak ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Insights: one icon + sentence per [Insight].
class InsightsList extends StatelessWidget {
  const InsightsList({super.key, required this.insights});

  final List<Insight> insights;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (insights.isEmpty) {
      return Text(
        'Not enough data in this range yet.',
        style: AppTextStyles.body.copyWith(color: p.textSecondary),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, x) in insights.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
            child: Row(
              children: [
                Icon(
                  switch (x.kind) {
                    InsightKind.peak => Icons.trending_up_rounded,
                    InsightKind.growth => Icons.lightbulb_outline_rounded,
                    InsightKind.drop => Icons.trending_down_rounded,
                    InsightKind.top => Icons.emoji_events_outlined,
                  },
                  color: switch (x.kind) {
                    InsightKind.peak => AppColors.success,
                    InsightKind.growth => AppColors.warning,
                    InsightKind.drop => AppColors.error,
                    InsightKind.top => AppColors.gold,
                  },
                ),
                AppSpacing.h12,
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: x.text,
                      children: [
                        TextSpan(
                          text: x.strong,
                          style: TextStyle(
                            color: x.kind == InsightKind.drop
                                ? AppColors.error
                                : x.kind == InsightKind.peak
                                ? AppColors.primary
                                : AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    style: AppTextStyles.body.copyWith(color: p.textPrimary),
                  ),
                ),
              ],
            ),
          ).staggered(i),
      ],
    );
  }
}

/// Export Report: PDF (red) + CSV (green) outlined buttons.
class ExportButtons extends StatelessWidget {
  const ExportButtons({
    super.key,
    required this.busy,
    required this.onPdf,
    required this.onCsv,
  });

  final bool busy;
  final VoidCallback onPdf;

  /// Gets the CSV button's rect (anchor of the iPad share popover).
  final ValueChanged<Rect?> onCsv;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: 'PDF Report',
          icon: Icons.picture_as_pdf_outlined,
          variant: AppButtonVariant.outline,
          size: AppButtonSize.md,
          color: AppColors.error,
          onPressed: busy ? null : onPdf,
        ),
        AppSpacing.v12,
        Builder(
          builder: (context) => AppButton(
            label: 'CSV Data',
            icon: Icons.table_chart_outlined,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.md,
            color: AppColors.success,
            onPressed: busy
                ? null
                : () {
                    final box = context.findRenderObject() as RenderBox?;
                    onCsv(
                      box == null
                          ? null
                          : box.localToGlobal(Offset.zero) & box.size,
                    );
                  },
          ),
        ),
      ],
    );
  }
}

/// One flagged question in the "Reported questions" sheet.
class ReportedTile extends StatelessWidget {
  const ReportedTile({super.key, required this.item, required this.onTap});

  final ReportedQuestion item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = item.question;
    return CleanCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              borderRadius: AppRadius.brSm,
            ),
            child: const Icon(
              Icons.flag_outlined,
              color: AppColors.error,
              size: 20,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  q.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
                AppSpacing.v4,
                Text(
                  '${q.name} • ${item.eventTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v8,
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    SoftPill(
                      label:
                          '${q.reportCount} '
                          '${q.reportCount == 1 ? 'report' : 'reports'}',
                      color: AppColors.error,
                      icon: Icons.flag_rounded,
                    ),
                    if (q.isHidden)
                      const SoftPill(
                        label: 'Auto-hidden',
                        color: AppColors.warning,
                        icon: Icons.visibility_off_rounded,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.textHint),
        ],
      ),
    );
  }
}
