import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/role_tabs.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/system_analytics_models.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../data/repositories/analytics_repository.dart';
import '../../../data/repositories/stats_repository.dart';
import '../../../data/repositories/system_analytics_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/system_analytics_provider.dart';
import '../../audit/widgets/audit_widgets.dart' show AuditOptionTile;
import '../../reports/logic/report_logic.dart';
import '../../reports/widgets/report_widgets.dart';
import '../logic/system_analytics_logic.dart';
import '../widgets/system_analytics_widgets.dart';

/// M31 — System Analytics (`/system/analytics?tab=`) for Super Admin +
/// Admin: revenue, growth, users, events and Spark quota estimates.
class SystemAnalyticsScreen extends StatelessWidget {
  const SystemAnalyticsScreen({super.key, this.initialTab});

  /// `?tab=firebase` from the Overview "View details".
  final String? initialTab;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => SystemAnalyticsProvider(
        repo: c.read<SystemAnalyticsRepository?>(),
        analytics: c.read<AnalyticsRepository?>(),
        users: c.read<AdminUserRepository?>(),
        stats: c.read<StatsRepository>(),
        viewer: c.read<AuthProvider>().user?.uid ?? '',
        tab: SystemTab.fromName(initialTab),
      )..load(),
      child: const _SystemView(),
    );
  }
}

class _SystemView extends StatefulWidget {
  const _SystemView();

  @override
  State<_SystemView> createState() => _SystemViewState();
}

class _SystemViewState extends State<_SystemView> {
  static const _maxWidth = 1200.0;

  bool _bars = false;

  SystemAnalyticsProvider get _a => context.read<SystemAnalyticsProvider>();

