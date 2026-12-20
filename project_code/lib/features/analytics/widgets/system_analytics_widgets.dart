import 'package:firebase_core/firebase_core.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/system_analytics_models.dart';
import '../../../data/models/user_model.dart';
import '../../approvals/widgets/approval_widgets.dart' show EventThumb;
import '../../reports/logic/report_logic.dart';
import '../../reports/widgets/report_widgets.dart';
import '../logic/system_analytics_logic.dart';
import 'analytics_widgets.dart' show LegendDot;

Color _tooltipBg(BuildContext context) =>
    context.isDark ? AppColors.darkSurfaceVariant : AppColors.lightTextPrimary;

/// Overview · Users · Events · Revenue · Firebase with a sliding underline.
/// The selected tab scrolls into view (e.g. `?tab=firebase` on phones).
class SysTabBar extends StatefulWidget {
  const SysTabBar({super.key, required this.value, required this.onChanged});

  final SystemTab value;
  final ValueChanged<SystemTab> onChanged;

  @override
  State<SysTabBar> createState() => _SysTabBarState();
}

class _SysTabBarState extends State<SysTabBar> {
  final _keys = {for (final t in SystemTab.values) t: GlobalKey()};
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(SysTabBar old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final tab = _keys[widget.value]?.currentContext?.findRenderObject();
    final bar = context.findRenderObject();
    if (!mounted || !_scroll.hasClients || tab is! RenderBox) return;
    if (bar is! RenderBox) return;
    final pos = _scroll.position;
    final x = tab.localToGlobal(Offset.zero, ancestor: bar).dx + pos.pixels;
    final target = (x - (pos.viewportDimension - tab.size.width) / 2).clamp(
      0.0,
      pos.maxScrollExtent,
    );
    _scroll.animateTo(
      target,
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.enter,
    );
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final t in SystemTab.values)
              Semantics(
                key: _keys[t],
                selected: t == value,
                button: true,
                child: InkWell(
                  onTap: () => widget.onChanged(t),
                  borderRadius: AppRadius.brSm,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: IntrinsicWidth(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSpacing.v12,
                          AnimatedDefaultTextStyle(
                            duration: d,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: t == value
                                  ? AppColors.primary
                                  : p.textSecondary,
                              fontWeight: t == value
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            child: Text(t.label, textAlign: TextAlign.center),
                          ),
                          AppSpacing.v12,
                          AnimatedContainer(
                            duration: d,
                            curve: AppMotion.emphasized,
                            height: 3,
                            margin: EdgeInsets.symmetric(
                              horizontal: t == value ? 0 : 14,
                            ),
                            decoration: BoxDecoration(
                              color: t == value
                                  ? AppColors.primary
                                  : Colors.transparent,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tiny trend line of a KPI card (no axes, no touch).
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    required this.color,
    this.width = 84,
    this.height = 34,
  });

  final List<double> values;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) return SizedBox(width: width, height: height);
    final lo = values.reduce((a, b) => a < b ? a : b);
    final hi = values.reduce((a, b) => a > b ? a : b);
    return SizedBox(
      width: width,
      height: height,
      child: LineChart(
        LineChartData(
          minY: lo,
          maxY: hi == lo ? lo + 1 : hi,
          minX: 0,
          maxX: values.length - 1.0,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (final (i, v) in values.indexed) FlSpot(i.toDouble(), v),
              ],
              isCurved: true,
              preventCurveOverShooting: true,
              color: color,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: 0.28),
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

/// Tinted KPI card of the design: label + icon, big value, caption, trend
/// and a sparkline.
class SysKpiCard extends StatelessWidget {
  const SysKpiCard({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.caption,
    this.value,
    this.formatter,
    this.text,
    this.suffix,
    this.trend,
    this.note = '',
    this.spark = const [],
    this.onTap,
  }) : assert(value != null || text != null, 'Provide value or text');

  final String label;
  final IconData icon;
  final Color color;
  final String caption;
  final num? value;
  final String Function(num)? formatter;
  final String? text;
  final String? suffix;
  final double? trend;
  final String note;
  final List<double> spark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = trend;
    final big = AppTextStyles.h1.copyWith(color: p.textPrimary);
    return AppPressable(
      onTap: onTap,
      enabled: onTap != null,
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: context.isDark ? 0.16 : 0.08),
              p.surface,
            ],
          ),
          borderRadius: AppRadius.brMd,
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            // Phones (2 per row): smaller header, sparkline under the note.
            final compact = c.maxWidth < 200;
            final note = Text.rich(
              TextSpan(
                children: [
                  if (t != null)
                    TextSpan(
                      text: '${ReportLogic.trendLabel(t)}  ',
                      style: TextStyle(
                        color: t >= 0 ? AppColors.success : AppColors.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  TextSpan(text: this.note),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.micro.copyWith(color: p.textHint),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            (compact
                                    ? AppTextStyles.caption
                                    : AppTextStyles.bodyMedium)
                                .copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                    ),
                    AppSpacing.h4,
                    Container(
                      width: compact ? 28 : 34,
                      height: compact ? 28 : 34,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: AppRadius.brSm,
                      ),
                      child: Icon(icon, size: compact ? 16 : 19, color: color),
                    ),
                  ],
                ),
                AppSpacing.v8,
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      if (value case final v?)
                        AnimatedCount(
                          value: v,
                          style: big,
                          formatter: formatter,
                        )
                      else
                        Text(text!, style: big, maxLines: 1),
                      if (suffix case final s?) ...[
                        AppSpacing.h4,
                        Text(
                          s,
                          style: AppTextStyles.title.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                AppSpacing.v4,
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v8,
                if (compact) ...[
                  SizedBox(height: 28, child: note),
                  AppSpacing.v4,
                  Sparkline(
                    values: spark,
                    color: color,
                    width: c.maxWidth,
                    height: 28,
                  ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: note),
                      AppSpacing.h8,
                      Sparkline(values: spark, color: color),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Line ↔ bars switch of the Monthly Revenue Trend.
class ChartModeToggle extends StatelessWidget {
  const ChartModeToggle({
    super.key,
    required this.bars,
    required this.onChanged,
  });

  final bool bars;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget item(bool b, IconData icon, String tip) {
      final on = bars == b;
      return Tooltip(
        message: tip,
        child: InkWell(
          onTap: () => onChanged(b),
          borderRadius: AppRadius.brSm,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: on ? p.primarySoft : Colors.transparent,
              borderRadius: AppRadius.brSm,
              border: Border.all(
                color: on ? AppColors.primary : Colors.transparent,
              ),
            ),
            child: Icon(
              icon,
              size: 18,
              color: on ? AppColors.primary : p.textSecondary,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: AppRadius.brSm,
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(false, Icons.show_chart_rounded, 'Line chart'),
          item(true, Icons.bar_chart_rounded, 'Bar chart'),
        ],
      ),
    );
  }
}

/// 12 months of Live / Sandbox / Cash as lines (dots) or grouped bars.
class MonthlyTrendChart extends StatelessWidget {
  const MonthlyTrendChart({
    super.key,
    required this.months,
    this.bars = false,
    this.height = 260,
  });

  static const live = AppColors.success;
  static const sandbox = AppColors.info;
  static const cash = AppColors.accent;

  final List<MonthStats> months;
  final bool bars;
  final double height;

  String _tip(int i) {
    final m = months[i];
    return '${m.label}\n'
        'Live  ${Formatters.currencyCompact(m.live)}\n'
        'Sandbox  ${Formatters.currencyCompact(m.sandbox)}\n'
        'Cash  ${Formatters.currencyCompact(m.cash)}\n'
        'Revenue  ${Formatters.currencyCompact(m.total)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = months.fold<int>(
      0,
      (a, m) => [a, m.live, m.sandbox, m.cash].reduce((x, y) => x > y ? x : y),
    );
    if (top == 0) {
      return const ChartEmpty(
        message: 'No payments in the last 12 months yet.',
        icon: Icons.show_chart_rounded,
      );
    }
    final hint = AppTextStyles.micro.copyWith(color: p.textHint);
    final maxY = top * 1.15;
    return LayoutBuilder(
      builder: (context, c) {
        final every = (months.length / (c.maxWidth / 58).floor().clamp(2, 12))
            .ceil();
        final titles = FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (v, meta) => v == meta.max
                  ? const SizedBox.shrink()
                  : SideTitleWidget(
                      meta: meta,
                      child: Text(Formatters.compact(v), style: hint),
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
                if (v != i.toDouble() ||
                    i < 0 ||
                    i >= months.length ||
                    (months.length - 1 - i) % every != 0) {
                  return const SizedBox.shrink();
                }
                final label = months[i].label;
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    c.maxWidth < 600 ? label.split(' ').first : label,
                    style: hint,
                  ),
                );
              },
            ),
          ),
        );
        final grid = FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: p.border, strokeWidth: 1, dashArray: [4, 4]),
        );
        final tipStyle = AppTextStyles.micro.copyWith(color: Colors.white);
        final chart = bars
            ? BarChart(
                BarChartData(
                  maxY: maxY,
                  alignment: BarChartAlignment.spaceAround,
                  borderData: FlBorderData(show: false),
                  gridData: grid,
                  titlesData: titles,
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipColor: (_) => _tooltipBg(context),
                      getTooltipItem: (g, _, _, _) =>
                          BarTooltipItem(_tip(g.x), tipStyle),
                    ),
                  ),
                  barGroups: [
                    for (final (i, m) in months.indexed)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 2,
                        barRods: [
                          for (final (v, color) in [
                            (m.live, live),
                            (m.sandbox, sandbox),
                            (m.cash, cash),
                          ])
                            BarChartRodData(
                              toY: v.toDouble(),
                              color: color,
                              width: ((c.maxWidth - 60) / months.length / 4.5)
                                  .clamp(2.0, 10.0),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                duration: const Duration(milliseconds: 600),
              )
            : LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxY,
                  minX: 0,
                  maxX: (months.length - 1).toDouble(),
                  borderData: FlBorderData(show: false),
                  gridData: grid,
                  titlesData: titles,
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipColor: (_) => _tooltipBg(context),
                      getTooltipItems: (spots) => [
                        for (final (k, s) in spots.indexed)
                          k > 0
                              ? null
                              : LineTooltipItem(_tip(s.x.toInt()), tipStyle),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    for (final (pick, color) in [
                      ((MonthStats m) => m.live, live),
                      ((MonthStats m) => m.sandbox, sandbox),
                      ((MonthStats m) => m.cash, cash),
                    ])
                      LineChartBarData(
                        spots: [
                          for (final (i, m) in months.indexed)
                            FlSpot(i.toDouble(), pick(m).toDouble()),
                        ],
                        color: color,
                        barWidth: 2.2,
                        dotData: FlDotData(
                          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                            radius: 3.2,
                            color: p.surface,
                            strokeWidth: 2,
                            strokeColor: color,
                          ),
                        ),
                      ),
                  ],
                ),
                duration: const Duration(milliseconds: 600),
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.xs,
              alignment: WrapAlignment.center,
              children: [
                LegendDot(label: 'Live', color: live),
                LegendDot(label: 'Sandbox', color: sandbox),
                LegendDot(label: 'Cash', color: cash),
              ],
            ),
            AppSpacing.v12,
            SizedBox(height: height, child: chart),
          ],
        );
      },
    );
  }
}

