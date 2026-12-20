import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../logic/report_logic.dart';

/// White report section with a bold title and optional trailing widget.
class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.primary),
                AppSpacing.h8,
              ],
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
              ),
              if (trailing case final t?) ...[AppSpacing.h8, t],
            ],
          ),
          AppSpacing.v16,
          child,
        ],
      ),
    );
  }
}

/// KPI tile: icon disc, label, value (count-up) and a trend / note line.
class ReportKpi extends StatelessWidget {
  const ReportKpi({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    this.value,
    this.formatter,
    this.text,
    this.trend,
    this.note,
  }) : assert(value != null || text != null, 'Provide value or text');

  final String label;
  final IconData icon;
  final Color color;
  final num? value;
  final String Function(num)? formatter;
  final String? text;
  final double? trend;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.h3.copyWith(color: p.textPrimary);
    final t = trend;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: label,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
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
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v4,
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: value != null
                      ? AnimatedCount(
                          value: value!,
                          style: style,
                          formatter: formatter,
                        )
                      : Text(text!, style: style, maxLines: 1),
                ),
                if (t != null || note != null) ...[
                  AppSpacing.v4,
                  Text.rich(
                    TextSpan(
                      children: [
                        if (t != null)
                          TextSpan(
                            text: '${ReportLogic.trendLabel(t)} ',
                            style: TextStyle(
                              color: t >= 0
                                  ? AppColors.success
                                  : AppColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        if (note != null) TextSpan(text: note),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.micro.copyWith(color: p.textHint),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grey "nothing yet" box of a chart.
class ChartEmpty extends StatelessWidget {
  const ChartEmpty({
    super.key,
    required this.message,
    this.icon = Icons.show_chart_rounded,
    this.height = 160,
  });

  final String message;
  final IconData icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: height,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: p.textHint, size: 28),
          AppSpacing.v8,
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    ).fadeInUp();
  }
}

/// Smooth area chart with sparse bottom labels and a custom tooltip.
/// [mark] draws a dot + dashed line on one point (e.g. the peak hour).
class ReportLineChart extends StatelessWidget {
  const ReportLineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.tooltip,
    this.height = 200,
    this.color = AppColors.primary,
    this.mark,
    this.compactAxis = true,
  });

  final List<double> values;
  final List<String> labels;
  final String Function(int i) tooltip;
  final double height;
  final Color color;
  final int? mark;
  final bool compactAxis;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = values.fold<double>(0, (m, v) => v > m ? v : m);
    final every = (labels.length / 6).ceil().clamp(1, labels.length);
    final m = mark;
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY <= 0 ? 1 : maxY * 1.2,
          minX: 0,
          maxX: (values.length - 1).clamp(1, 999).toDouble(),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: p.border, strokeWidth: 1, dashArray: [4, 4]),
          ),
          borderData: FlBorderData(show: false),
          extraLinesData: m == null
              ? const ExtraLinesData()
              : ExtraLinesData(
                  verticalLines: [
                    VerticalLine(
                      x: m.toDouble(),
                      color: color.withValues(alpha: 0.5),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                    ),
                  ],
                ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (v, meta) => v == meta.max
                    ? const SizedBox.shrink()
                    : SideTitleWidget(
                        meta: meta,
                        child: Text(
                          compactAxis
                              ? Formatters.compact(v)
                              : v.toStringAsFixed(0),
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
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  final last = i == labels.length - 1;
                  if (i < 0 ||
                      i >= labels.length ||
                      v != i.toDouble() ||
                      (i % every != 0 && !last) ||
                      (last && i % every != 0 && i % every < every / 2)) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      labels[i],
                      style: AppTextStyles.micro.copyWith(color: p.textHint),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => context.isDark
                  ? AppColors.darkSurfaceVariant
                  : AppColors.lightTextPrimary,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    tooltip(s.x.toInt()),
                    AppTextStyles.label.copyWith(color: Colors.white),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var i = 0; i < values.length; i++)
                  FlSpot(i.toDouble(), values[i]),
              ],
              isCurved: true,
              preventCurveOverShooting: true,
              color: color,
              barWidth: 3,
              dotData: FlDotData(
                show: m != null,
                checkToShowDot: (s, _) => s.x.toInt() == m,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 5,
                  color: color,
                  strokeWidth: 3,
                  strokeColor: Colors.white,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: 0.25),
                    color.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 600),
      ),
    );
  }
}

