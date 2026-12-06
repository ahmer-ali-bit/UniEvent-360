import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import '../utils/formatters.dart';
import 'app_card.dart';

/// One labelled value for bar / donut charts.
class ChartPoint {
  const ChartPoint(this.label, this.value, {this.color});
  final String label;
  final double value;
  final Color? color;
}

class _ChartShell extends StatelessWidget {
  const _ChartShell({
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    required this.height,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.title.copyWith(color: p.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          AppSpacing.v16,
          SizedBox(
            height: height,
            child: RepaintBoundary(child: child),
          ),
        ],
      ),
    );
  }
}

/// Line chart card (e.g. bookings over 7 days). [labels] go under the x-axis.
class LineChartCard extends StatelessWidget {
  const LineChartCard({
    super.key,
    required this.title,
    required this.values,
    required this.labels,
    this.subtitle,
    this.color = AppColors.primary,
    this.height = 180,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final List<double> values;
  final List<String> labels;
  final Color color;
  final double height;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = values.isEmpty ? 1.0 : values.reduce((a, b) => a > b ? a : b);
    return _ChartShell(
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      height: height,
      child: values.isEmpty
          ? Center(
              child: Text(
                'No data yet',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            )
          : LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY <= 0 ? 1 : maxY * 1.2,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: p.border,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          Formatters.compact(v),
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
                        if (i < 0 || i >= labels.length || v != i.toDouble()) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            labels[i],
                            style: AppTextStyles.micro.copyWith(
                              color: p.textHint,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => context.isDark
                        ? AppColors.darkSurfaceVariant
                        : AppColors.lightTextPrimary,
                    getTooltipItems: (spots) => spots
                        .map(
                          (s) => LineTooltipItem(
                            Formatters.number(s.y),
                            AppTextStyles.label.copyWith(color: Colors.white),
                          ),
                        )
                        .toList(),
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
                    dotData: const FlDotData(show: false),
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
              duration: const Duration(milliseconds: 500),
            ),
    );
  }
}

/// Vertical bar chart card (e.g. revenue by event / tier).
class BarChartCard extends StatelessWidget {
  const BarChartCard({
    super.key,
    required this.title,
    required this.points,
    this.subtitle,
    this.color = AppColors.primary,
    this.height = 180,
    this.valueFormatter,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final List<ChartPoint> points;
  final Color color;
  final double height;
  final String Function(double)? valueFormatter;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fmt = valueFormatter ?? (double v) => Formatters.compact(v);
    final maxY = points.isEmpty
        ? 1.0
        : points.map((e) => e.value).reduce((a, b) => a > b ? a : b);
    return _ChartShell(
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      height: height,
      child: points.isEmpty
          ? Center(
              child: Text(
                'No data yet',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            )
          : BarChart(
              BarChartData(
                maxY: maxY <= 0 ? 1 : maxY * 1.2,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: p.border,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          fmt(v),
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
                      getTitlesWidget: (v, meta) {
                        final i = v.toInt();
                        if (i < 0 || i >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            points[i].label,
                            style: AppTextStyles.micro.copyWith(
                              color: p.textHint,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => context.isDark
                        ? AppColors.darkSurfaceVariant
                        : AppColors.lightTextPrimary,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                      fmt(rod.toY),
                      AppTextStyles.label.copyWith(color: Colors.white),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < points.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: points[i].value,
                          color: points[i].color ?? color,
                          width: points.length > 8 ? 10 : 18,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              duration: const Duration(milliseconds: 500),
            ),
    );
  }
}

/// Donut chart card with a legend (e.g. tickets by tier, students vs outsiders).
class DonutChartCard extends StatelessWidget {
  const DonutChartCard({
    super.key,
    required this.title,
    required this.points,
    this.subtitle,
    this.centerLabel,
    this.centerValue,
    this.height = 170,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final List<ChartPoint> points;
  final String? centerLabel;
  final String? centerValue;
  final double height;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = points.fold<double>(0, (a, b) => a + b.value);
    Color colorAt(int i) =>
        points[i].color ??
        AppColors.chartSeries[i % AppColors.chartSeries.length];
    return _ChartShell(
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      height: height,
      child: total <= 0
          ? Center(
              child: Text(
                'No data yet',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            )
          : Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: height * 0.28,
                          sections: [
                            for (var i = 0; i < points.length; i++)
                              PieChartSectionData(
                                value: points[i].value,
                                color: colorAt(i),
                                radius: height * 0.16,
                                showTitle: false,
                              ),
                          ],
                        ),
                        duration: const Duration(milliseconds: 500),
                      ),
                      if (centerValue != null)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              centerValue!,
                              style: AppTextStyles.h3.copyWith(
                                color: p.textPrimary,
                              ),
                            ),
                            if (centerLabel != null)
                              Text(
                                centerLabel!,
                                style: AppTextStyles.micro.copyWith(
                                  color: p.textSecondary,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                AppSpacing.h12,
                Expanded(
                  flex: 5,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < points.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: colorAt(i),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    points[i].label,
                                    style: AppTextStyles.caption.copyWith(
                                      color: p.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '${(points[i].value / total * 100).round()}%',
                                  style: AppTextStyles.label.copyWith(
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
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
