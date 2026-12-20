import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/volunteer_models.dart';
import '../../volunteers/logic/volunteer_logic.dart';
import '../logic/duty_logic.dart';

/// Colour of a duty phase (chips, date tiles).
Color dutyPhaseColor(DutyPhase p) => switch (p) {
  DutyPhase.active => AppColors.info,
  DutyPhase.upcoming => AppColors.warning,
  DutyPhase.completed => AppColors.success,
};

/// "ACTIVE" / "UPCOMING" / "COMPLETED".
class DutyPhaseChip extends StatelessWidget {
  const DutyPhaseChip({super.key, required this.phase});

  final DutyPhase phase;

  @override
  Widget build(BuildContext context) {
    final c = dutyPhaseColor(phase);
    final filled = phase == DutyPhase.active;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? c : c.withValues(alpha: 0.14),
        borderRadius: AppRadius.brSm,
      ),
      child: Text(
        phase.label.toUpperCase(),
        style: AppTextStyles.micro.copyWith(
          color: filled ? Colors.white : c,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Ticks every second from [since] (`02:34:15`). Survives restarts
/// because it is computed from the stored check-in time.
class LiveDutyTimer extends StatefulWidget {
  const LiveDutyTimer({super.key, required this.since, required this.style});

  final DateTime since;
  final TextStyle style;

  @override
  State<LiveDutyTimer> createState() => _LiveDutyTimerState();
}

class _LiveDutyTimerState extends State<LiveDutyTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = DutyLogic.liveTimer(DateTime.now().difference(widget.since));
    return Semantics(
      label: 'On duty for $text',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: widget.style.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Soft pill on the gradient card.
class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: AppRadius.brPill,
      border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
    ),
    child: child,
  );
}

/// Gradient "YOU'RE ON DUTY" card: event + gate, GPS chip, live timer,
/// check-in time and Check Out.
class ActiveDutyCard extends StatelessWidget {
  const ActiveDutyCard({
    super.key,
    required this.log,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.onCheckOut,
  });

  final DutyLog log;
  final String title;
  final String subtitle;
  final bool busy;
  final VoidCallback onCheckOut;