/// Label · animated bar · value on one line.
class BarRow extends StatelessWidget {
  const BarRow({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.trailing,
    this.color = AppColors.primary,
    this.labelWidth = 92,
  });

  final String label;
  final num value;
  final num max;
  final String trailing;
  final Color color;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = max <= 0 ? 0.0 : (value / max).clamp(0, 1).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
          ),
          AppSpacing.h8,
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Stack(
                children: [
                  Container(height: 8, color: p.surfaceVariant),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: f),
                    duration: AppMotion.of(context, AppMotion.slow),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => FractionallySizedBox(
                      widthFactor: v,
                      child: Container(height: 8, color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppSpacing.h8,
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36, maxWidth: 120),
            child: Text(
              trailing,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label.copyWith(color: p.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// One slice of [BreakdownDonut].
class Slice {
  const Slice(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

/// Donut + legend rows (count and share).
class BreakdownDonut extends StatefulWidget {
  const BreakdownDonut({
    super.key,
    required this.slices,
    required this.centerValue,
    required this.centerLabel,
  });

  final List<Slice> slices;
  final String centerValue;
  final String centerLabel;

  @override
  State<BreakdownDonut> createState() => _BreakdownDonutState();
}

class _BreakdownDonutState extends State<BreakdownDonut> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = widget.slices.fold(0, (s, x) => s + x.value);
    if (total == 0) {
      return const ChartEmpty(
        message: 'No bookings yet',
        icon: Icons.donut_large_rounded,
        height: 140,
      );
    }
    final donut = SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 40,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(
                touchCallback: (event, r) => setState(
                  () => _touched = event.isInterestedForInteractions
                      ? r?.touchedSection?.touchedSectionIndex ?? -1
                      : -1,
                ),
              ),
              sections: [
                for (final (i, s) in widget.slices.indexed)
                  if (s.value > 0)
                    PieChartSectionData(
                      value: s.value.toDouble(),
                      color: s.color,
                      radius: i == _touched ? 22 : 18,
                      showTitle: false,
                    ),
              ],
            ),
            duration: const Duration(milliseconds: 600),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.centerValue,
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
              ),
              Text(
                widget.centerLabel,
                style: AppTextStyles.micro.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in widget.slices)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: s.color,
                    shape: BoxShape.circle,
                  ),
                ),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    s.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                  ),
                ),
                Text(
                  '${Formatters.number(s.value)} '
                  '(${ReportLogic.percent(s.value / total)})',
                  style: AppTextStyles.label.copyWith(color: p.textPrimary),
                ),
              ],
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 300
          ? Column(children: [donut, AppSpacing.v16, legend])
          : Row(
              children: [
                donut,
                AppSpacing.h24,
                Expanded(child: legend),
              ],
            ),
    );
  }
}

/// Live / Sandbox / Cash money box.
class MoneyTile extends StatelessWidget {
  const MoneyTile({
    super.key,
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
    this.tag,
  });

  final String label;
  final int amount;
  final IconData icon;
  final Color color;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              AppSpacing.h4,
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.micro.copyWith(
                    color: p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.v8,
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              Formatters.currency(amount),
              style: AppTextStyles.title.copyWith(color: p.textPrimary),
            ),
          ),
          if (tag case final t?) ...[
            AppSpacing.v4,
            Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.micro.copyWith(color: color),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small stat: big number over a caption (waitlist / refunds rows).
class MiniStat extends StatelessWidget {
  const MiniStat({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: AppTextStyles.h3.copyWith(color: color ?? p.textPrimary),
          ),
        ),
        AppSpacing.v4,
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppTextStyles.micro.copyWith(color: p.textSecondary),
        ),
      ],
    );
  }
}

/// Up to four [MiniStat]s with dividers.
class MiniStats extends StatelessWidget {
  const MiniStats({super.key, required this.stats});