/// Donut colours: series order, grey for "Others".
List<Slice> sysSlices(List<(String, int)> rows, BuildContext context) => [
  for (final (i, (label, n)) in rows.indexed)
    Slice(
      label,
      n,
      label == 'Others'
          ? context.palette.textHint
          : AppColors.chartSeries[i % AppColors.chartSeries.length],
    ),
];

/// Label · bar · "420 (28%)" rows, busiest first.
class ShareBars extends StatelessWidget {
  const ShareBars({
    super.key,
    required this.rows,
    required this.empty,
    this.color = AppColors.primary,
    this.colors,
    this.labelWidth = 104,
    this.format,
  });

  final List<(String, int)> rows;
  final String empty;
  final Color color;

  /// One colour per row (else [color]).
  final List<Color>? colors;
  final double labelWidth;

  /// Value text (default: number). The share is added in brackets.
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return ChartEmpty(message: empty, icon: Icons.bar_chart_rounded);
    }
    final total = rows.fold(0, (s, r) => s + r.$2);
    final max = rows.fold(0, (m, r) => r.$2 > m ? r.$2 : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (label, n)) in rows.indexed)
          BarRow(
            label: label,
            value: n,
            max: max,
            trailing:
                '${(format ?? Formatters.number)(n)} '
                '(${SystemLogic.share(n, total)})',
            color: colors?[i] ?? color,
            labelWidth: labelWidth,
          ).staggered(i),
      ],
    );
  }
}