  Widget _status() => _GlassPill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF4ADE80),
                shape: BoxShape.circle,
              ),
            )
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .fade(begin: 1, end: 0.35, duration: 900.ms),
        AppSpacing.h8,
        Text(
          'YOU’RE ON DUTY',
          style: AppTextStyles.micro.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ],
    ),
  );

  Widget _gps() {
    final ok = log.locationVerified;
    final line2 = ok
        ? 'GPS · Accurate'
        : switch (log.distanceMeters) {
            final m? => '${Formatters.distance(m.toDouble())} away',
            null => 'No GPS fix',
          };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? Icons.verified_user_outlined : Icons.wrong_location_outlined,
          color: ok ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A),
          size: 22,
        ),
        AppSpacing.h8,
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ok ? 'Location Verified' : 'Not Verified',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.micro.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                line2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.micro.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final white70 = Colors.white.withValues(alpha: 0.78);
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: CleanCard.radius,
        boxShadow: AppShadows.primaryGlow,
      ),
      child: ClipRRect(
        borderRadius: CleanCard.radius,
        child: Stack(
          children: [
            Positioned(
              right: -40,
              top: -50,
              child: _Bubble(size: 170, alpha: 0.10),
            ),
            Positioned(
              left: -30,
              bottom: -60,
              child: _Bubble(size: 150, alpha: 0.07),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    children: [_status(), _gps()],
                  ),
                  AppSpacing.v16,
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Icon(
                          Icons.confirmation_number_outlined,
                          color: Colors.white,
                        ),
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.h3.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            AppSpacing.v4,
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: white70,
                                ),
                                AppSpacing.h4,
                                Expanded(
                                  child: Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.caption.copyWith(
                                      color: white70,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.lg,
                    ),
                    child: Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  Text(
                    'LIVE TIMER',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.micro.copyWith(
                      color: white70,
                      letterSpacing: 1.4,
                    ),
                  ),
                  AppSpacing.v4,
                  LiveDutyTimer(
                    since: log.checkInAt,
                    style: AppTextStyles.display.copyWith(
                      color: Colors.white,
                      fontSize: 52,
                      height: 1.1,
                    ),
                  ),
                  AppSpacing.v8,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.schedule_rounded, size: 16, color: white70),
                      AppSpacing.h4,
                      Flexible(
                        child: Text(
                          'Checked in at ${Formatters.time(log.checkInAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.v20,
                  _WhiteButton(
                    label: 'Check Out',
                    icon: Icons.logout_rounded,
                    busy: busy,
                    onPressed: onCheckOut,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: alpha),
    ),
  );
}

/// White button on the gradient card.
class _WhiteButton extends StatelessWidget {
  const _WhiteButton({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Material(
      color: Colors.white,
      borderRadius: AppRadius.brMd,
      child: InkWell(
        onTap: busy ? null : onPressed,
        borderRadius: AppRadius.brMd,
        child: SizedBox(
          height: 54,
          child: Center(
            child: AnimatedSwitcher(
              duration: AppMotion.fast,
              child: busy
                  ? const SizedBox(
                      key: ValueKey('busy'),
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: AppColors.primary,
                      ),
                    )
                  : Row(
                      key: const ValueKey('idle'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: AppColors.primary),
                        AppSpacing.h8,
                        Text(
                          label,
                          style: AppTextStyles.button.copyWith(
                            color: AppColors.primary,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Off duty: the next assignment + Check In (or why it's closed).
class IdleDutyCard extends StatelessWidget {
  const IdleDutyCard({
    super.key,
    required this.assignment,
    required this.reason,
    required this.busy,
    required this.onCheckIn,
  });

  final VolunteerAssignment? assignment;

  /// Why Check In is off (null = it's on).
  final String? reason;
  final bool busy;
  final VoidCallback? onCheckIn;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assignment;
    if (a == null) {
      return const CleanCard(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: EmptyState(
          compact: true,
          icon: Icons.event_available_outlined,
          title: 'No duty assigned',
          message:
              'When an organizer adds you to an event team, you can '
              'check in here.',
        ),
      );
    }
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: p.surfaceVariant,
                  borderRadius: AppRadius.brPill,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: p.textHint),
                    AppSpacing.h8,
                    Text(
                      'NOT ON DUTY',
                      style: AppTextStyles.micro.copyWith(
                        color: p.textSecondary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Icon(Icons.timer_off_outlined, color: p.textHint),
            ],
          ),
          AppSpacing.v16,
          Text(
            'Next duty',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v4,
          Text(
            a.eventTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.h3.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          _IconLine(
            icon: Icons.calendar_today_outlined,
            text:
                '${Formatters.dateWithDay(a.eventStartAt)} · '
                '${Formatters.timeRange(a.eventStartAt, a.eventEndAt)}',
          ),
          AppSpacing.v4,
          _IconLine(
            icon: Icons.location_on_outlined,
            text: a.venueName.isEmpty ? a.gate : '${a.gate} – ${a.venueName}',
          ),
          AppSpacing.v20,
          AppButton(
            label: 'Check In',
            icon: Icons.login_rounded,
            color: AppColors.accent,
            isLoading: busy,
            onPressed: onCheckIn,
          ),
          if (reason case final why?) ...[
            AppSpacing.v8,
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: p.textHint),
                AppSpacing.h4,
                Flexible(
                  child: Text(
                    why,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 15, color: p.textSecondary),
        AppSpacing.h8,
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// Calendar-style date block (month + day) tinted by phase.
class _DateTile extends StatelessWidget {
  const _DateTile({required this.date, required this.color});

  final DateTime date;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    height: 64,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0.06)],
      ),
      borderRadius: AppRadius.brMd,
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          Formatters.monthShort(date).toUpperCase(),
          style: AppTextStyles.micro.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          Formatters.dayNumber(date),
          style: AppTextStyles.h3.copyWith(color: color, height: 1.1),
        ),
      ],
    ),
  );
}

/// One assignment row: date tile, phase chip, title, time, gate and
/// Check In (or "On duty") + chevron.
class DutyAssignmentTile extends StatelessWidget {
  const DutyAssignmentTile({
    super.key,
    required this.assignment,
    required this.phase,
    required this.onDutyHere,
    required this.busy,
    required this.onTap,
    this.onCheckIn,
  });

  final VolunteerAssignment assignment;
  final DutyPhase phase;

  /// I'm checked in at this event right now.
  final bool onDutyHere;
  final bool busy;
  final VoidCallback onTap;

  /// Null = Check In off (window closed / on duty elsewhere).
  final VoidCallback? onCheckIn;

  Widget? _action({required bool compact}) {
    if (onDutyHere) {
      return const SoftPill(
        label: 'On duty',
        color: AppColors.success,
        icon: Icons.timer_outlined,
      );
    }
    if (phase == DutyPhase.completed) return null;
    return busy
        ? const SizedBox(
            width: 40,
            height: 40,
            child: Padding(
              padding: EdgeInsets.all(10),
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          )
        : PillButton(
            label: 'Check In',
            color: AppColors.accent,
            height: compact ? 32 : 40,
            onPressed: onCheckIn,
          );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assignment;
    Widget info(Widget? headerAction) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            DutyPhaseChip(phase: phase),
            if (headerAction != null) ...[
              AppSpacing.h8,
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(fit: BoxFit.scaleDown, child: headerAction),
                ),
              ),
            ],
          ],
        ),
        AppSpacing.v4,
        Text(
          a.eventTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.title.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v4,
        _IconLine(
          icon: Icons.calendar_today_outlined,
          text:
              '${Formatters.shortDate(a.eventStartAt)} · '
              '${Formatters.timeRange(a.eventStartAt, a.eventEndAt)}',
        ),
        const SizedBox(height: 2),
        _IconLine(
          icon: Icons.location_on_outlined,
          text: a.venueName.isEmpty ? a.gate : '${a.gate} – ${a.venueName}',
        ),
      ],
    );
    return CleanCard(
      onTap: onTap,
      semanticLabel: '${a.eventTitle}, ${phase.label}',
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, c) {
          // Phones: the button sits next to the phase chip, so the
          // date line keeps its full width.
          final compact = c.maxWidth < 420;
          final action = _action(compact: compact);
          return Row(
            children: [
              _DateTile(date: a.eventStartAt, color: dutyPhaseColor(phase)),
              AppSpacing.h12,
              Expanded(child: info(compact ? action : null)),
              if (!compact && action != null) ...[AppSpacing.h8, action],
              AppSpacing.h4,
              Icon(Icons.chevron_right_rounded, color: p.textHint),
            ],
          );
        },
      ),
    );
  }
}

/// Today's Summary: hours worked, scans, events today.
class DutySummaryCard extends StatelessWidget {
  const DutySummaryCard({
    super.key,
    required this.date,
    required this.minutes,
    required this.scans,
    required this.events,
  });

  final DateTime date;
  final int minutes;
  final int scans;
  final int events;

  Widget _stat(
    BuildContext context,
    IconData icon,
    Color color,
    String label,
    Widget value,
  ) {
    final p = context.palette;
    return Column(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        AppSpacing.v8,
        Text(
          label,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v4,
        value,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    TextStyle big(Color c) => AppTextStyles.h2.copyWith(color: c);
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Today’s Summary',
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
              ),
              const Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: AppColors.primary,
              ),
              AppSpacing.h4,
              Text(
                Formatters.date(date),
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          AppSpacing.v16,
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _stat(
                    context,
                    Icons.schedule_rounded,
                    AppColors.info,
                    'Total Hours Worked',
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        VolunteerLogic.hoursLabel(minutes),
                        style: big(AppColors.info),
                      ),
                    ),
                  ),
                ),
                VerticalDivider(width: AppSpacing.lg, color: p.border),
                Expanded(
                  child: _stat(
                    context,
                    Icons.qr_code_scanner_rounded,
                    AppColors.success,
                    'Scans Completed',
                    AnimatedCount(value: scans, style: big(AppColors.success)),
                  ),
                ),
                VerticalDivider(width: AppSpacing.lg, color: p.border),
                Expanded(
                  child: _stat(
                    context,
                    Icons.event_note_outlined,
                    AppColors.accent,
                    'Events Today',
                    AnimatedCount(value: events, style: big(AppColors.accent)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "All times are recorded securely" footer.
class DutySecureNote extends StatelessWidget {
  const DutySecureNote({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.shield_outlined, size: 15, color: p.textHint),
        AppSpacing.h4,
        Flexible(
          child: Text(
            'All times are recorded securely with server time.',
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: p.textHint),
          ),
        ),
      ],
    );
  }
}
