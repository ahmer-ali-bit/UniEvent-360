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
import '../../../data/models/analytics_models.dart';
import '../../../data/repositories/analytics_repository.dart';
import '../../../data/repositories/approval_repository.dart';
import '../../../providers/analytics_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../reports/logic/report_logic.dart';
import '../../reports/widgets/report_widgets.dart';
import '../logic/analytics_logic.dart';
import '../widgets/analytics_widgets.dart';

/// M28 — Admin Analytics (`/a/analytics`): university-wide KPIs, user
/// growth, events by department, live events and pending items + PDF.
class AdminAnalyticsScreen extends StatelessWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => AnalyticsProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<AnalyticsRepository?>(),
        approvals: c.read<ApprovalRepository>(),
      )..load(),
      child: const _AnalyticsView(),
    );
  }
}

class _AnalyticsView extends StatefulWidget {
  const _AnalyticsView();

  @override
  State<_AnalyticsView> createState() => _AnalyticsViewState();
}

class _AnalyticsViewState extends State<_AnalyticsView> {
  AnalyticsProvider get _a => context.read<AnalyticsProvider>();

  // ───────────────────────── Actions ─────────────────────────

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.adminDashboard);
    }
  }

  void _report(ReportMetric m) => context.push(RouteNames.adminReport(m.name));

  Future<void> _range(ReportRange range) async {
    if (range != ReportRange.custom) return _a.setRange(range);
    final p = DateUtilsX.nowPkt(_a.now);
    final today = DateTime(p.year, p.month, p.day);
    final s = DateUtilsX.toPkt(_a.period.start);
    final e = DateUtilsX.toPkt(_a.period.lastDay);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: DateTime(s.year, s.month, s.day),
        end: DateTime(e.year, e.month, e.day),
      ),
      helpText: 'Analytics dates (max ${ReportLogic.maxDays} days)',
      saveText: 'Apply',
    );
    if (picked == null || !mounted) return;
    if (picked.duration.inDays >= ReportLogic.maxDays) {
      context.showToast(
        'Showing the last ${ReportLogic.maxDays} days of that range',
        type: ToastType.info,
      );
    }
    await _a.setRange(ReportRange.custom, from: picked.start, to: picked.end);
  }

  Future<void> _export() async {
    try {
      await _a.export();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _reported() async {
    final future = _a.reportedQuestions();
    await AppBottomSheet.show<void>(
      context,
      title: 'Reported questions',
      child: FutureBuilder<List<ReportedQuestion>>(
        future: future,
        builder: (ctx, snap) {
          if (snap.hasError) {
            final e = snap.error;
            return ErrorState(
              message: e is AppException ? e.message : 'Could not load.',
            );
          }
          final list = snap.data;
          if (list == null) {
            return const ShimmerList(
              itemCount: 3,
              layout: ShimmerLayout.card,
              padding: EdgeInsets.zero,
              shrinkWrap: true,
            );
          }
          if (list.isEmpty) {
            return const EmptyState(
              compact: true,
              icon: Icons.verified_user_outlined,
              title: 'All clear',
              message: 'No question has 3 or more reports.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Questions with ${AnalyticsRepository.reportFlag}+ reports, '
                'most reported first. Open one to hide, delete or reply.',
                style: AppTextStyles.caption.copyWith(
                  color: ctx.palette.textSecondary,
                ),
              ),
              AppSpacing.v12,
              for (final (i, q) in list.indexed) ...[
                if (i > 0) AppSpacing.v8,
                ReportedTile(
                  item: q,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    context.push(RouteNames.adminQa(q.eventId));
                  },
                ).staggered(i),
              ],
            ],
          );
        },
      ),
    );
  }

  // ───────────────────────── Sections ─────────────────────────

  List<Widget> _kpis(AnalyticsOverview d, {bool compact = false}) {
    final rating = d.events.rating;
    return [
      AnalyticsKpi(
        label: 'Total Users',
        icon: Icons.groups_rounded,
        color: AppColors.roleSuperAdmin,
        value: d.users,
        formatter: Formatters.number,
        trend: d.usersTrend,
        note: d.versus,
        onTap: () => _report(ReportMetric.users),
        compact: compact,
      ),
      AnalyticsKpi(
        label: 'Total Events',
        icon: Icons.event_available_rounded,
        color: AppColors.success,
        value: d.events.count,
        formatter: Formatters.number,
        trend: d.eventsTrend,
        note: d.versus,
        onTap: () => _report(ReportMetric.events),
        compact: compact,
      ),
      AnalyticsKpi(
        label: 'Total Revenue',
        icon: Icons.currency_rupee_rounded,
        color: AppColors.warning,
        value: d.revenue.total,
        formatter: Formatters.currencyCompact,
        trend: d.revenueTrend,
        note: d.versus,
        onTap: () => _report(ReportMetric.revenue),
        compact: compact,
      ),
      AnalyticsKpi(
        label: 'Avg Rating',
        icon: Icons.star_rounded,
        color: AppColors.info,
        text: rating == null ? '—' : '${ReportLogic.rating(rating)} ★',
        note: d.events.ratingCount == 0
            ? 'No ratings yet'
            : '${Formatters.number(d.events.ratingCount)} ratings',
        onTap: () => _report(ReportMetric.attendance),
        compact: compact,
      ),
    ];
  }

  Widget _link(ReportMetric m) =>
      TextButton(onPressed: () => _report(m), child: const Text('Details'));

  Widget _growth(AnalyticsOverview d) => ReportCard(
    title: 'User Growth',
    icon: Icons.show_chart_rounded,
    trailing: _link(ReportMetric.users),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LegendDot(label: 'Users', color: AppColors.primary),
        AppSpacing.v8,
        ReportLineChart(
          values: [for (final g in d.growth) g.$2.toDouble()],
          labels: [for (final g in d.growth) g.$1],
          mark: d.growth.length - 1,
          height: 190,
          tooltip: (i) =>
              '${d.growth[i].$1}: ${Formatters.number(d.growth[i].$2)} users',
        ),
      ],
    ),
  );

  Widget _departments(AnalyticsOverview d) => ReportCard(
    title: 'Events by Department',
    icon: Icons.account_tree_outlined,
    trailing: _link(ReportMetric.events),
    child: DepartmentBars(rows: d.departments),
  );

  Widget _live(AnalyticsProvider a) => ReportCard(
    title: 'Live Events Now',
    icon: Icons.sensors_rounded,
    trailing: const LivePill(),
    child: LiveNowList(
      live: a.live,
      onOpen: (l) =>
          context.push(RouteNames.adminReview(l.event.id), extra: l.event),
    ),
  );

  Widget _pending(AnalyticsProvider a) => ReportCard(
    title: 'Pending Items',
    icon: Icons.pending_actions_rounded,
    child: Column(
      children: [
        PendingTile(
          icon: Icons.fact_check_outlined,
          color: AppColors.primary,
          title: 'Approvals',
          subtitle: 'New events & change requests',
          count: a.approvalsPending,
          onTap: () => context.go(RouteNames.adminApprovals),
        ),
        Divider(height: 1, color: context.palette.border),
        PendingTile(
          icon: Icons.currency_exchange_rounded,
          color: AppColors.accent,
          title: 'Refunds',
          subtitle: 'Processed today',
          count: a.refundsToday,
          onTap: () => _report(ReportMetric.revenue),
        ),
        Divider(height: 1, color: context.palette.border),
        PendingTile(
          icon: Icons.outlined_flag_rounded,
          color: AppColors.error,
          title: 'Reports',
          subtitle: 'Flagged Q&A questions',
          count: a.reported,
          onTap: _reported,
        ),
      ],
    ),
  );

  Widget _pair(Widget a, Widget b, int from) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: a.staggered(from)),
        AppSpacing.h16,
        Expanded(child: b.staggered(from + 1)),
      ],
    ),
  );

  Widget _content(AnalyticsProvider a, AnalyticsOverview d, bool wide) {
    if (wide) {
      final k = _kpis(d);
      return Column(
        key: ValueKey(d.period.key),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, w) in k.indexed) ...[
                  if (i > 0) AppSpacing.h16,
                  Expanded(child: w.staggered(i)),
                ],
              ],
            ),
          ),
          AppSpacing.v20,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _growth(d).staggered(4)),
              AppSpacing.h16,
              Expanded(child: _departments(d).staggered(5)),
            ],
          ),
          AppSpacing.v20,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _live(a).staggered(6)),
              AppSpacing.h16,
              Expanded(child: _pending(a).staggered(7)),
            ],
          ),
        ],
      );
    }
    return Column(
      key: ValueKey(d.period.key),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < 300) {
              return Column(
                children: [
                  for (final (i, w) in _kpis(d).indexed) ...[
                    if (i > 0) AppSpacing.v12,
                    w.staggered(i),
                  ],
                ],
              );
            }
            final k = _kpis(d, compact: true);
            return Column(
              children: [
                _pair(k[0], k[1], 0),
                AppSpacing.v12,
                _pair(k[2], k[3], 2),
              ],
            );
          },
        ),
        AppSpacing.v16,
        _growth(d).staggered(4),
        AppSpacing.v16,
        _departments(d).staggered(5),
        AppSpacing.v16,
        _live(a).staggered(6),
        AppSpacing.v16,
        _pending(a).staggered(7),
      ],
    );
  }

  Widget? _state(AnalyticsProvider a) {
    if (a.loading && a.data == null) {
      return Column(
        children: [
          const SkeletonBox(height: 96, radius: AppRadius.lg),
          AppSpacing.v12,
          const SkeletonBox(height: 96, radius: AppRadius.lg),
          AppSpacing.v12,
          const ShimmerList(
            itemCount: 2,
            layout: ShimmerLayout.card,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
          ),
        ],
      );
    }
    if (a.error case final e? when a.data == null) {
      return ErrorState(message: e.message, onRetry: a.refresh);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AnalyticsProvider>();
    final d = a.data;
    final state = _state(a);
    final range = RangeButton(period: a.period, onSelected: _range);
    final export = CleanIconButton(
      icon: Icons.ios_share_rounded,
      tooltip: 'Export PDF',
      onPressed: d == null || a.exporting ? null : _export,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900 || WebFrameScope.active(context);
        final body = RefreshIndicator(
          onRefresh: a.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: wide
                ? const EdgeInsets.all(AppSpacing.xxl)
                : const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.sm,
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
                      if (!wide) ...[
                        Align(alignment: Alignment.centerLeft, child: range),
                        AppSpacing.v16,
                      ],
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: state != null || d == null
                            ? KeyedSubtree(
                                key: const ValueKey('state'),
                                child: state ?? const SizedBox.shrink(),
                              )
                            : _content(a, d, wide),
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
              title: 'Analytics',
              subtitle: 'University-wide • ${a.period.label}',
              onBack: _back,
              actions: [range, AppSpacing.h8, export, AppSpacing.h8],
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
                    main: 'Analytics',
                    soft: 'Hub',
                    subtitle: 'University-wide • ${a.period.label}',
                    actions: [export],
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
