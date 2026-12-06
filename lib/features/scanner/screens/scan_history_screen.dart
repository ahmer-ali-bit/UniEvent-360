import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/scan_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/scan_history_provider.dart';
import '../logic/scan_logic.dart';
import '../widgets/scanner_widgets.dart';

/// M15 — Scan History (`/v/history`): my last 50 scans.
class ScanHistoryScreen extends StatelessWidget {
  const ScanHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => ScanHistoryProvider(
        auth: c.read<AuthProvider>(),
        scans: c.read<ScanRepository?>(),
      )..start(),
      child: const _HistoryView(),
    );
  }
}

class _HistoryView extends StatelessWidget {
  const _HistoryView();

  static Color _filterColor(ScanFilter f) => switch (f) {
    ScanFilter.all => AppColors.primary,
    ScanFilter.valid => AppColors.success,
    ScanFilter.rejected => AppColors.error,
  };

  Widget _filters(BuildContext context, ScanHistoryProvider h) {
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final (i, f) in ScanFilter.values.indexed) ...[
                  if (i > 0) AppSpacing.h8,
                  _FilterPill(
                    label: f.label,
                    color: _filterColor(f),
                    active: h.filter == f,
                    onTap: () => h.setFilter(f),
                  ),
                ],
              ],
            ),
          ),
        ),
        AppSpacing.h8,
        _RangeButton(value: h.range, onChanged: h.setRange),
      ],
    );
  }

  Widget _totals(BuildContext context, ScanHistoryProvider h) {
    final p = context.palette;
    final t = h.totals;
    Widget cell(String label, int value, Color color) => Expanded(
      child: Column(
        children: [
          AnimatedCount(
            value: value,
            style: AppTextStyles.h2.copyWith(color: color),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: color),
          ),
        ],
      ),
    );
    Widget line() =>
        SizedBox(height: 36, child: VerticalDivider(width: 1, color: p.border));
    return CleanCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        children: [
          cell('Total Scans', t.total, p.textPrimary),
          line(),
          cell('Valid Entries', t.valid, AppColors.success),
          line(),
          cell('Rejected', t.rejected, AppColors.error),
        ],
      ),
    );
  }

  List<Widget> _groups(BuildContext context, ScanHistoryProvider h, bool wide) {
    final p = context.palette;
    final groups = h.groups;
    if (groups.isEmpty) {
      return [
        AppSpacing.v24,
        EmptyState(
          compact: true,
          icon: Icons.qr_code_2_rounded,
          title: h.range == ScanRange.today ? 'No scans today' : 'No scans yet',
          message: h.filter == ScanFilter.all
              ? 'Scans you make at the gate show here.'
              : 'Nothing matches this filter.',
        ),
      ];
    }
    var n = 0;
    return [
      for (final g in groups) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Text(
            g.label,
            style: AppTextStyles.bodyMedium.copyWith(color: p.textSecondary),
          ),
        ),
        CleanCard(
          padding: const EdgeInsets.all(AppSpacing.xxs),
          child: Column(
            children: [
              for (final (i, s) in g.scans.indexed) ...[
                if (i > 0) Divider(height: 1, color: p.border),
                ScanTile(
                  key: ValueKey(s.id),
                  scan: s,
                  detailed: true,
                  onTap: () => showScanDetails(context, wide: wide, scan: s),
                ),
              ],
            ],
          ),
        ).staggered(n++),
      ],
    ];
  }

  Widget? _state(ScanHistoryProvider h) {
    if (!h.isAvailable) {
      return const EmptyState(
        icon: Icons.history_rounded,
        title: 'History unavailable',
        message: 'Sign in with a real volunteer account.',
      );
    }
    if (h.error case final err?) {
      return ErrorState(message: err.message, onRetry: h.refresh);
    }
    if (h.loading) {
      return const ShimmerList(
        itemCount: 5,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final h = context.watch<ScanHistoryProvider>();
    final online = context.select<ConnectivityProvider, bool>(
      (c) => c.isOnline,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final state = _state(h);
        final list = RefreshIndicator(
          onRefresh: h.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              wide ? AppSpacing.xxl : AppSpacing.page,
              wide ? AppSpacing.xxl : AppSpacing.xs,
              wide ? AppSpacing.xxl : AppSpacing.page,
              AppSpacing.xxl,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: ConnectionPill(online: online),
                      ),
                      AppSpacing.v12,
                      if (state != null)
                        state
                      else ...[
                        _filters(context, h),
                        AppSpacing.v16,
                        _totals(context, h).fadeInUp(),
                        ..._groups(context, h, wide),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
        return Scaffold(
          appBar: wide
              ? null
              : AppAppBar(
                  title: 'Scan History',
                  centerTitle: true,
                  actions: [
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: h.loading ? null : h.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
          body: SafeArea(top: false, child: list),
        );
      },
    );
  }
}

/// Coloured outline pill; filled when selected (like the design).
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.color,
    required this.active,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: active,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: active ? color : color.withValues(alpha: 0.08),
            borderRadius: AppRadius.brPill,
            border: Border.all(color: color.withValues(alpha: 0.6)),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: AppTextStyles.bodyMedium.copyWith(
              color: active ? Colors.white : color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// "📅 Today ▾" range picker.
class _RangeButton extends StatelessWidget {
  const _RangeButton({required this.value, required this.onChanged});

  final ScanRange value;
  final ValueChanged<ScanRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<ScanRange>(
      tooltip: 'Range',
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final r in ScanRange.values)
          CheckedPopupMenuItem(
            value: r,
            checked: r == value,
            child: Text(r.label),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: AppRadius.brPill,
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_month_outlined, size: 18, color: p.textPrimary),
            AppSpacing.h8,
            Text(
              value.label,
              style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          ],
        ),
      ),
    );
  }
}
