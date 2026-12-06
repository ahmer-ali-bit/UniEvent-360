import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/repositories/analytics_repository.dart';
import '../../../providers/admin_report_provider.dart';
import '../../reports/logic/report_logic.dart';
import '../../reports/widgets/report_widgets.dart';
import '../logic/analytics_logic.dart';
import '../widgets/analytics_widgets.dart';

/// M28 — Report Detail (`/a/report/:metric`): Events · Users · Revenue ·
/// Attendance over a range, grouped by day / week / month, + PDF / CSV.
class AdminReportScreen extends StatelessWidget {
  const AdminReportScreen({super.key, required this.metric});

  final ReportMetric metric;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => AdminReportProvider(
        repo: c.read<AnalyticsRepository?>(),
        metric: metric,
      )..load(),
      child: const _ReportView(),
    );
  }
}

class _ReportView extends StatefulWidget {
  const _ReportView();

  @override
  State<_ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<_ReportView> {
  AdminReportProvider get _r => context.read<AdminReportProvider>();

  // ───────────────────────── Actions ─────────────────────────

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.adminAnalytics);
    }
  }

  Future<void> _span(AnalyticsSpan span) async {
    if (span != AnalyticsSpan.custom) return _r.setSpan(span);
    final p = DateUtilsX.nowPkt(_r.now);
    final today = DateTime(p.year, p.month, p.day);
    final s = DateUtilsX.toPkt(_r.window.start);
    final e = DateUtilsX.toPkt(_r.window.lastDay);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 3),
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: DateTime(s.year, s.month, s.day),
        end: DateTime(e.year, e.month, e.day),
      ),
      helpText: 'Report dates (max ${AnalyticsLogic.maxDays} days)',
      saveText: 'Apply',
    );
    if (picked == null || !mounted) return;
    if (picked.duration.inDays >= AnalyticsLogic.maxDays) {
      context.showToast(
        'Showing the last ${AnalyticsLogic.maxDays} days of that range',
        type: ToastType.info,
      );
    }
    await _r.setSpan(AnalyticsSpan.custom, from: picked.start, to: picked.end);
  }

  Future<void> _export(Future<void> Function() job) async {
    try {
      await job();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  void _pdf() => _export(_r.exportPdf);

  void _csv(Rect? origin) => _export(() => _r.exportCsv(origin: origin));

  // ───────────────────────── Sections ─────────────────────────

  Widget _filters(AdminReportProvider r) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: SpanButton(window: r.window, onSelected: _span),
        ),
      ),
      AppSpacing.h12,
      GranularityButton(
        value: r.granularity,
        allowed: r.window.allowed,
        onSelected: r.setGranularity,
      ),
    ],
  );

  Widget _totals(AnalyticsReport x) {
    final e = x.eventsTotal;
    final m = x.moneyTotal;
    return MiniStats(
      stats: [
        MiniStat(value: Formatters.number(e.count), label: 'Events'),
        MiniStat(
          value: '+${Formatters.number(x.newUsersTotal)}',
          label: 'New users',
          color: AppColors.info,
        ),
        MiniStat(
          value: Formatters.currencyCompact(m.total),
          label: 'Revenue',
          color: AppColors.success,
        ),
        MiniStat(
          value: ReportLogic.percent(e.attendance),
          label: 'Attendance',
          color: AppColors.accent,
        ),
      ],
    );
  }

  static String _title(ReportMetric m) => switch (m) {
    ReportMetric.events => 'Events Overview',
    ReportMetric.users => 'User Growth',
    ReportMetric.revenue => 'Revenue Overview (Rs.)',
    ReportMetric.attendance => 'Attendance Rate (%)',
  };

  static String _info(ReportMetric m) => switch (m) {
    ReportMetric.events =>
      'Approved, postponed and completed events by start date '
          '(upcoming ones are not counted yet).',
    ReportMetric.users => 'Total registered users at the end of each period.',
    ReportMetric.revenue =>
      'Live + cash payments. Sandbox (test) money is shown but never '
          'counted in revenue. Refunds are drawn below zero.',
    ReportMetric.attendance =>
      'Checked-in tickets ÷ booked tickets of the events in each period.',
  };

  Widget _chart(AdminReportProvider r, AnalyticsReport x) {
    final m = r.metric;
    final values = x.values(m);
    final labels = [for (final b in x.buckets) b.label];
    final peak = x.peak(m);
    final users = x.totalUsers;
    final Widget chart;
    if (values.every((v) => v == 0) &&
        !(m == ReportMetric.revenue &&
            x.moneyTotal.sandbox + x.moneyTotal.refunds > 0)) {
      chart = const ChartEmpty(
        message: 'No data in this range yet.',
        height: 220,
      );
    } else {
      chart = switch (m) {
        ReportMetric.events => CountBarChart(
          values: values,
          labels: labels,
          peak: peak,
          tooltip: (i) =>
              '${labels[i]}: ${x.events[i].count} events\n'
              '${Formatters.number(x.events[i].bookings)} bookings',
        ),
        ReportMetric.users => ReportLineChart(
          values: values,
          labels: labels,
          mark: peak,
          height: 240,
          tooltip: (i) =>
              '${labels[i]}: ${Formatters.number(users[i])} users\n'
              '+${x.newUsers[i]} new',
        ),
        ReportMetric.revenue => RevenueChart(report: x),
        ReportMetric.attendance => ReportLineChart(
          values: values,
          labels: labels,
          mark: peak,
          height: 240,
          color: AppColors.success,
          compactAxis: false,
          tooltip: (i) =>
              '${labels[i]}: ${ReportLogic.percent(x.events[i].attendance)}\n'
              '${x.events[i].scanned} / ${x.events[i].bookings} checked in',
        ),
      };
    }
    return ReportCard(
      title: _title(m),
      trailing: Tooltip(
        message: _info(m),
        triggerMode: TooltipTriggerMode.tap,
        child: Icon(
          Icons.info_outline_rounded,
          size: 20,
          color: context.palette.textSecondary,
        ),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: KeyedSubtree(
          key: ValueKey('${m.name}_${x.window.key}_${x.granularity.name}'),
          child: chart,
        ),
      ),
    );
  }

  Widget _insights(AdminReportProvider r, AnalyticsReport x) => ReportCard(
    title: 'Insights',
    icon: Icons.auto_graph_rounded,
    child: InsightsList(
      key: ValueKey(r.metric),
      insights: x.insights(r.metric),
    ),
  );

  Widget _exportCard(AdminReportProvider r) => ReportCard(
    title: 'Export Report',
    icon: Icons.file_download_outlined,
    child: ExportButtons(busy: r.exporting, onPdf: _pdf, onCsv: _csv),
  );

  Widget _content(AdminReportProvider r, AnalyticsReport x, bool wide) {
    final table = BucketTable(report: x, peak: x.peak(r.metric));
    return Column(
      key: ValueKey('${x.window.key}_${x.granularity.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _totals(x).staggered(0),
        AppSpacing.v16,
        _chart(r, x).staggered(1),
        AppSpacing.v16,
        table.staggered(2),
        AppSpacing.v16,
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: _insights(r, x).staggered(3)),
                AppSpacing.h16,
                Expanded(flex: 2, child: _exportCard(r).staggered(4)),
              ],
            ),
          )
        else ...[
          _insights(r, x).staggered(3),
          AppSpacing.v16,
          _exportCard(r).staggered(4),
        ],
      ],
    );
  }

  Widget? _state(AdminReportProvider r) {
    if (r.loading && r.report == null) {
      return Column(
        children: [
          const SkeletonBox(height: 64, radius: AppRadius.lg),
          AppSpacing.v12,
          const SkeletonBox(height: 280, radius: AppRadius.lg),
          AppSpacing.v12,
          const ShimmerList(
            itemCount: 3,
            layout: ShimmerLayout.compact,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
          ),
        ],
      );
    }
    if (r.error case final e? when r.report == null) {
      return ErrorState(message: e.message, onRetry: r.refresh);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final r = context.watch<AdminReportProvider>();
    final x = r.report;
    final state = _state(r);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900 || WebFrameScope.active(context);
        final body = RefreshIndicator(
          onRefresh: r.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: wide
                ? const EdgeInsets.all(AppSpacing.xxl)
                : const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    0,
                    AppSpacing.page,
                    AppSpacing.xxxl,
                  ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1200 : 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MetricTabs(value: r.metric, onChanged: r.setMetric),
                      AppSpacing.v16,
                      _filters(r),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: r.loading && x != null
                            ? const Padding(
                                padding: EdgeInsets.only(top: AppSpacing.sm),
                                child: LinearProgressIndicator(minHeight: 2),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      AppSpacing.v16,
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: state != null || x == null
                            ? KeyedSubtree(
                                key: const ValueKey('state'),
                                child: state ?? const SizedBox.shrink(),
                              )
                            : _content(r, x, wide),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
        if (wide) {
          return Scaffold(
            appBar: AppAppBar(
              title: 'Report Detail',
              subtitle: 'University-wide • ${r.window.label}',
              onBack: _back,
            ),
            body: body,
          );
        }
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.sm,
                  ),
                  child: CleanHeader(
                    main: 'Report',
                    soft: 'Detail',
                    subtitle: 'University-wide • ${r.window.label}',
                  ),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        );
      },
    );
  }
}
