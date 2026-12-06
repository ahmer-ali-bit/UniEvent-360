import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/volunteer_models.dart';
import '../../../data/repositories/volunteer_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/volunteer_performance_provider.dart';
import '../widgets/volunteer_widgets.dart';

/// M21 — Volunteer Performance (`/o/volunteer/:assignmentId`).
/// Pops `true` when the volunteer was removed.
class VolunteerPerformanceScreen extends StatelessWidget {
  const VolunteerPerformanceScreen({
    super.key,
    required this.assignmentId,
    this.initial,
  });

  final String assignmentId;
  final VolunteerAssignment? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => VolunteerPerformanceProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<VolunteerRepository?>(),
        assignmentId: assignmentId,
        initial: initial,
      )..start(),
      child: const _PerformanceView(),
    );
  }
}

class _PerformanceView extends StatefulWidget {
  const _PerformanceView();

  @override
  State<_PerformanceView> createState() => _PerformanceViewState();
}

class _PerformanceViewState extends State<_PerformanceView> {
  VolunteerPerformanceProvider get _v =>
      context.read<VolunteerPerformanceProvider>();

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _message(bool wide) async {
    final a = _v.assignment;
    if (a == null) return;
    final text = await showMessageComposer(
      context,
      wide: wide,
      name: a.volunteerName,
    );
    if (text == null || !mounted) return;
    try {
      await _v.sendMessage(text);
      if (mounted) {
        context.showToast(
          'Message sent to ${a.volunteerName}',
          type: ToastType.success,
        );
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _remove() async {
    final v = _v;
    final a = v.assignment;
    if (a == null) return;
    final ok = await AppDialog.destructive(
      context,
      title: 'Remove Volunteer?',
      message:
          'Are you sure you want to remove ${a.volunteerName} from this '
          'event? This action cannot be undone.',
      confirmLabel: 'Yes, Remove',
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    var revert = false;
    if (await v.canRevert()) {
      if (!mounted) return;
      revert = await AppDialog.confirm(
        context,
        title: 'Also revert role to Student?',
        message:
            '${a.volunteerName} has no other volunteer duties. Make their '
            'account a Student account again?',
        confirmLabel: 'Make Student',
        cancelLabel: 'Keep Volunteer',
        icon: Icons.school_outlined,
      );
      if (!mounted) return;
    }
    try {
      await v.remove(backToStudent: revert);
      if (!mounted) return;
      context.showToast(
        '${a.volunteerName} removed from the event',
        type: ToastType.success,
      );
      Navigator.of(context).maybePop(true);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: AppTextStyles.title.copyWith(color: context.palette.textPrimary),
    ),
  );

  Widget _rings(VolunteerPerformanceProvider v) {
    final s = v.stats;
    final total = s.total == 0 ? 1 : s.total;
    final rings = [
      ScanRing(
        value: '${s.total}',
        ratio: s.total == 0 ? 0 : 1,
        label: 'Total\nScans',
        color: AppColors.success,
      ),
      ScanRing(
        value: '${s.valid}',
        ratio: s.valid / total,
        label: 'Valid\nEntries',
        color: AppColors.success,
      ),
      ScanRing(
        value: '${s.rejected}',
        ratio: s.rejected / total,
        label: 'Rejected\nEntries',
        color: AppColors.error,
      ),
      ScanRing(
        value: '${s.accuracy.toStringAsFixed(s.accuracy % 1 == 0 ? 0 : 1)}%',
        ratio: s.accuracy / 100,
        label: 'Accuracy\nRate',
        color: AppColors.info,
      ),
    ];
    return CleanCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.lg,
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final cols = c.maxWidth < 300 ? 2 : 4;
          final w = c.maxWidth / cols;
          return Wrap(
            runSpacing: AppSpacing.lg,
            children: [
              for (final (i, r) in rings.indexed)
                SizedBox(width: w, child: r.staggered(i)),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _log(VolunteerPerformanceProvider v) {
    final logs = v.logs;
    if (logs.isEmpty) {
      return [
        const EmptyState(
          compact: true,
          icon: Icons.schedule_outlined,
          title: 'No duty yet',
          message: 'Check-ins and check-outs show here once they start.',
        ),
      ];
    }
    return [
      for (final (i, l) in logs.indexed) ...[
        if (i > 0) AppSpacing.v8,
        DutyLogTile(key: ValueKey(l.id), log: l, now: v.now).staggered(i),
      ],
    ];
  }

  /// Phones label every other hour so the x-axis never overlaps.
  Widget _chart(VolunteerPerformanceProvider v, bool wide) => BarChartCard(
    title: 'Scan Activity (Today)',
    subtitle: v.stats.total == 0 ? 'No scans yet' : null,
    points: [
      for (final (i, b) in v.hourly.indexed)
        ChartPoint(
          wide || v.hourly.length <= 6 || i.isEven ? b.label : '',
          b.count.toDouble(),
        ),
    ],
    valueFormatter: (x) => x.round().toString(),
  );

  Widget _actions(VolunteerPerformanceProvider v, bool wide) {
    final change = v.canChange;
    final message = AppButton.outline(
      label: 'Send Message',
      size: AppButtonSize.md,
      icon: Icons.chat_bubble_outline_rounded,
      isLoading: v.sending,
      onPressed: change ? () => _message(wide) : null,
    );
    final remove = AppButton.outline(
      label: 'Remove from Event',
      size: AppButtonSize.md,
      color: AppColors.error,
      icon: Icons.delete_outline_rounded,
      isLoading: v.removing,
      onPressed: change ? _remove : null,
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 340
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [message, AppSpacing.v12, remove],
            )
          : Row(
              children: [
                Expanded(child: message),
                AppSpacing.h12,
                Expanded(child: remove),
              ],
            ),
    );
  }

  Widget? _state(VolunteerPerformanceProvider v) {
    if (!v.isAvailable) {
      return const EmptyState(
        icon: Icons.insights_outlined,
        title: 'Performance unavailable',
        message: 'Sign in with a real organizer account.',
      );
    }
    if (v.error case final err?) {
      return ErrorState(message: err.message, onRetry: v.refresh);
    }
    if (v.loading || v.assignment == null) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    return null;
  }

  Widget _hero(VolunteerPerformanceProvider v, VolunteerAssignment a) =>
      VolunteerHeroCard(
        assignment: a,
        onDuty: v.onDuty,
        photoUrl: v.volunteer?.photoUrl,
      );

  Widget _duty(VolunteerPerformanceProvider v) =>
      DutyStatusCard(open: v.openLog, minutesToday: v.minutesToday);

  Widget? _banner(VolunteerPerformanceProvider v) {
    final a = v.assignment;
    if (a != null && !a.isActive) {
      return const InfoBanner(
        message: 'This volunteer was removed from the event.',
      );
    }
    return switch (v.manage.$2) {
      final why? => InfoBanner(message: why),
      null => null,
    };
  }

  Widget _phone(VolunteerPerformanceProvider v, VolunteerAssignment a) {
    final banner = _banner(v);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.huge,
      ),
      children: [
        _hero(v, a).staggered(0),
        if (banner != null) ...[AppSpacing.v12, banner],
        AppSpacing.v12,
        _duty(v).staggered(1),
        AppSpacing.v12,
        _rings(v),
        AppSpacing.v20,
        _title('Duty Log'),
        ..._log(v),
        AppSpacing.v20,
        _chart(v, false).fadeInUp(),
        AppSpacing.v20,
        _actions(v, false),
      ],
    );
  }

  Widget _web(VolunteerPerformanceProvider v, VolunteerAssignment a) {
    final banner = _banner(v);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (banner != null) ...[banner, AppSpacing.v16],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _hero(v, a).staggered(0),
                        AppSpacing.v16,
                        _rings(v),
                        AppSpacing.v16,
                        _chart(v, true).staggered(2),
                      ],
                    ),
                  ),
                  AppSpacing.h24,
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _duty(v).staggered(1),
                        AppSpacing.v16,
                        _actions(v, true),
                        AppSpacing.v24,
                        _title('Duty Log'),
                        ..._log(v),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<VolunteerPerformanceProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final state = _state(v);
        final a = v.assignment;
        final Widget body = state != null || a == null
            ? SingleChildScrollView(
                padding: AppSpacing.pageAll,
                child: state ?? const SizedBox.shrink(),
              )
            : (wide ? _web(v, a) : _phone(v, a));
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide
                ? body
                : Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.md,
                          AppSpacing.page,
                          AppSpacing.sm,
                        ),
                        child: CleanHeader(
                          main: 'Volunteer',
                          soft: 'Performance',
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