/// Gold / silver / bronze rank badge.
class RankMedal extends StatelessWidget {
  const RankMedal(this.rank, {super.key});

  static const _gold = Color(0xFFF59E0B);
  static const _bronze = Color(0xFFB45309);

  final int rank;

  @override
  Widget build(BuildContext context) {
    final color = switch (rank) {
      1 => _gold,
      2 => context.palette.textHint,
      _ => _bronze,
    };
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.75), color],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        '$rank',
        style: AppTextStyles.micro.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// One leaderboard row.
class LeaderRow extends StatelessWidget {
  const LeaderRow({
    super.key,
    required this.rank,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.caption,
    this.onTap,
  });

  final int rank;
  final Widget leading;
  final String title;
  final String subtitle;
  final String value;
  final String caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.brSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: [
            RankMedal(rank),
            AppSpacing.h12,
            leading,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: AppTextStyles.label.copyWith(color: p.textPrimary),
                ),
                Text(
                  caption,
                  style: AppTextStyles.micro.copyWith(color: p.textHint),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One Top Performers column: header + up to 3 rows (or a hint).
class LeaderPanel extends StatelessWidget {
  const LeaderPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.rows,
    required this.empty,
  });

  final String title;
  final IconData icon;
  final List<Widget> rows;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(color: p.textPrimary),
                ),
              ),
            ],
          ),
          AppSpacing.v8,
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                empty,
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: p.textHint),
              ),
            )
          else
            for (final (i, r) in rows.indexed) r.staggered(i),
        ],
      ),
    );
  }
}

