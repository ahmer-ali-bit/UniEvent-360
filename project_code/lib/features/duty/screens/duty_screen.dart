import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/volunteer_models.dart';
import '../../../data/repositories/duty_repository.dart';
import '../../../data/repositories/volunteer_repository.dart';
import '../../../data/services/location_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/duty_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../../volunteers/logic/volunteer_logic.dart';
import '../logic/duty_logic.dart';
import '../widgets/duty_widgets.dart';

/// M16 — Duty Management (`/v/duty` tab).
class DutyScreen extends StatelessWidget {
  const DutyScreen({super.key, this.location = const LocationService()});

  final LocationService location;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => DutyProvider(
        auth: c.read<AuthProvider>(),
        volunteers: c.read<VolunteerRepository?>(),
        duty: c.read<DutyRepository?>(),
        location: location,
      )..start(),
      child: const _DutyView(),
    );
  }
}

class _DutyView extends StatefulWidget {
  const _DutyView();

  @override
  State<_DutyView> createState() => _DutyViewState();
}

class _DutyViewState extends State<_DutyView> {
  DutyProvider get _d => context.read<DutyProvider>();

  void _toast(String msg, [ToastType type = ToastType.success]) {
    if (mounted) context.showToast(msg, type: type);
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<bool> _confirmAway(DutyFix fix) async {
    if (!mounted) return false;
    return AppDialog.confirm(
      context,
      title: fix.meters == null
          ? 'Location not available'
          : 'Away from the venue?',
      message: DutyLogic.awayMessage(fix),
      confirmLabel: 'Check In',
      icon: Icons.wrong_location_outlined,
      color: AppColors.warning,
    );
  }

  Future<void> _checkIn(VolunteerAssignment a) async {
    try {
      final log = await _d.checkIn(a, confirmAway: _confirmAway);
      if (log == null) return;
      _toast(
        log.locationVerified
            ? 'Checked in at ${log.gate} · Location verified'
            : 'Checked in at ${log.gate} · Location not verified',
        log.locationVerified ? ToastType.success : ToastType.warning,
      );
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  Future<void> _checkOut(DutyLog log) async {
    final d = _d;
    final mins = VolunteerLogic.sessionMinutes(log, d.now);
    final ok = await AppDialog.confirm(
      context,
      title: 'Check out now?',
      message:
          'You’ve been on duty for ${VolunteerLogic.hoursLabel(mins)} '
          'at ${log.gate}.',
      confirmLabel: 'Check Out',
      icon: Icons.logout_rounded,
    );
    if (!ok || !mounted) return;
    try {
      final done = await d.checkOut(log);
      _toast(
        'Checked out · '
        '${VolunteerLogic.hoursLabel(done.durationMinutes ?? 0)} on duty',
      );
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  void _open(VolunteerAssignment a) =>
      context.push(RouteNames.event(a.eventId));

  // ───────────────────────── Pieces ─────────────────────────

  Widget? _state(DutyProvider d) {
    if (!d.isAvailable) {
      return const EmptyState(
        icon: Icons.timer_outlined,
        title: 'Duty unavailable',
        message: 'Sign in with a real volunteer account.',
      );
    }
    if (d.error case final err?) {
      return ErrorState(message: err.message, onRetry: d.refresh);
    }
    if (d.loading) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    return null;
  }

  Widget _hero(DutyProvider d) {
    final open = d.open;
    final Widget card;
    if (open != null) {
      final a = d.openAssignment;
      final venue = a?.venueName ?? '';
      card = ActiveDutyCard(
        key: ValueKey('on-${open.id}'),
        log: open,
        title: a?.eventTitle ?? 'Event duty',
        subtitle: venue.isEmpty ? open.gate : '${open.gate} – $venue',
        busy: d.isBusy(open.id),
        onCheckOut: () => _checkOut(open),
      );
    } else {
      final next = d.next;
      final (ok, why) = next == null ? (false, null) : d.canCheckIn(next);
      card = IdleDutyCard(
        key: ValueKey('off-${next?.id}'),
        assignment: next,
        reason: why,
        busy: next != null && d.isBusy(next.id),
        onCheckIn: ok && next != null && !d.busy ? () => _checkIn(next) : null,
      );
    }
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.slow),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: card,
    );
  }

  Widget _assignments(DutyProvider d) {
    final p = context.palette;
    final open = d.open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'My Assignments',
                style: AppTextStyles.h3.copyWith(color: p.textPrimary),
              ),
            ),
            if (d.canExpand)
              TextButton.icon(
                onPressed: d.toggleExpanded,
                iconAlignment: IconAlignment.end,
                icon: AnimatedRotation(
                  turns: d.expanded ? 0.25 : 0,
                  duration: AppMotion.of(context, AppMotion.normal),
                  child: const Icon(Icons.chevron_right_rounded, size: 20),
                ),
                label: Text(d.expanded ? 'Show Less' : 'View All'),
              ),
          ],
        ),
        AppSpacing.v8,
        if (d.assignments.isEmpty)
          const CleanCard(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: EmptyState(
              compact: true,
              icon: Icons.assignment_outlined,
              title: 'No assignments yet',
              message: 'Your event duties and gates show here.',
            ),
          )
        else
          AnimatedSize(
            duration: AppMotion.of(context, AppMotion.normal),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                for (final (i, a) in d.visible.indexed) ...[
                  if (i > 0) AppSpacing.v12,
                  DutyAssignmentTile(
                    key: ValueKey(a.id),
                    assignment: a,
                    phase: d.phase(a),
                    onDutyHere: open?.eventId == a.eventId,
                    busy: d.isBusy(a.id),
                    onTap: () => _open(a),
                    onCheckIn: d.canCheckIn(a).$1 && !d.busy
                        ? () => _checkIn(a)
                        : null,
                  ).staggered(i),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _summary(DutyProvider d) => DutySummaryCard(
    date: d.now,
    minutes: d.minutesToday,
    scans: d.scansToday,
    events: d.eventsToday,
  );

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(DutyProvider d) {
    final p = context.palette;
    final state = _state(d);
    return RefreshIndicator(
      onRefresh: d.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        children: [
          Row(
            children: [
              const SizedBox(width: 48),
              Expanded(
                child: Text(
                  'Duty Management',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                ),
              ),
              const NotificationBellButton(),
            ],
          ),
          AppSpacing.v16,
          if (state != null)
            state
          else ...[
            _hero(d).staggered(0),
            AppSpacing.v24,
            _assignments(d),
            AppSpacing.v24,
            _summary(d).staggered(1),
            AppSpacing.v16,
            const DutySecureNote(),
          ],
        ],
      ),
    );
  }

  Widget _web(DutyProvider d) {
    final p = context.palette;
    final state = _state(d);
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
                        const TwoToneTitle(main: 'Duty', soft: 'Management'),
                        AppSpacing.v4,
                        Text(
                          'Check in at your gate, track your hours and '
                          'check out when you’re done.',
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
                      onPressed: d.loading ? null : d.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ),
                  SoftPill(
                    label: Formatters.dateWithDay(d.now),
                    color: AppColors.primary,
                    icon: Icons.calendar_today_outlined,
                  ),
                ],
              ),
              AppSpacing.v24,
              if (state != null)
                state
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _hero(d).staggered(0),
                          AppSpacing.v24,
                          _summary(d).staggered(1),
                          AppSpacing.v16,
                          const DutySecureNote(),
                        ],
                      ),
                    ),
                    AppSpacing.h24,
                    Expanded(child: _assignments(d)),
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
    final d = context.watch<DutyProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(d) : _phone(d)),
        );
      },
    );
  }
}