  final List<MiniStat> stats;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IntrinsicHeight(
      child: Row(
        children: [
          for (final (i, s) in stats.indexed) ...[
            if (i > 0) VerticalDivider(color: p.border, width: AppSpacing.lg),
            Expanded(child: s),
          ],
        ],
      ),
    );
  }
}

/// Range chip: "This Month ▾" → This Month / Last 30 days / Custom range.
class RangeButton extends StatelessWidget {
  const RangeButton({
    super.key,
    required this.period,
    required this.onSelected,
  });

  final ReportPeriod period;
  final ValueChanged<ReportRange> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<ReportRange>(
      tooltip: 'Date range',
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final r in ReportRange.values)
          CheckedPopupMenuItem(
            value: r,
            checked: r == period.range,
            child: Text(r.label),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.calendar_month_rounded,
              size: 16,
              color: AppColors.primary,
            ),
            AppSpacing.h8,
            Flexible(
              child: Text(
                period.label,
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

/// Phone row of "My Events Performance".
class PerformanceTile extends StatelessWidget {
  const PerformanceTile({
    super.key,
    required this.event,
    required this.revenue,
    required this.onTap,
  });

  final EventModel event;

  /// Null while loading / unavailable.
  final int? revenue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final rating = ReportLogic.eventRating(e);
    Widget stat(String label, Widget value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          style: AppTextStyles.micro.copyWith(color: p.textHint),
        ),
        AppSpacing.v4,
        value,
      ],
    );
    return CleanCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: '${e.title} report',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppNetworkImage(
            url: e.coverUrl,
            width: 72,
            height: 72,
            borderRadius: AppRadius.brMd,
            memCacheWidth: 216,
            errorIcon: Icons.event_rounded,
          ),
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
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  Formatters.date(e.startAt),
                  maxLines: 1,
                  style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v8,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: stat(
                        'Bookings',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${e.counters.bookings} / ${e.totalCapacity}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.label.copyWith(
                                color: p.textPrimary,
                              ),
                            ),
                            AppSpacing.v4,
                            FillBar(
                              value: ReportLogic.ratio(
                                e.counters.bookings,
                                e.totalCapacity,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    AppSpacing.h8,
                    Expanded(
                      flex: 5,
                      child: stat(
                        'Revenue',
                        Text(
                          revenue == null
                              ? '—'
                              : Formatters.currencyCompact(revenue!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.label.copyWith(
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ),
                    AppSpacing.h8,
                    Expanded(
                      flex: 3,
                      child: stat(
                        'Rating',
                        Text(
                          rating == null
                              ? '—'
                              : '${ReportLogic.rating(rating)} ★',
                          maxLines: 1,
                          style: AppTextStyles.label.copyWith(
                            color: rating == null ? p.textHint : AppColors.gold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                AppSpacing.v8,
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'View Details ›',
                    style: AppTextStyles.label.copyWith(
                      color: AppColors.primary,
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

/// Thin animated fill bar (0..1, null = empty).
class FillBar extends StatelessWidget {
  const FillBar({
    super.key,
    required this.value,
    this.color = AppColors.primary,
  });

  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Stack(
        children: [
          Container(height: 6, color: p.surfaceVariant),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value ?? 0),
            duration: AppMotion.of(context, AppMotion.slow),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              child: Container(height: 6, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Web table of "My Events Performance" (hover rows).
class PerformanceTable extends StatelessWidget {
  const PerformanceTable({
    super.key,
    required this.events,
    required this.revenue,
    required this.onOpen,
  });

  final List<EventModel> events;
  final Map<String, int> revenue;
  final ValueChanged<EventModel> onOpen;

  static const _flex = [5, 2, 3, 2, 2, 2];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget head(String t, int i, {TextAlign align = TextAlign.left}) =>
        Expanded(
          flex: _flex[i],
          child: Text(
            t.toUpperCase(),
            textAlign: align,
            style: AppTextStyles.micro.copyWith(
              color: p.textHint,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              head('Event', 0),
              head('Date', 1),
              head('Bookings', 2),
              head('Revenue', 3, align: TextAlign.right),
              head('Rating', 4, align: TextAlign.right),
              head('', 5),
            ],
          ),
        ),
        Divider(height: 1, color: p.border),
        for (final (i, e) in events.indexed)
          _PerformanceRow(
            event: e,
            revenue: revenue[e.id],
            onTap: () => onOpen(e),
          ).staggered(i),
      ],
    );
  }
}

class _PerformanceRow extends StatefulWidget {
  const _PerformanceRow({
    required this.event,
    required this.revenue,
    required this.onTap,
  });

  final EventModel event;
  final int? revenue;
  final VoidCallback onTap;

  @override
  State<_PerformanceRow> createState() => _PerformanceRowState();
}

class _PerformanceRowState extends State<_PerformanceRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = widget.event;
    final rating = ReportLogic.eventRating(e);
    final f = PerformanceTable._flex;
    final cell = AppTextStyles.caption.copyWith(color: p.textPrimary);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: _hover ? AppColors.primary.withValues(alpha: 0.04) : null,
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: Row(
            children: [
              Expanded(
                flex: f[0],
                child: Row(
                  children: [
                    AppNetworkImage(
                      url: e.coverUrl,
                      width: 44,
                      height: 44,
                      borderRadius: AppRadius.brSm,
                      memCacheWidth: 132,
                      errorIcon: Icons.event_rounded,
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Text(
                        e.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: cell.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: f[1],
                child: Text(Formatters.date(e.startAt), style: cell),
              ),
              Expanded(
                flex: f[2],
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${e.counters.bookings} / ${e.totalCapacity}',
                        style: cell,
                      ),
                      AppSpacing.v4,
                      FillBar(
                        value: ReportLogic.ratio(
                          e.counters.bookings,
                          e.totalCapacity,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: f[3],
                child: Text(
                  widget.revenue == null
                      ? '—'
                      : Formatters.currency(widget.revenue!),
                  textAlign: TextAlign.right,
                  style: cell.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: f[4],
                child: Text(
                  rating == null ? '—' : '${ReportLogic.rating(rating)} ★',
                  textAlign: TextAlign.right,
                  style: cell.copyWith(
                    color: rating == null ? p.textHint : AppColors.gold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: f[5],
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedSlide(
                    offset: Offset(_hover ? 0.06 : 0, 0),
                    duration: AppMotion.of(context, AppMotion.fast),
                    child: Text(
                      'View Details ›',
                      style: AppTextStyles.label.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 5★ → 1★ distribution bars.
class RatingBars extends StatelessWidget {
  const RatingBars({super.key, required this.stars});

  /// Index 0 = 1★ … 4 = 5★.
  final List<int> stars;

  @override
  Widget build(BuildContext context) {
    final total = stars.fold(0, (s, v) => s + v);
    return Column(
      children: [
        for (var s = 5; s >= 1; s--)
          BarRow(
            label: '$s ★',
            labelWidth: 36,
            value: stars[s - 1],
            max: total,
            color: AppColors.gold,
            trailing: Formatters.number(stars[s - 1]),
          ),
      ],
    );
  }
}

/// One written review.
class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.feedback});

  final FeedbackModel feedback;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = feedback;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  f.name.isEmpty ? 'Attendee' : f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(color: p.textPrimary),
                ),
              ),
              RatingStars(rating: f.rating.toDouble(), size: 14),
            ],
          ),
          AppSpacing.v8,
          Text(
            f.review!.trim(),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Volunteer with their scan count.
class ScannerRow extends StatelessWidget {
  const ScannerRow({
    super.key,
    required this.name,
    required this.gate,
    required this.scans,
    required this.max,
  });

  final String name;
  final String gate;
  final int scans;
  final int max;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.accent.withValues(alpha: 0.12),
            child: Text(
              name.isEmpty ? '?' : name[0].toUpperCase(),
              style: AppTextStyles.label.copyWith(color: AppColors.accent),
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        gate.isEmpty ? name : '$name • $gate',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '$scans ${scans == 1 ? 'scan' : 'scans'}',
                      style: AppTextStyles.label.copyWith(color: p.textPrimary),
                    ),
                  ],
                ),
                AppSpacing.v4,
                FillBar(
                  value: ReportLogic.ratio(scans, max),
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