/// Money text of a leader: real money, or test money when only that.
String leaderMoney(int revenue, int sandbox) => revenue > 0 || sandbox == 0
    ? Formatters.currencyCompact(revenue)
    : Formatters.currencyCompact(sandbox);

String leaderCaption(int revenue, int sandbox) =>
    revenue > 0 || sandbox == 0 ? 'Revenue' : 'Sandbox';

/// Top organizers by money.
class OrganizersPanel extends StatelessWidget {
  const OrganizersPanel({super.key, required this.organizers});

  final List<TopOrganizer> organizers;

  @override
  Widget build(BuildContext context) => LeaderPanel(
    title: 'Top 3 Organizers',
    icon: Icons.groups_2_outlined,
    empty: 'No organizer revenue yet.',
    rows: [
      for (final (i, o) in organizers.indexed)
        LeaderRow(
          rank: i + 1,
          leading: AppAvatar(
            imageUrl: o.user?.photoUrl,
            name: o.name,
            size: 40,
          ),
          title: o.name,
          subtitle: o.user?.departmentName ?? 'Organizer',
          value: leaderMoney(o.revenue, o.sandbox),
          caption: leaderCaption(o.revenue, o.sandbox),
        ),
    ],
  );
}

/// Top events by money (tap → event review).
class EventsPanel extends StatelessWidget {
  const EventsPanel({super.key, required this.events, this.onEvent});

  final List<TopEvent> events;
  final ValueChanged<TopEvent>? onEvent;

