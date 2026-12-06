import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/report_models.dart';
import '../../../data/repositories/report_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_report_provider.dart';
import '../logic/report_logic.dart';
import '../widgets/report_widgets.dart';

/// M24 — one event's full report (`/o/event/:id/report`): bookings,
/// revenue, attendance, feedback, waitlist, volunteers, refunds + PDF.
class EventReportScreen extends StatelessWidget {
  const EventReportScreen({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => EventReportProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<ReportRepository?>(),
        eventId: eventId,
      )..load(),
      child: const _EventReportView(),
    );
  }
}

class _EventReportView extends StatefulWidget {
  const _EventReportView();

  @override
  State<_EventReportView> createState() => _EventReportViewState();
}

class _EventReportViewState extends State<_EventReportView> {
  EventReportProvider get _r => context.read<EventReportProvider>();

  // ───────────────────────── Actions ─────────────────────────

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.organizerReports);
    }
  }

  Future<void> _export() async {
    try {
      await _r.export();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Sections ─────────────────────────

  Widget _header(EventReport r, {required bool wide}) {
    final p = context.palette;
    final e = r.event;
    final size = wide ? 112.0 : 84.0;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 15, color: p.textSecondary),
          AppSpacing.h4,
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          AppNetworkImage(
            url: e.coverUrl,
            width: size,
            height: size,
            borderRadius: AppRadius.brMd,
            memCacheWidth: (size * 3).round(),
            errorIcon: Icons.event_rounded,
          ),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (wide ? AppTextStyles.h3 : AppTextStyles.title)
                      .copyWith(color: p.textPrimary),
                ),
                line(
                  Icons.calendar_today_rounded,
                  '${Formatters.date(e.startAt)} • '
                  '${Formatters.timeRange(e.startAt, e.endAt)}',
                ),
                if (e.venueName.isNotEmpty)
                  line(Icons.location_on_outlined, e.venueName),
                AppSpacing.v8,
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    SoftPill(
                      label: e.isFree ? 'Free' : 'Ticketed',
                      color: e.isFree ? AppColors.success : AppColors.primary,
                      icon: Icons.confirmation_number_outlined,
                    ),
                    StatusBadge(
                      status: e.effectiveStatusAt(r.at).value,
                      dense: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpis(EventReport r, {required bool wide}) {
    final rating = r.rating;
    final items = [
      ReportKpi(
        label: 'Revenue',
        icon: Icons.payments_rounded,
        color: AppColors.success,
        value: r.revenue,
        formatter: Formatters.currency,
      ),
      ReportKpi(
        label: 'Bookings',
        icon: Icons.confirmation_number_rounded,
        color: AppColors.primary,
        value: r.bookingsTotal,
        formatter: Formatters.number,
        note: '${r.seats} seats',
      ),
      ReportKpi(
        label: 'Attendance',
        icon: Icons.how_to_reg_rounded,
        color: AppColors.info,
        text: ReportLogic.percent(r.attendance),
        note: '${r.scanned} / ${r.seats}',
      ),
      ReportKpi(
        label: 'Rating',
        icon: Icons.star_rounded,
        color: AppColors.gold,
        text: rating == null ? '—' : '${ReportLogic.rating(rating)} ★',
        note: '${r.ratingCount} reviews',
      ),
    ];
    Widget row(List<Widget> kids, int from) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, k) in kids.indexed) ...[
            if (i > 0) AppSpacing.h12,
            Expanded(child: k.staggered(from + i)),
          ],
        ],
      ),
    );
    if (wide) return row(items, 1);
    return Column(
      children: [
        row(items.sublist(0, 2), 1),
        AppSpacing.v12,
        row(items.sublist(2), 3),
      ],
    );
  }

  Widget _bookings(EventReport r) => ReportCard(
    title: 'Bookings Breakdown',
    icon: Icons.donut_large_rounded,
    child: BreakdownDonut(
      centerValue: Formatters.number(r.bookingsTotal),
      centerLabel: 'Total',
      slices: [
        Slice('Online', r.online.count, AppColors.primary),
        Slice('Walk-in', r.walkIn.count, AppColors.accent),
        Slice('Cancelled', r.closedCount, AppColors.error),
      ],
    ),
  );

  Widget _revenue(EventReport r) {
    final p = context.palette;
    final max = r.tiers.fold<int>(
      0,
      (m, t) => t.money.net > m ? t.money.net : m,
    );
    final tiles = [
      MoneyTile(
        label: 'Live',
        amount: r.liveRevenue,
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.success,
        tag: 'Verified payments',
      ),
      MoneyTile(
        label: 'Sandbox',
        amount: r.sandboxRevenue,
        icon: Icons.science_outlined,
        color: AppColors.info,
        tag: 'Test mode',
      ),
      MoneyTile(
        label: 'Cash',
        amount: r.cashRevenue,
        icon: Icons.storefront_rounded,
        color: AppColors.accent,
        tag: 'Walk-in',
      ),
    ];
    return ReportCard(
      title: 'Revenue',
      icon: Icons.payments_outlined,
      trailing: Text(
        Formatters.currency(r.revenue),
        style: AppTextStyles.title.copyWith(color: AppColors.success),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'By ticket tier',
            style: AppTextStyles.label.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v8,
          if (r.tiers.isEmpty || r.revenue == 0 && max == 0)
            const ChartEmpty(
              message: 'No paid bookings yet',
              icon: Icons.bar_chart_rounded,
              height: 96,
            )
          else
            for (final t in r.tiers)
              BarRow(
                label: t.name,
                value: t.money.net,
                max: max,
                trailing: Formatters.currencyCompact(t.money.net),
              ),
          AppSpacing.v16,
          LayoutBuilder(
            builder: (context, c) => c.maxWidth < 280
                ? Column(
                    children: [
                      for (final (i, t) in tiles.indexed) ...[
                        if (i > 0) AppSpacing.v8,
                        SizedBox(width: double.infinity, child: t),
                      ],
                    ],
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, t) in tiles.indexed) ...[
                          if (i > 0) AppSpacing.h8,
                          Expanded(child: t),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _attendance(EventReport r) {
    final p = context.palette;
    final gates = r.gates;
    final gateMax = gates.isEmpty ? 0 : gates.first.$2;
    final hours = r.hours;
    final window = ReportLogic.window(hours);
    final peak = r.peakHour;
    return ReportCard(
      title: 'Attendance',
      icon: Icons.how_to_reg_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProgressRing(
                value: r.attendance ?? 0,
                size: 76,
                strokeWidth: 8,
                color: AppColors.info,
                center: Text(
                  ReportLogic.percent(r.attendance),
                  style: AppTextStyles.label.copyWith(color: p.textPrimary),
                ),
              ),
              AppSpacing.h16,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${Formatters.number(r.scanned)} / '
                      '${Formatters.number(r.seats)}',
                      style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      'Scanned / sold seats',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.v16,
          Text(
            'By gate',
            style: AppTextStyles.label.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v4,
          if (gates.isEmpty)
            const ChartEmpty(
              message: 'No gate scans yet',
              icon: Icons.door_front_door_outlined,
              height: 80,
            )
          else
            for (final (gate, n) in gates)
              BarRow(
                label: gate,
                value: n,
                max: gateMax,
                color: AppColors.info,
                trailing:
                    '$n (${ReportLogic.percent(ReportLogic.ratio(n, r.scanned))})',
              ),
          AppSpacing.v16,
          Row(
            children: [
              Expanded(
                child: Text(
                  'Peak entry time',
                  style: AppTextStyles.label.copyWith(color: p.textSecondary),
                ),
              ),
              if (peak != null)
                SoftPill(
                  label:
                      '${ReportLogic.hour(peak)} – ${ReportLogic.hour(peak + 1)}',
                  color: AppColors.primary,
                  icon: Icons.schedule_rounded,
                ),
            ],
          ),
          AppSpacing.v8,
          if (window == null)
            const ChartEmpty(
              message: 'Entry times appear after scanning starts',
              icon: Icons.schedule_rounded,
              height: 100,
            )
          else
            ReportLineChart(
              height: 140,
              compactAxis: false,
              values: [
                for (var h = window.$1; h <= window.$2; h++)
                  hours[h].toDouble(),
              ],
              labels: [
                for (var h = window.$1; h <= window.$2; h++)
                  ReportLogic.hour(h),
              ],
              mark: peak == null ? null : peak - window.$1,
              tooltip: (i) =>
                  '${ReportLogic.hour(window.$1 + i)}\n'
                  '${hours[window.$1 + i]} entries',
            ),
        ],
      ),
    );
  }

  Widget _feedback(EventReport r) {
    final rating = r.rating;
    final reviews = r.topReviews;
    return ReportCard(
      title: 'Feedback',
      icon: Icons.reviews_outlined,
      trailing: rating == null
          ? null
          : Text(
              '${ReportLogic.rating(rating)} ★  (${r.ratingCount})',
              style: AppTextStyles.title.copyWith(color: AppColors.gold),
            ),
      child: r.ratingCount == 0
          ? const ChartEmpty(
              message: 'No feedback yet',
              icon: Icons.star_outline_rounded,
              height: 100,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RatingBars(stars: r.stars),
                if (reviews.isNotEmpty) ...[
                  AppSpacing.v12,
                  for (final (i, f) in reviews.indexed) ...[
                    if (i > 0) AppSpacing.v8,
                    ReviewTile(feedback: f),
                  ],
                ],
              ],
            ),
    );
  }

  Widget _waitlist(EventReport r) => ReportCard(
    title: 'Waitlist',
    icon: Icons.hourglass_top_rounded,
    child: MiniStats(
      stats: [
        MiniStat(value: Formatters.number(r.waitJoined), label: 'Joined'),
        MiniStat(
          value: Formatters.number(r.waitConverted),
          label: 'Converted',
          color: AppColors.success,
        ),
        MiniStat(
          value: ReportLogic.percent(r.waitRate),
          label: 'Conversion',
          color: AppColors.primary,
        ),
      ],
    ),
  );

  Widget _volunteers(EventReport r) {
    final list = r.scanners;
    final max = list.isEmpty ? 0 : list.first.scanCount;
    return ReportCard(
      title: 'Volunteer Scans',
      icon: Icons.qr_code_scanner_rounded,
      trailing: list.isEmpty
          ? null
          : Text(
              '${r.volunteerScans} total',
              style: AppTextStyles.label.copyWith(color: AppColors.accent),
            ),
      child: list.isEmpty
          ? const ChartEmpty(
              message: 'No volunteer scans yet',
              icon: Icons.groups_outlined,
              height: 80,
            )
          : Column(
              children: [
                for (final a in list)
                  ScannerRow(
                    name: a.volunteerName,
                    gate: a.gate,
                    scans: a.scanCount,
                    max: max,
                  ),
              ],
            ),
    );
  }

  Widget _refunds(EventReport r) => ReportCard(
    title: 'Refunds',
    icon: Icons.currency_exchange_rounded,
    child: MiniStats(
      stats: [
        MiniStat(
          value: Formatters.number(r.refundCount),
          label: 'Refunded bookings',
        ),
        MiniStat(
          value: Formatters.currency(r.refundAmount),
          label: 'Amount returned',
          color: r.refundAmount > 0 ? AppColors.error : null,
        ),
      ],
    ),
  );

  Widget _exportCta(EventReportProvider p) => AppButton(
    label: 'Export Full Report (PDF)',
    icon: Icons.picture_as_pdf_outlined,
    isLoading: p.exporting,
    onPressed: _export,
  );

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(EventReportProvider p, EventReport r) => RefreshIndicator(
    onRefresh: p.refresh,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.huge,
      ),
      children: [
        _header(r, wide: false).staggered(0),
        AppSpacing.v12,
        _kpis(r, wide: false),
        for (final (i, s) in [
          _bookings(r),
          _revenue(r),
          _attendance(r),
          _feedback(r),
          _waitlist(r),
          _volunteers(r),
          _refunds(r),
        ].indexed) ...[AppSpacing.v16, s.staggered(5 + i)],
        AppSpacing.v24,
        _exportCta(p).staggered(12),
      ],
    ),
  );

  Widget _web(EventReportProvider p, EventReport r) {
    Widget column(List<Widget> kids, int from) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, k) in kids.indexed) ...[
          if (i > 0) AppSpacing.v20,
          k.staggered(from + i),
        ],
      ],
    );
    return RefreshIndicator(
      onRefresh: p.refresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _header(r, wide: true).staggered(0)),
                      AppSpacing.h24,
                      IntrinsicWidth(child: _exportCta(p)),
                    ],
                  ),
                  AppSpacing.v20,
                  _kpis(r, wide: true),
                  AppSpacing.v20,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: column([
                          _bookings(r),
                          _attendance(r),
                          _waitlist(r),
                        ], 5),
                      ),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(
                        child: column([
                          _revenue(r),
                          _feedback(r),
                          _volunteers(r),
                          _refunds(r),
                        ], 8),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _state(EventReportProvider p) {
    if (p.loading && p.report == null) {
      return Column(
        children: [
          const SkeletonBox(height: 110, radius: AppRadius.lg),
          AppSpacing.v12,
          const ShimmerList(
            itemCount: 3,
            layout: ShimmerLayout.card,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
          ),
        ],
      );
    }
    if (p.error case final e? when p.report == null) {
      if (p.blocked) {
        final mine = e.code == 'not-found';
        return EmptyState(
          icon: mine ? Icons.search_off_rounded : Icons.lock_outline_rounded,
          title: mine ? 'Event not found' : 'Not your event',
          message: mine
              ? 'This event was removed or the link is wrong.'
              : 'Only the organizer of this event can see its report.',
          actionLabel: 'Back to Reports',
          onAction: () => context.go(RouteNames.organizerReports),
        );
      }
      return ErrorState(message: e.message, onRetry: p.refresh);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventReportProvider>();
    final r = p.report;
    final state = _state(p);
    final export = CleanIconButton(
      icon: Icons.ios_share_rounded,
      tooltip: 'Export PDF',
      onPressed: r == null || p.exporting ? null : _export,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900 || WebFrameScope.active(context);
        final Widget body = state != null || r == null
            ? SingleChildScrollView(
                padding: AppSpacing.pageAll,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 900 : 560),
                    child: (state ?? const SizedBox.shrink()).fadeInUp(),
                  ),
                ),
              )
            : (wide ? _web(p, r) : _phone(p, r));
        if (wide) {
          return Scaffold(
            appBar: AppAppBar(
              title: r == null ? 'Event Report' : '${r.event.title} Report',
              onBack: _back,
              actions: [export],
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
                    main: 'Event',
                    soft: 'Report',
                    subtitle: r?.event.title,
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
