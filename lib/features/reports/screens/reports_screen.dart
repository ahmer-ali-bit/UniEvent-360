import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/report_models.dart';
import '../../../data/repositories/report_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/reports_provider.dart';
import '../logic/report_logic.dart';
import '../widgets/report_widgets.dart';

/// M24 — Organizer Reports tab (`/o/reports`): range, 4 KPIs, daily
/// revenue and "My Events Performance".
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => ReportsProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<ReportRepository?>(),
      )..load(),
      child: const _ReportsView(),
    );
  }
}

class _ReportsView extends StatefulWidget {
  const _ReportsView();

  @override
  State<_ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<_ReportsView> {
  ReportsProvider get _r => context.read<ReportsProvider>();

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _range(ReportRange range) async {
    if (range != ReportRange.custom) return _r.setRange(range);
    final p = DateUtilsX.nowPkt(_r.now);
    final today = DateTime(p.year, p.month, p.day);
    final current = _r.period;
    final s = DateUtilsX.toPkt(current.start);
    final e = DateUtilsX.toPkt(current.lastDay);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: DateTime(s.year, s.month, s.day),
        end: DateTime(e.year, e.month, e.day),
      ),
      helpText: 'Report dates (max ${ReportLogic.maxDays} days)',
      saveText: 'Apply',
    );
    if (picked == null || !mounted) return;
    if (picked.duration.inDays >= ReportLogic.maxDays) {
      context.showToast(
        'Showing the last ${ReportLogic.maxDays} days of that range',
        type: ToastType.info,
      );
    }
    await _r.setRange(ReportRange.custom, from: picked.start, to: picked.end);
  }

  Future<void> _export() async {
    try {
      await _r.export();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  void _open(EventModel e) => context.push(RouteNames.organizerReport(e.id));

  // ───────────────────────── Pieces ─────────────────────────

  Widget _exportButton(ReportsProvider r) => CleanIconButton(
    icon: Icons.ios_share_rounded,
    tooltip: 'Export PDF',
    onPressed: r.data == null || r.exporting ? null : _export,
  );

  List<Widget> _kpis(OverviewData d) {
    final (rating, count) = d.rating;
    return [
      ReportKpi(
        label: 'Total Revenue',
        icon: Icons.payments_rounded,
        color: AppColors.success,
        value: d.totalRevenue,
        formatter: Formatters.currency,
        trend: d.revenueTrend,
        note: d.revenueTrend == null
            ? 'No earlier data'
            : d.period.compareLabel,
      ),
      ReportKpi(
        label: 'Total Bookings',
        icon: Icons.confirmation_number_rounded,
        color: AppColors.primary,
        value: d.totalBookings,
        formatter: Formatters.number,
        note: 'Confirmed',
      ),
      ReportKpi(
        label: 'Avg Attendance',
        icon: Icons.how_to_reg_rounded,
        color: AppColors.info,
        text: ReportLogic.percent(d.attendance),
        note: 'Ended events',
      ),
      ReportKpi(
        label: 'Avg Rating',
        icon: Icons.star_rounded,
        color: AppColors.gold,
        text: rating == null ? '—' : '${ReportLogic.rating(rating)} ★',
        note: count == 0 ? 'No ratings yet' : '$count ratings',
      ),
    ];
  }

  Widget _chart(OverviewData d, {double height = 200}) => ReportCard(
    title: 'Revenue Overview (${d.period.label})',
    icon: Icons.show_chart_rounded,
    child: !d.hasRevenue
        ? ChartEmpty(message: 'No revenue in this period yet', height: height)
        : ReportLineChart(
            height: height,
            values: d.series,
            labels: [for (final b in d.buckets) b.label],
            tooltip: (i) =>
                '${d.buckets[i].label}\n'
                '${Formatters.currency(d.money[i].net)} • '
                '${d.money[i].count} bookings',
          ),
  );

  Widget _listHeader(ReportsProvider r) => Row(
    children: [
      Expanded(
        child: Text(
          'My Events Performance',
          style: AppTextStyles.title.copyWith(
            color: context.palette.textPrimary,
          ),
        ),
      ),
      _listActions(r),
    ],
  );

  Widget _listActions(ReportsProvider r) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (r.rowsLoading)
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      if (r.canShowAll)
        TextButton(
          onPressed: r.toggleAll,
          child: Text(r.showAll ? 'Show Less' : 'View All'),
        ),
    ],
  );

  Widget _noEvents() => const EmptyState(
    icon: Icons.event_busy_rounded,
    title: 'No events in this period',
    message: 'Events you run in this date range will show up here.',
    compact: true,
  );

  Widget _loading({required bool wide}) => Column(
    children: [
      Row(
        children: [
          for (var i = 0; i < (wide ? 4 : 2); i++) ...[
            if (i > 0) AppSpacing.h12,
            const Expanded(
              child: SkeletonBox(height: 92, radius: AppRadius.lg),
            ),
          ],
        ],
      ),
      AppSpacing.v12,
      const SkeletonBox(height: 260, radius: AppRadius.lg),
      AppSpacing.v12,
      const SkeletonBox(height: 120, radius: AppRadius.lg),
    ],
  );

  Widget? _state(ReportsProvider r, {required bool wide}) {
    if (r.loading && r.data == null) return _loading(wide: wide);
    if (r.error case final e? when r.data == null) {
      return ErrorState(message: e.message, onRetry: r.refresh);
    }
    return null;
  }

  Widget _phone(ReportsProvider r) {
    final d = r.data;
    final state = _state(r, wide: false);
    final kpis = d == null ? const <Widget>[] : _kpis(d);
    return RefreshIndicator(
      onRefresh: r.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.huge,
        ),
        children: [
          CleanHeader(
            main: 'Reports &',
            soft: 'Analytics',
            actions: [_exportButton(r)],
          ),
          AppSpacing.v16,
          Align(
            alignment: Alignment.centerLeft,
            child: RangeButton(period: r.period, onSelected: _range),
          ),
          AppSpacing.v16,
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: state != null || d == null
                ? KeyedSubtree(
                    key: const ValueKey('state'),
                    child: state ?? const SizedBox.shrink(),
                  )
                : Column(
                    key: ValueKey(d.period.key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var row = 0; row < 2; row++) ...[
                        if (row > 0) AppSpacing.v12,
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: kpis[row * 2].staggered(row * 2)),
                              AppSpacing.h12,
                              Expanded(
                                child: kpis[row * 2 + 1].staggered(row * 2 + 1),
                              ),
                            ],
                          ),
                        ),
                      ],
                      AppSpacing.v16,
                      _chart(d, height: 180).staggered(4),
                      AppSpacing.v20,
                      _listHeader(r),
                      AppSpacing.v8,
                      if (d.events.isEmpty)
                        _noEvents()
                      else
                        for (final (i, e) in r.rows.indexed)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: PerformanceTile(
                              event: e,
                              revenue: d.revenue[e.id],
                              onTap: () => _open(e),
                            ).staggered(5 + i),
                          ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _web(ReportsProvider r) {
    final p = context.palette;
    final d = r.data;
    final state = _state(r, wide: true);
    return RefreshIndicator(
      onRefresh: r.refresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reports & Analytics',
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                    AppSpacing.v4,
                    Text(
                      'Revenue, bookings, attendance and ratings of your '
                      'events.',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              RangeButton(period: r.period, onSelected: _range),
              AppSpacing.h12,
              IntrinsicWidth(
                child: AppButton(
                  label: 'Export PDF',
                  icon: Icons.file_download_outlined,
                  variant: AppButtonVariant.outline,
                  fullWidth: false,
                  isLoading: r.exporting,
                  onPressed: d == null ? null : _export,
                ),
              ),
            ],
          ).fadeInUp(),
          AppSpacing.v24,
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: state != null || d == null
                ? KeyedSubtree(
                    key: const ValueKey('state'),
                    child: state ?? const SizedBox.shrink(),
                  )
                : Column(
                    key: ValueKey(d.period.key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, k) in _kpis(d).indexed) ...[
                              if (i > 0) AppSpacing.h16,
                              Expanded(child: k.staggered(i)),
                            ],
                          ],
                        ),
                      ),
                      AppSpacing.v20,
                      _chart(d, height: 260).staggered(4),
                      AppSpacing.v20,
                      ReportCard(
                        title: 'My Events Performance',
                        icon: Icons.leaderboard_rounded,
                        trailing: r.canShowAll || r.rowsLoading
                            ? _listActions(r)
                            : null,
                        child: d.events.isEmpty
                            ? _noEvents()
                            : PerformanceTable(
                                events: r.rows,
                                revenue: d.revenue,
                                onOpen: _open,
                              ),
                      ).staggered(5),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.watch<ReportsProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(r) : _phone(r)),
        );
      },
    );
  }
}