  @override
  Widget build(BuildContext context) => LeaderPanel(
    title: 'Top 3 Events (by Revenue)',
    icon: Icons.emoji_events_outlined,
    empty: 'No ticket sales yet.',
    rows: [
      for (final (i, e) in events.indexed)
        LeaderRow(
          rank: i + 1,
          leading: ClipRRect(
            borderRadius: AppRadius.brSm,
            child: EventThumb(event: e.event, size: 44),
          ),
          title: e.event.title,
          subtitle: Formatters.date(e.event.startAt),
          value: leaderMoney(e.revenue, e.sandbox),
          caption: leaderCaption(e.revenue, e.sandbox),
          onTap: onEvent == null ? null : () => onEvent!(e),
        ),
    ],
  );
}

/// Students / volunteers with the most attended events.
class AttendeesPanel extends StatelessWidget {
  const AttendeesPanel({super.key, required this.users});

  final List<UserModel> users;

  @override
  Widget build(BuildContext context) => LeaderPanel(
    title: 'Top 3 Attendees',
    icon: Icons.local_activity_outlined,
    empty: 'No attended events yet.',
    rows: [
      for (final (i, u) in users.indexed)
        LeaderRow(
          rank: i + 1,
          leading: AppAvatar(imageUrl: u.photoUrl, name: u.name, size: 40),
          title: u.name,
          subtitle: u.email,
          value: Formatters.number(u.eventsAttended),
          caption: 'Events',
        ),
    ],
  );
}

/// The three leaderboards (columns on wide screens, stacked on phones).
class TopPerformersView extends StatelessWidget {
  const TopPerformersView({
    super.key,
    required this.top,
    required this.wide,
    this.onEvent,
  });

  final TopPerformers top;
  final bool wide;
  final ValueChanged<TopEvent>? onEvent;

  @override
  Widget build(BuildContext context) {
    final panels = [
      OrganizersPanel(organizers: top.organizers),
      EventsPanel(events: top.events, onEvent: onEvent),
      AttendeesPanel(users: top.attendees),
    ];
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, w) in panels.indexed) ...[
            if (i > 0) AppSpacing.v12,
            w,
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, w) in panels.indexed) ...[
            if (i > 0) AppSpacing.h12,
            Expanded(child: w),
          ],
        ],
      ),
    );
  }
}

/// Opens this project's Usage page in the Firebase Console.
Future<void> openFirebaseConsole(BuildContext context) async {
  final id = Firebase.apps.isEmpty ? null : Firebase.app().options.projectId;
  final uri = Uri.parse(
    id == null
        ? 'https://console.firebase.google.com/'
        : 'https://console.firebase.google.com/project/$id/usage',
  );
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    context.showToast('Could not open the console', type: ToastType.error);
  }
}

/// "Within free tier limits ✓" pill.
class QuotaChip extends StatelessWidget {
  const QuotaChip({super.key, required this.level, this.short = false});

  final QuotaLevel level;
  final bool short;

  static Color colorOf(QuotaLevel l) => switch (l) {
    QuotaLevel.ok => AppColors.success,
    QuotaLevel.warning => AppColors.warning,
    QuotaLevel.over => AppColors.error,
  };

  static IconData iconOf(QuotaLevel l) => switch (l) {
    QuotaLevel.ok => Icons.check_circle_outline_rounded,
    QuotaLevel.warning => Icons.warning_amber_rounded,
    QuotaLevel.over => Icons.error_outline_rounded,
  };

  @override
  Widget build(BuildContext context) => AppChip(
    label: short ? level.short : level.label,
    icon: iconOf(level),
    color: colorOf(level),
  );
}

/// One usage line: icon, label, "used / limit (x%)" and a thin bar.
class UsageLine extends StatelessWidget {
  const UsageLine({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.ratio,
  });

  final IconData icon;
  final String label;
  final String value;