  // ───────────────────────── Actions ─────────────────────────

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      final role = context.read<AuthProvider>().user?.role;
      context.go(RouteNames.homeFor(role ?? UserRole.superAdmin));
    }
  }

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
    final fmt = await AppBottomSheet.show<String>(
      context,
      title: 'Export analytics',
      child: Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuditOptionTile(
              label: 'PDF summary',
              subtitle: 'KPIs, 12 months, leaders and quota',
              icon: Icons.picture_as_pdf_outlined,
              color: AppColors.error,
              onTap: () => Navigator.of(ctx).pop('pdf'),
            ),
            AuditOptionTile(
              label: 'CSV (12 months)',
              subtitle: 'Opens in Excel / Sheets',
              icon: Icons.table_chart_outlined,
              color: AppColors.success,
              onTap: () => Navigator.of(ctx).pop('csv'),
            ),
          ],
        ),
      ),
    );
    if (fmt == null || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & const Size(1, 1);
    try {
      if (fmt == 'pdf') {
        await _a.exportPdf();
      } else {
        await _a.exportCsv(origin: origin);
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  void _allDepartments() {
    final a = _a;
    AppBottomSheet.show<void>(
      context,
      title: 'Users by department',
      child: ShareBars(
        rows: SystemLogic.allDepartments(a.departments),
        empty: 'No users yet.',
        labelWidth: 150,
      ),
    );
  }

  // ───────────────────────── Helpers ─────────────────────────

  /// KPI cards: 4 across on wide, 2 on phones, 1 below 300 px.
  Widget _kpis(List<Widget> cards) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth >= 760
          ? 4
          : c.maxWidth < 300
          ? 1
          : 2;
      final w = (c.maxWidth - AppSpacing.md * (cols - 1)) / cols;
      return Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.md,
        children: [
          for (final (i, k) in cards.indexed)
            SizedBox(width: w, child: k).staggered(i),
        ],
      );
    },
  );

  /// Side by side on wide screens, stacked on phones.
  Widget _pair(Widget a, Widget b, bool wide, [List<int> flex = const [1, 1]]) {
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [a, AppSpacing.v16, b],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: flex[0], child: a),
        AppSpacing.h16,
        Expanded(flex: flex[1], child: b),
      ],
    );
  }

  List<Widget> _spaced(List<Widget> items) => [
    for (final (i, w) in items.indexed) ...[
      if (i > 0) AppSpacing.v16,
      w.fadeInUp(delay: Duration(milliseconds: 40 * (i < 6 ? i : 6))),
    ],
  ];

  /// Real money, or test (sandbox) money while no real payment exists.
  bool _testOnly(List<MonthStats> m) =>
      m.every((x) => x.total == 0) && m.any((x) => x.sandbox > 0);

  int Function(MonthStats) _money(bool test) =>
      test ? (m) => m.sandbox : (m) => m.total;

  List<double> _series(int Function(MonthStats) pick) =>
      SystemLogic.tail([for (final m in _a.months) pick(m).toDouble()]);

  Widget _extras(SystemAnalyticsProvider a, Widget? Function() ready) {
    if (a.extrasError case final e?) {
      return ErrorState(message: e.message, onRetry: a.retryExtras);
    }
    final child = a.extrasLoading ? null : ready();
    return child ??
        const Column(
          children: [
            SkeletonBox(height: 220, radius: AppRadius.lg),
            AppSpacing.v16,
            SkeletonBox(height: 220, radius: AppRadius.lg),
          ],
        );
  }

  // ───────────────────────── Overview ─────────────────────────

  List<Widget> _overview(SystemAnalyticsProvider a, bool wide) {
    final o = a.overviewOrEmpty;
    final q = a.quotaOrEmpty;
    final test = _testOnly(a.months);
    final money = _money(test);
    final last = a.months.length < 2
        ? null
        : ReportLogic.trend(
            money(a.months.last),
            money(a.months[a.months.length - 2]),
          );
    final thisMonth = a.months.isEmpty ? 0 : money(a.months.last);
    final revenue = test ? o.revenue.sandbox : o.revenue.total;
    final departments = a.departmentRows;
    return _spaced([
      _kpis([
        SysKpiCard(
          label: 'Total Revenue',
          icon: Icons.payments_outlined,
          color: AppColors.success,
          value: revenue,
          formatter: (v) => Formatters.currency(v.round()),
          caption: test
              ? 'Sandbox (test) · ${a.period.label}'
              : 'Live + cash · ${a.period.label}',
          trend: test ? null : o.revenueTrend,
          note: test ? 'No real payments yet' : o.versus,
          spark: _series(money),
        ),
        SysKpiCard(
          label: 'Monthly Growth',
          icon: Icons.trending_up_rounded,
          color: AppColors.primary,
          text: last == null ? '—' : ReportLogic.trendLabel(last),
          caption: 'Revenue vs last month',
          note: '${Formatters.currencyCompact(thisMonth)} this month',
          spark: SystemLogic.tail(SystemLogic.growth(a.months, money)),
        ),
        SysKpiCard(
          label: 'Active Users',
          icon: Icons.bolt_rounded,
          color: AppColors.accent,
          value: a.activeDay,
          formatter: (v) => Formatters.number(v.round()),
          suffix: 'DAU',
          caption:
              '${SystemLogic.share(a.activeDay, a.totalUsers)} of '
              '${Formatters.compact(a.totalUsers)} users',
          note: 'Signed in in the last 24 h',
          spark: _series((m) => m.newUsers),
        ),
        SysKpiCard(
          label: 'Total Events',
          icon: Icons.event_available_outlined,
          color: AppColors.info,
          value: o.events.count,
          formatter: (v) => Formatters.number(v.round()),
          caption: 'Held · ${a.period.label}',
          trend: o.eventsTrend,
          note: o.versus,
          spark: _series((m) => m.bookings),
        ),
      ]),
      ReportCard(
        title: 'Monthly Revenue Trend',
        icon: Icons.show_chart_rounded,
        trailing: ChartModeToggle(
          bars: _bars,
          onChanged: (b) => setState(() => _bars = b),
        ),
        child: MonthlyTrendChart(
          months: a.months,
          bars: _bars,
          height: wide ? 280 : 220,
        ),
      ),
      _pair(
        ReportCard(
          title: 'Users by Department',
          icon: Icons.donut_large_rounded,
          trailing: TextButton(
            onPressed: a.departments.isEmpty ? null : _allDepartments,
            child: const Text('View all'),
          ),
          child: departments.isEmpty
              ? const ChartEmpty(
                  message: 'No users with a department yet.',
                  icon: Icons.donut_large_rounded,
                )
              : BreakdownDonut(
                  slices: sysSlices(departments, context),
                  centerValue: Formatters.compact(a.totalUsers),
                  centerLabel: 'Users',
                ),
        ),
        ReportCard(
          title: 'Events by Category',
          icon: Icons.category_outlined,
          child: ShareBars(
            rows: a.categories,
            empty: 'No events held in this period.',
          ),
        ),
        wide,
      ),
      ReportCard(
        title: 'Top Performers',
        icon: Icons.military_tech_outlined,
        child: TopPerformersView(
          top: a.top,
          wide: wide,
          onEvent: (e) => context.push(RouteNames.adminReview(e.event.id)),
        ),
      ),
      _quotaSummary(q, wide),
    ]);
  }

  Widget _quotaSummary(QuotaSnapshot q, bool wide) => ReportCard(
    title: 'Firebase Quota (Spark)',
    icon: Icons.local_fire_department_outlined,
    trailing: wide ? QuotaChip(level: q.level) : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: QuotaChip(level: q.level),
          ),
          AppSpacing.v12,
        ],
        _pair(
          WritesTrend(quota: q, height: 140),
          QuotaUsageList(quota: q),
          wide,
          const [3, 2],
        ),
        AppSpacing.v8,
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _a.setTab(SystemTab.firebase),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('View Firebase details'),
          ),
        ),
      ],
    ),
  );

  // ───────────────────────── Users ─────────────────────────

  List<Widget> _users(SystemAnalyticsProvider a, bool wide) {
    final m = a.months;
    final thisMonth = m.isEmpty ? 0 : m.last.newUsers;
    final prev = m.length < 2 ? 0 : m[m.length - 2].newUsers;
    return _spaced([
      _kpis([
        SysKpiCard(
          label: 'Total Users',
          icon: Icons.people_alt_outlined,
          color: AppColors.primary,
          value: a.totalUsers,
          formatter: (v) => Formatters.number(v.round()),
          caption: 'All accounts',
          note: 'Students, volunteers and staff',
          spark: _series((x) => x.newUsers),
        ),
        SysKpiCard(
          label: 'Active (24 h)',
          icon: Icons.bolt_rounded,
          color: AppColors.accent,
          value: a.activeDay,
          formatter: (v) => Formatters.number(v.round()),
          caption: '${SystemLogic.share(a.activeDay, a.totalUsers)} of users',
          note: 'Signed in today',
        ),
        SysKpiCard(
          label: 'Active (7 days)',
          icon: Icons.calendar_view_week_rounded,
          color: AppColors.info,
          value: a.activeWeek,
          formatter: (v) => Formatters.number(v.round()),
          caption: '${SystemLogic.share(a.activeWeek, a.totalUsers)} of users',
          note: 'Signed in this week',
        ),
        SysKpiCard(
          label: 'New This Month',
          icon: Icons.person_add_alt_1_outlined,
          color: AppColors.success,
          value: thisMonth,
          formatter: (v) => Formatters.number(v.round()),
          caption: 'Sign-ups',
          trend: ReportLogic.trend(thisMonth, prev),
          note: 'vs last month',
          spark: _series((x) => x.newUsers),
        ),
      ]),
      _pair(
        ReportCard(
          title: 'Users by Role',
          icon: Icons.donut_large_rounded,
          child: _extras(a, () {
            final roles = a.roles;
            if (roles == null) return null;
            final slices = [
              for (final r in UserRole.values)
                if ((roles[r] ?? 0) > 0)
                  Slice(r.label, roles[r]!, RoleTabs.colorOf(r)),
            ];
            return slices.isEmpty
                ? const ChartEmpty(message: 'No users yet.')
                : BreakdownDonut(
                    slices: slices,
                    centerValue: Formatters.compact(a.totalUsers),
                    centerLabel: 'Users',
                  );
          }),
        ),
        ReportCard(
          title: 'Registrations per Month',
          icon: Icons.how_to_reg_outlined,
          child: _monthLine(
            m,
            (x) => x.newUsers,
            'sign-ups',
            AppColors.primary,
            'No sign-ups in the last 12 months.',
          ),
        ),
        wide,
      ),
      _pair(
        ReportCard(
          title: 'Users by Department',
          icon: Icons.apartment_rounded,
          child: ShareBars(
            rows: SystemLogic.allDepartments(a.departments).take(10).toList(),
            empty: 'No users with a department yet.',
            labelWidth: 120,
          ),
        ),
        AttendeesPanel(users: a.top.attendees),
        wide,
        const [3, 2],
      ),
    ]);
  }

  Widget _monthLine(
    List<MonthStats> m,
    int Function(MonthStats) pick,
    String unit,
    Color color,
    String empty,
  ) {
    final values = [for (final x in m) pick(x)];
    if (values.every((v) => v == 0)) return ChartEmpty(message: empty);
    return ReportLineChart(
      values: [for (final v in values) v.toDouble()],
      labels: [for (final x in m) x.label.split(' ').first],
      color: color,
      height: 200,
      mark: values.length - 1,
      compactAxis: true,
      tooltip: (i) => '${m[i].label}: ${Formatters.number(values[i])} $unit',
    );
  }

  // ───────────────────────── Events ─────────────────────────

  List<Widget> _events(SystemAnalyticsProvider a, bool wide) {
    final o = a.overviewOrEmpty;
    final rating = o.events.rating;
    return _spaced([
      _kpis([
        SysKpiCard(
          label: 'Events Held',
          icon: Icons.event_available_outlined,
          color: AppColors.info,
          value: o.events.count,
          formatter: (v) => Formatters.number(v.round()),
          caption: a.period.label,
          trend: o.eventsTrend,
          note: o.versus,
        ),
        SysKpiCard(
          label: 'Bookings',
          icon: Icons.confirmation_number_outlined,
          color: AppColors.primary,
          value: o.events.bookings,
          formatter: (v) => Formatters.number(v.round()),
          caption: 'Seats booked',
          note: 'At held events',
          spark: _series((x) => x.bookings),
        ),
        SysKpiCard(
          label: 'Attendance',
          icon: Icons.qr_code_scanner_rounded,
          color: AppColors.success,
          text: ReportLogic.percent(o.events.attendance),
          caption: '${Formatters.number(o.events.scanned)} checked in',
          note: 'Scanned / booked',
          spark: _series((x) => x.scans),
        ),
        SysKpiCard(
          label: 'Avg. Rating',
          icon: Icons.star_outline_rounded,
          color: AppColors.warning,
          text: rating == null ? '—' : rating.toStringAsFixed(1),
          suffix: rating == null ? null : '/ 5',
          caption: '${Formatters.number(o.events.ratingCount)} reviews',
          note: 'Feedback of held events',
        ),
      ]),
      _pair(
        ReportCard(
          title: 'Events by Status',
          icon: Icons.fact_check_outlined,
          child: _extras(a, () {
            final s = a.statuses;
            if (s == null) return null;
            final list =
                [
                  for (final e in s.entries)
                    if (e.value > 0) e,
                ]..sort((x, y) {
                  final c = y.value.compareTo(x.value);
                  return c != 0 ? c : x.key.index.compareTo(y.key.index);
                });
            return ShareBars(
              rows: [for (final e in list) (e.key.label, e.value)],
              empty: 'No events yet.',
              colors: [for (final e in list) _statusColor(e.key)],
            );
          }),
        ),
        ReportCard(
          title: 'Events by Level',
          icon: Icons.account_tree_outlined,
          child: _extras(a, () {
            final l = a.levels;
            if (l == null) return null;
            return ShareBars(
              rows: SystemLogic.nonZero([
                for (final e in l.entries) (e.key.label, e.value),
              ]),
              empty: 'No events held in this period.',
              color: AppColors.info,
            );
          }),
        ),
        wide,
      ),
      _pair(
        ReportCard(
          title: 'Events by Category',
          icon: Icons.category_outlined,
          child: ShareBars(
            rows: a.categories,
            empty: 'No events held in this period.',
          ),
        ),
        ReportCard(
          title: 'Bookings per Month',
          icon: Icons.confirmation_number_outlined,
          child: _monthLine(
            a.months,
            (x) => x.bookings,
            'bookings',
            AppColors.info,
            'No bookings in the last 12 months.',
          ),
        ),
        wide,
      ),
      EventsPanel(
        events: a.top.events,
        onEvent: (e) => context.push(RouteNames.adminReview(e.event.id)),
      ),
    ]);
  }

  static Color _statusColor(EventStatus s) => switch (s) {
    EventStatus.approved || EventStatus.completed => AppColors.success,
    EventStatus.rejected || EventStatus.cancelled => AppColors.error,
    EventStatus.postponed => AppColors.info,
    EventStatus.pending => AppColors.warning,
    EventStatus.draft => AppColors.primary,
  };

  // ───────────────────────── Revenue ─────────────────────────

  List<Widget> _revenue(SystemAnalyticsProvider a, bool wide) {
    final r = a.overviewOrEmpty.revenue;
    final mix = [
      Slice('Live', r.live, MonthlyTrendChart.live),
      Slice('Cash', r.cash, MonthlyTrendChart.cash),
      Slice('Sandbox (test)', r.sandbox, MonthlyTrendChart.sandbox),
    ].where((s) => s.value > 0).toList();
    String rs(num v) => Formatters.currency(v.round());
    return _spaced([
      _kpis([
        SysKpiCard(
          label: 'Live (Online)',
          icon: Icons.account_balance_wallet_outlined,
          color: MonthlyTrendChart.live,
          value: r.live,
          formatter: rs,
          caption: a.period.label,
          trend: a.overviewOrEmpty.revenueTrend,
          note: a.overviewOrEmpty.versus,
          spark: _series((x) => x.live),
        ),
        SysKpiCard(
          label: 'Cash (Walk-in)',
          icon: Icons.payments_outlined,
          color: MonthlyTrendChart.cash,
          value: r.cash,
          formatter: rs,
          caption: a.period.label,
          note: 'Collected at the gate',
          spark: _series((x) => x.cash),
        ),
        SysKpiCard(
          label: 'Sandbox (Test)',
          icon: Icons.science_outlined,
          color: MonthlyTrendChart.sandbox,
          value: r.sandbox,
          formatter: rs,
          caption: 'Not real money',
          note: 'Test payments',
          spark: _series((x) => x.sandbox),
        ),
        SysKpiCard(
          label: 'Refunds',
          icon: Icons.undo_rounded,
          color: AppColors.error,
          value: r.refunds,
          formatter: rs,
          caption: a.period.label,
          note: '${Formatters.number(r.bookings)} bookings',
          spark: _series((x) => x.refunds),
        ),
      ]),
      ReportCard(
        title: 'Monthly Revenue',
        icon: Icons.show_chart_rounded,
        trailing: ChartModeToggle(
          bars: _bars,
          onChanged: (b) => setState(() => _bars = b),
        ),
        child: MonthlyTrendChart(
          months: a.months,
          bars: _bars,
          height: wide ? 280 : 220,
        ),
      ),
      _pair(
        ReportCard(
          title: 'Revenue Mix',
          icon: Icons.pie_chart_outline_rounded,
          child: mix.isEmpty
              ? const ChartEmpty(
                  message: 'No payments in this period.',
                  icon: Icons.pie_chart_outline_rounded,
                )
              : BreakdownDonut(
                  slices: mix,
                  centerValue: Formatters.currencyCompact(
                    r.total > 0 ? r.total : r.sandbox,
                  ),
                  centerLabel: r.total > 0 ? 'Revenue' : 'Test',
                ),
        ),
        ReportCard(
          title: 'All-time Totals',
          icon: Icons.savings_outlined,
          child: _extras(a, () {
            final g = a.global;
            if (g == null) return null;
            return LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 420 ? 2 : 1;
                final w = (c.maxWidth - AppSpacing.sm * (cols - 1)) / cols;
                final tiles = [
                  MoneyTile(
                    label: 'Live',
                    amount: g.revenueLive,
                    icon: Icons.account_balance_wallet_outlined,
                    color: MonthlyTrendChart.live,
                  ),
                  MoneyTile(
                    label: 'Cash',
                    amount: g.revenueCash,
                    icon: Icons.payments_outlined,
                    color: MonthlyTrendChart.cash,
                  ),
                  MoneyTile(
                    label: 'Sandbox',
                    amount: g.revenueSandbox,
                    icon: Icons.science_outlined,
                    color: MonthlyTrendChart.sandbox,
                    tag: 'Test',
                  ),
                  MoneyTile(
                    label: 'Refunds',
                    amount: g.refundsTotal,
                    icon: Icons.undo_rounded,
                    color: AppColors.error,
                  ),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final (i, t) in tiles.indexed)
                          SizedBox(width: w, child: t).staggered(i),
                      ],
                    ),
                    AppSpacing.v12,
                    Text(
                      '${Formatters.number(g.totalBookings)} bookings · '
                      '${Formatters.number(g.totalEvents)} events since launch',
                      style: AppTextStyles.caption.copyWith(
                        color: context.palette.textSecondary,
                      ),
                    ),
                  ],
                );
              },
            );
          }),
        ),
        wide,
      ),
      _pair(
        ReportCard(
          title: 'Refunds per Month',
          icon: Icons.undo_rounded,
          child: _monthLine(
            a.months,
            (x) => x.refunds,
            'refunded (Rs.)',
            AppColors.error,
            'No refunds in the last 12 months.',
          ),
        ),
        OrganizersPanel(organizers: a.top.organizers),
        wide,
      ),
    ]);
  }

  // ───────────────────────── Firebase ─────────────────────────

  List<Widget> _firebase(SystemAnalyticsProvider a, bool wide) {
    final q = a.quotaOrEmpty;
    return _spaced([
      QuotaStatusCard(quota: q),
      const InfoBanner(
        type: BannerType.info,
        title: 'Estimates, not live usage',
        message:
            'On the free Spark plan the app cannot read real Firebase '
            'usage. These numbers come from UniEvent\'s own counters. Open '
            'the Firebase Console for exact reads, writes and deletes.',
      ),
      ReportCard(
        title: 'Spark Plan Usage',
        icon: Icons.speed_rounded,
        child: QuotaUsageList(quota: q, full: true),
      ),
      _pair(
        ReportCard(
          title: 'Estimated Writes · 14 Days',
          icon: Icons.edit_note_rounded,
          child: WritesTrend(quota: q),
        ),
        ReportCard(
          title: 'Stored Data by Collection',
          icon: Icons.storage_rounded,
          child: StorageBreakdown(quota: q),
        ),
        wide,
      ),
      ReportCard(
        title: 'Documents per Collection',
        icon: Icons.table_rows_outlined,
        child: CollectionTable(quota: q),
      ),
      const CleanCard(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: EstimateNotes(),
      ),
      Align(
        alignment: wide ? Alignment.centerLeft : Alignment.center,
        child: AppButton.outline(
          label: 'Open Firebase Console',
          icon: Icons.open_in_new_rounded,
          fullWidth: !wide,
          onPressed: () => openFirebaseConsole(context),
        ),
      ),
    ]);
  }

  // ───────────────────────── Build ─────────────────────────

  Widget _loading() => const Column(
    children: [
      SkeletonBox(height: 140, radius: AppRadius.lg),
      AppSpacing.v16,
      SkeletonBox(height: 300, radius: AppRadius.lg),
      AppSpacing.v16,
      SkeletonBox(height: 240, radius: AppRadius.lg),
    ],
  );

  Widget _content(SystemAnalyticsProvider a, bool wide) {
    if (a.error case final e? when !a.ready) {
      return ErrorState(message: e.message, onRetry: a.refresh);
    }
    if (!a.ready) return _loading();
    final children = <Widget>[
      if (a.hasSectionErrors) _sectionBanner(a),
      ...switch (a.tab) {
        SystemTab.overview => _overview(a, wide),
        SystemTab.users => _users(a, wide),
        SystemTab.events => _events(a, wide),
        SystemTab.revenue => _revenue(a, wide),
        SystemTab.firebase => _firebase(a, wide),
      },
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  /// Names the Overview blocks that failed, with their real error code, so a
  /// half-loaded page explains itself (QA-B1: a blank page hid the cause).
  Widget _sectionBanner(SystemAnalyticsProvider a) {
    final p = context.palette;
    final entries = a.sectionErrors.entries.toList();
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppColors.warning,
              ),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  entries.length == 1
                      ? 'One section could not load'
                      : '${entries.length} sections could not load',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: a.refresh,
                child: const Text('Retry'),
              ),
            ],
          ),
          AppSpacing.v4,
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${e.key} · ${e.value.code} — ${e.value.message}',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _heading(SystemAnalyticsProvider a) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, Color(0xFF7C3AED)],
            ),
            borderRadius: AppRadius.brMd,
          ),
          child: const Icon(Icons.insights_rounded, color: Colors.white),
        ),
        AppSpacing.h16,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'System Analytics',
                style: AppTextStyles.h1.copyWith(color: p.textPrimary),
              ),
              AppSpacing.v4,
              Text(
                'Real-time insights and system performance overview',
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
        RangeButton(period: a.period, onSelected: _range),
        AppSpacing.h12,
        AppButton.outline(
          label: 'Export',
          icon: Icons.file_download_outlined,
          size: AppButtonSize.md,
          fullWidth: false,
          isLoading: a.exporting,
          onPressed: a.ready ? _export : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<SystemAnalyticsProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final tabs = SysTabBar(value: a.tab, onChanged: a.setTab);
        final content = AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.02),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: KeyedSubtree(
            key: ValueKey('${a.tab.name}-${a.ready}-${a.error != null}'),
            child: _content(a, wide),
          ),
        );
        Widget frame(List<Widget> children, EdgeInsets padding) =>
            RefreshIndicator(
              onRefresh: a.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: padding,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: wide ? _maxWidth : 640,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                ],
              ),
            );
        if (wide) {
          return Scaffold(
            body: frame([
              _heading(a).fadeInUp(),
              AppSpacing.v20,
              tabs,
              AppSpacing.v24,
              content,
            ], const EdgeInsets.all(AppSpacing.xxl)),
          );
        }
        return Scaffold(
          appBar: AppAppBar(
            title: 'System Analytics',
            subtitle: a.period.label,
            onBack: _back,
            actions: [
              CleanIconButton(
                icon: Icons.ios_share_rounded,
                tooltip: 'Export',
                onPressed: a.ready && !a.exporting ? _export : null,
              ),
              AppSpacing.h8,
            ],
          ),
          body: frame(
            [
              Align(
                alignment: Alignment.centerLeft,
                child: RangeButton(period: a.period, onSelected: _range),
              ),
              AppSpacing.v8,
              tabs,
              AppSpacing.v16,
              content,
            ],
            const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.xxxl,
            ),
          ),
        );
      },
    );
  }
}
