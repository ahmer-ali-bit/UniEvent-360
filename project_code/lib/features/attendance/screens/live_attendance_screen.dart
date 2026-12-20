import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../data/repositories/volunteer_repository.dart';
import '../../../providers/attendance_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../scanner/widgets/scanner_widgets.dart';
import '../logic/attendance_logic.dart';
import '../widgets/attendance_widgets.dart';

/// M17 — Live Attendance (`/v/attendance` tab).
class LiveAttendanceScreen extends StatelessWidget {
  const LiveAttendanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => AttendanceProvider(
        auth: c.read<AuthProvider>(),
        volunteers: c.read<VolunteerRepository?>(),
        repo: c.read<AttendanceRepository?>(),
      )..start(),
      child: const _AttendanceView(),
    );
  }
}

class _AttendanceView extends StatefulWidget {
  const _AttendanceView();

  @override
  State<_AttendanceView> createState() => _AttendanceViewState();
}

class _AttendanceViewState extends State<_AttendanceView> {
  late final AppLifecycleListener _life;
  bool _onScreen = true;
  bool _syncQueued = false;

  AttendanceProvider get _a => context.read<AttendanceProvider>();

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onStateChange: (_) => _sync());
  }

  /// Hidden tab / covered page = muted tickers → pause the listeners.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onScreen = TickerMode.valuesOf(context).enabled;
    // Not during build: the provider notifies its listeners.
    if (_syncQueued) return;
    _syncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncQueued = false;
      if (mounted) _sync();
    });
  }

  void _sync() {
    final state = WidgetsBinding.instance.lifecycleState;
    final resumed = state == null || state == AppLifecycleState.resumed;
    _a.setVisible(_onScreen && resumed);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _pickEvent(bool wide) async {
    final a = _a;
    final picked = await showAttendanceEventPicker(
      context,
      wide: wide,
      assignments: a.assignments,
      selected: a.selected,
      now: a.now,
    );
    if (picked != null && mounted) a.select(picked);
  }

  Future<void> _loadMore() async {
    try {
      await _a.loadMore();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  void _details(ScanModel s, bool wide) =>
      showScanDetails(context, wide: wide, scan: s);

  // ───────────────────────── Pieces ─────────────────────────

  Widget? _state(AttendanceProvider a) {
    if (!a.isAvailable) {
      return const EmptyState(
        icon: Icons.groups_outlined,
        title: 'Attendance unavailable',
        message: 'Sign in with a real volunteer account.',
      );
    }
    if (a.error case final err?) {
      return ErrorState(message: err.message, onRetry: a.refresh);
    }
    if (a.loading) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (a.selected == null) {
      return const EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'No event assigned',
        message:
            'When an organizer adds you to an event team, its live '
            'attendance shows here.',
      );
    }
    return null;
  }

  Widget _badge(AttendanceProvider a) => switch (a.phase) {
    final p? => LiveBadge(phase: p, listening: a.listening),
    null => const SizedBox.shrink(),
  };

  Widget? _note(AttendanceProvider a) => switch (a.selected) {
    final s? => switch (AttendanceLogic.note(s, a.now)) {
      final m? => InfoBanner(
        message: m,
        icon: a.phase == AttendancePhase.ended
            ? Icons.flag_outlined
            : Icons.schedule_rounded,
      ),
      null => null,
    },
    null => null,
  };

  Widget _event(AttendanceProvider a, bool wide) => AttendanceEventCard(
    assignment: a.selected!,
    onTap: a.assignments.length > 1 ? () => _pickEvent(wide) : null,
  );

  Widget _gates(AttendanceProvider a) => GateBreakdownCard(
    rows: a.gates,
    selected: a.gateFilter,
    onTap: a.filterGate,
  );

  Widget _feed(AttendanceProvider a, {required bool wide}) => RecentScansCard(
    scans: a.scans,
    isNew: a.isNew,
    loading: a.feedLoading,
    listening: a.listening,
    gateFilter: a.gateFilter,
    onClearFilter: () => a.filterGate(null),
    hasMore: a.hasMore,
    loadingMore: a.loadingMore,
    onLoadMore: _loadMore,
    onTap: (s) => _details(s, wide),
    wide: wide,
  );

  // ───────────────────────── Layouts ─────────────────────────

  /// Centered title (design); left-aligned on small phones so the
  /// LIVE badge never squeezes it.
  Widget _phoneHeader(AttendanceProvider a) {
    final p = context.palette;
    final title = Text(
      'Live Attendance',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
    );
    if (MediaQuery.sizeOf(context).width < 360) {
      return SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: Align(alignment: Alignment.centerLeft, child: title),
            ),
            AppSpacing.h8,
            _badge(a),
          ],
        ),
      );
    }
    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 92),
            child: title,
          ),
          Align(alignment: Alignment.centerRight, child: _badge(a)),
        ],
      ),
    );
  }

  Widget _phone(AttendanceProvider a) {
    final state = _state(a);
    final note = _note(a);
    return RefreshIndicator(
      onRefresh: a.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        children: [
          _phoneHeader(a),
          AppSpacing.v12,
          if (state != null)
            state
          else ...[
            _event(a, false).staggered(0),
            AppSpacing.v12,
            MyGateCard(assignment: a.selected!).staggered(1),
            if (note != null) ...[AppSpacing.v12, note],
            AppSpacing.v16,
            AttendanceRingCard(summary: a.summary).staggered(2),
            AppSpacing.v16,
            _gates(a).staggered(3),
            AppSpacing.v16,
            _feed(a, wide: false).staggered(4),
          ],
        ],
      ),
    );
  }

  Widget _web(AttendanceProvider a, double width) {
    final p = context.palette;
    final state = _state(a);
    final note = _note(a);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const TwoToneTitle(main: 'Live', soft: 'Attendance'),
                        AppSpacing.v4,
                        Text(
                          'Entries, gates and scans of your event — '
                          'updated as they happen.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.h12,
                  Tooltip(
                    message: 'Reload',
                    child: IconButton(
                      onPressed: a.loading ? null : a.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ),
                  AppSpacing.h8,
                  _badge(a),
                ],
              ),
              AppSpacing.v24,
              if (state != null)
                state
              else ...[
                Row(
                  children: [
                    Expanded(child: _event(a, true).staggered(0)),
                    AppSpacing.h16,
                    Expanded(
                      child: MyGateCard(assignment: a.selected!).staggered(1),
                    ),
                  ],
                ),
                if (note != null) ...[AppSpacing.v16, note],
                AppSpacing.v24,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: AttendanceRingCard(
                        summary: a.summary,
                      ).staggered(2),
                    ),
                    AppSpacing.h24,
                    Expanded(flex: 5, child: _gates(a).staggered(3)),
                  ],
                ),
                AppSpacing.v24,
                _feed(a, wide: width >= 760).staggered(4),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AttendanceProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide ? _web(a, c.maxWidth) : _phone(a),
          ),
        );
      },
    );
  }
}