  /// Null = not measurable in the app (no bar).
  final double? ratio;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = ratio;
    final color = r == null
        ? p.textSecondary
        : QuotaChip.colorOf(QuotaLogic.level(r));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: p.textSecondary),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                ),
              ),
              AppSpacing.h8,
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(
                    color: r != null && r >= QuotaLogic.warnAt
                        ? color
                        : p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (r != null) ...[
            AppSpacing.v4,
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: r.clamp(0, 1).toDouble()),
                duration: AppMotion.of(context, AppMotion.slow),
                curve: AppMotion.enter,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 5,
                  color: color,
                  backgroundColor: p.surfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Spark plan usage lines (writes, storage, auth, reads, deletes).
class QuotaUsageList extends StatelessWidget {
  const QuotaUsageList({super.key, required this.quota, this.full = false});

  final QuotaSnapshot quota;

  /// Also lists reads + deletes (Console only).
  final bool full;

  @override
  Widget build(BuildContext context) {
    String of(num used, num limit, double ratio) =>
        '${Formatters.compact(used)} / ${Formatters.compact(limit)} '
        '(${QuotaLogic.used(ratio)})';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UsageLine(
          icon: Icons.edit_note_rounded,
          label: 'Daily writes (estimated)',
          value: of(
            quota.writesToday,
            QuotaLogic.writesPerDay,
            quota.writesRatio,
          ),
          ratio: quota.writesRatio,
        ),
        UsageLine(
          icon: Icons.storage_rounded,
          label: 'Stored data (estimated)',
          value:
              '${QuotaLogic.mb(quota.storageMb)} / 1 GiB '
              '(${QuotaLogic.used(quota.storageRatio)})',
          ratio: quota.storageRatio,
        ),
        UsageLine(
          icon: Icons.verified_user_outlined,
          label: 'Auth users (max MAU)',
          value: of(quota.users, QuotaLogic.authMau, quota.authRatio),
          ratio: quota.authRatio,
        ),
        UsageLine(
          icon: Icons.visibility_outlined,
          label: 'Daily reads',
          value: '${Formatters.compact(QuotaLogic.readsPerDay)} free · Console',
        ),
        if (full)
          UsageLine(
            icon: Icons.delete_outline_rounded,
            label: 'Daily deletes',
            value:
                '${Formatters.compact(QuotaLogic.deletesPerDay)} free · Console',
          ),
      ],
    );
  }
}

/// Stored data per collection, biggest first.
class StorageBreakdown extends StatelessWidget {
  const StorageBreakdown({super.key, required this.quota});

  final QuotaSnapshot quota;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final e in quota.counts.entries)
        if (e.value > 0) (e.key, QuotaLogic.collectionMb(e.key, e.value)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (rows.isEmpty) {
      return const ChartEmpty(
        message: 'No stored documents yet.',
        icon: Icons.storage_rounded,
        height: 120,
      );
    }
    final total = quota.storageMb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (c, mb)) in rows.indexed)
          BarRow(
            label: c.label,
            value: mb,
            max: rows.first.$2,
            trailing:
                '${QuotaLogic.mb(mb)} '
                '(${ReportLogic.percent(total <= 0 ? null : mb / total)})',
            color: AppColors.chartSeries[i % AppColors.chartSeries.length],
            labelWidth: 112,
          ).staggered(i),
      ],
    );
  }
}

/// Estimated writes of the last 14 days.
class WritesTrend extends StatelessWidget {
  const WritesTrend({super.key, required this.quota, this.height = 160});

  final QuotaSnapshot quota;
  final double height;

  @override
  Widget build(BuildContext context) {
    final w = quota.writesTrend;
    if (w.every((v) => v == 0)) {
      return ChartEmpty(
        message: 'No counted activity in the last 14 days.',
        icon: Icons.edit_note_rounded,
        height: height,
      );
    }
    final labels = [for (final d in quota.days) SystemLogic.dayLabel(d.date)];
    return ReportLineChart(
      values: [for (final v in w) v.toDouble()],
      labels: labels,
      height: height,
      color: AppColors.success,
      mark: w.length - 1,
      tooltip: (i) =>
          '${labels[i]}: ~${Formatters.number(w[i])} writes\n'
          '${quota.days[i].bookings} bookings · ${quota.days[i].scans} scans'
          ' · ${quota.days[i].newUsers} sign-ups',
    );
  }
}

/// Collection · documents · estimated size table.
class CollectionTable extends StatelessWidget {
  const CollectionTable({super.key, required this.quota});

  final QuotaSnapshot quota;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final head = AppTextStyles.micro.copyWith(
      color: p.textHint,
      letterSpacing: 0.6,
      fontWeight: FontWeight.w700,
    );
    final cell = AppTextStyles.caption.copyWith(color: p.textPrimary);
    Widget row(List<Widget> cells, {bool header = false}) => Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: header ? p.surfaceVariant : null,
        border: header ? null : Border(top: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          Expanded(flex: 5, child: cells[0]),
          Expanded(flex: 3, child: cells[1]),
          Expanded(flex: 3, child: cells[2]),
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
          children: [
            row(header: true, [
              Text('COLLECTION', style: head),
              Text('DOCUMENTS', style: head, textAlign: TextAlign.right),
              Text('EST. SIZE', style: head, textAlign: TextAlign.right),
            ]),
            for (final c in TrackedCollection.values)
              row([
                Text(
                  c.label,
                  style: cell,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  Formatters.number(quota.counts[c] ?? 0),
                  style: cell,
                  textAlign: TextAlign.right,
                ),
                Text(
                  QuotaLogic.mb(
                    QuotaLogic.collectionMb(c, quota.counts[c] ?? 0),
                  ),
                  style: cell,
                  textAlign: TextAlign.right,
                ),
              ]),
            row([
              Text('Total', style: cell.copyWith(fontWeight: FontWeight.w700)),
              Text(
                Formatters.number(quota.documents),
                style: cell.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.right,
              ),
              Text(
                QuotaLogic.mb(quota.storageMb),
                style: cell.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.right,
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Big coloured status of the Firebase tab.
class QuotaStatusCard extends StatelessWidget {
  const QuotaStatusCard({super.key, required this.quota});

  final QuotaSnapshot quota;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final level = quota.level;
    final color = QuotaChip.colorOf(level);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: context.isDark ? 0.2 : 0.1),
            p.surface,
          ],
        ),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(QuotaChip.iconOf(level), color: color, size: 28),
          ).animate().scale(
            begin: const Offset(0.6, 0.6),
            duration: AppMotion.of(context, AppMotion.slow),
            curve: Curves.easeOutBack,
          ),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  level.label,
                  style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                ),
                AppSpacing.v4,
                Text(
                  'Spark (free) plan · ${Formatters.number(quota.documents)} '
                  'documents · checked ${Formatters.time(quota.at)}',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How the estimates are made (expandable).
class EstimateNotes extends StatelessWidget {
  const EstimateNotes({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.caption.copyWith(color: p.textSecondary);
    Widget line(String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: style),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
          leading: const Icon(
            Icons.calculate_outlined,
            color: AppColors.primary,
          ),
          title: Text(
            'How these estimates work',
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ),
          children: [
            line(
              'Writes = sign-ups × ${QuotaLogic.writesPerSignUp} + bookings × '
              '${QuotaLogic.writesPerBooking} + ticket scans × '
              '${QuotaLogic.writesPerScan} (documents written in the same '
              'batch), from today\'s stats/daily counter.',
            ),
            line(
              'Not counted: notifications read, bookmarks, Q&A, feedback and '
              'settings — real writes are a bit higher.',
            ),
            line(
              'Stored data = documents × average size (user 1.5 KB, event '
              '4 KB, booking + tickets 3 KB, logs 0.5–1 KB).',
            ),
            line(
              'Reads and deletes cannot be counted by the app. A quota that '
              'runs out pauses only that service until the next day / month.',
            ),
            line(
              'Images are on Cloudinary (free), so Firebase Storage and '
              'bandwidth are not used.',
            ),
          ],
        ),
      ),
    );
  }
}
