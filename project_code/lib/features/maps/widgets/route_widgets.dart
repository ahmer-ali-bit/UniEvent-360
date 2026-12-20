import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/animations/app_pressable.dart';
import '../../../core/widgets/animations/staggered_item.dart';
import '../../../core/widgets/app_button.dart';
import '../logic/map_logic.dart';
import '../logic/route_logic.dart';

IconData travelModeIcon(TravelMode m) => switch (m) {
  TravelMode.car => Icons.directions_car_rounded,
  TravelMode.cycle => Icons.pedal_bike_rounded,
  TravelMode.walk => Icons.directions_walk_rounded,
};

IconData maneuverIcon(Maneuver m) => switch (m) {
  Maneuver.depart => Icons.navigation_rounded,
  Maneuver.straight => Icons.straight_rounded,
  Maneuver.slightLeft => Icons.turn_slight_left_rounded,
  Maneuver.left => Icons.turn_left_rounded,
  Maneuver.sharpLeft => Icons.turn_sharp_left_rounded,
  Maneuver.slightRight => Icons.turn_slight_right_rounded,
  Maneuver.right => Icons.turn_right_rounded,
  Maneuver.sharpRight => Icons.turn_sharp_right_rounded,
  Maneuver.uturn => Icons.u_turn_left_rounded,
  Maneuver.roundabout => Icons.roundabout_right_rounded,
  Maneuver.arrive => Icons.flag_rounded,
};

/// ✨ Route line on the map. A new route "draws" itself from you to the
/// venue; while navigating the part already driven turns grey.
class RouteLayer extends StatelessWidget {
  const RouteLayer({super.key, required this.plan, this.travelledM});

  final RoutePlan plan;

  /// Set while navigating.
  final double? travelledM;

  static const Color _passed = Color(0xCC94A3B8);

  Polyline<Object> _line(List<LatLng> pts, {bool passed = false}) {
    final walk = plan.mode == TravelMode.walk;
    return Polyline(
      points: pts,
      strokeWidth: walk ? 7 : 6,
      color: passed ? _passed : AppColors.primary,
      borderStrokeWidth: walk || passed ? 0 : 2.5,
      borderColor: Colors.white,
      pattern: walk
          ? const StrokePattern.dotted(spacingFactor: 1.8)
          : const StrokePattern.solid(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driven = travelledM;
    if (driven != null) {
      final (passed, ahead) = plan.splitAt(driven);
      return PolylineLayer(
        polylines: [
          if (passed.length > 1) _line(passed, passed: true),
          if (ahead.length > 1) _line(ahead),
        ],
      );
    }
    if (AppMotion.reduced(context)) {
      return PolylineLayer(polylines: [_line(plan.points)]);
    }
    return TweenAnimationBuilder<double>(
      key: ObjectKey(plan),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeInOutCubic,
      builder: (_, t, _) {
        final n = plan.points.length;
        final count = (n * t).ceil().clamp(2, n);
        return PolylineLayer(polylines: [_line(plan.points.sublist(0, count))]);
      },
    );
  }
}

/// ✨ Blue navigation arrow that smoothly turns with the road.
class NavArrow extends StatefulWidget {
  const NavArrow({super.key, required this.bearing});

  static const double size = 56;

  /// Degrees clockwise from north.
  final double bearing;

  @override
  State<NavArrow> createState() => _NavArrowState();
}

class _NavArrowState extends State<NavArrow> {
  late double _turns = widget.bearing / 360;

  @override
  void didUpdateWidget(NavArrow old) {
    super.didUpdateWidget(old);
    // Shortest way round (350° → 10° turns 20°, not 340°).
    final delta = (widget.bearing - old.bearing + 540) % 360 - 180;
    _turns += delta / 360;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: NavArrow.size,
      height: NavArrow.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.info.withValues(alpha: 0.16),
      ),
      alignment: Alignment.center,
      child: AnimatedRotation(
        turns: _turns,
        duration: AppMotion.of(context, const Duration(milliseconds: 400)),
        curve: Curves.easeOut,
        child: Container(
          width: 38,
          height: 38,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 8)],
          ),
          child: const Icon(
            Icons.navigation_rounded,
            color: AppColors.info,
            size: 26,
          ),
        ),
      ),
    );
  }
}

/// Car / Cycle / Walk pills with each mode's travel time.
class TravelModeSelector extends StatelessWidget {
  const TravelModeSelector({
    super.key,
    required this.selected,
    required this.estimateFor,
    required this.isRouting,
    required this.isAvailable,
    required this.onSelected,
  });

  final TravelMode selected;
  final TravelEstimate? Function(TravelMode) estimateFor;
  final bool Function(TravelMode) isRouting;
  final bool Function(TravelMode) isAvailable;
  final ValueChanged<TravelMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, m) in TravelMode.values.indexed) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(child: _pill(context, m)),
        ],
      ],
    );
  }

  Widget _pill(BuildContext context, TravelMode m) {
    final p = context.palette;
    final on = m == selected;
    final available = isAvailable(m);
    final fg = on ? Colors.white : p.textPrimary;
    final est = estimateFor(m);
    final Widget value = !available
        ? Text('Too far', key: const ValueKey('far'))
        : isRouting(m) && est == null
        ? SizedBox(
            key: const ValueKey('busy'),
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        : Text(
            est == null ? m.label : MapFormat.duration(est.duration),
            key: ValueKey(est?.duration),
          );
    return Tooltip(
      message: '${m.label}${available ? '' : ' — too far'}',
      child: AppPressable(
        onTap: available ? () => onSelected(m) : null,
        semanticLabel: m.label,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: BoxDecoration(
            color: on ? AppColors.primary : p.surfaceVariant,
            borderRadius: BorderRadius.circular(999),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Opacity(
            opacity: available ? 1 : 0.45,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(travelModeIcon(m), size: 20, color: fg),
                const SizedBox(width: 6),
                Flexible(
                  child: DefaultTextStyle.merge(
                    style: AppTextStyles.label.copyWith(color: fg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: AnimatedSwitcher(
                      duration: AppMotion.fast,
                      child: value,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Turn-by-turn list. [current] is highlighted, earlier steps fade.
class RouteStepsList extends StatelessWidget {
  const RouteStepsList({super.key, required this.steps, this.current});

  final List<RouteStep> steps;
  final int? current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in steps.indexed)
          AnimatedOpacity(
            duration: AppMotion.normal,
            opacity: current != null && i < current! ? 0.45 : 1,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.normal),
              margin: const EdgeInsets.only(bottom: 2),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: i == current ? p.primarySoft : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: i == current
                          ? AppColors.primary
                          : p.surfaceVariant,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      maneuverIcon(s.maneuver),
                      size: 20,
                      color: i == current ? Colors.white : AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.instruction,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: p.textPrimary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (s.distanceM > 0)
                          Text(
                            NavFormat.meters(s.distanceM),
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ).staggered(i),
      ],
    );
  }
}

/// ✨ Big indigo "In 350 m · Turn left onto …" card. Slides in a new
/// card at every maneuver.
class NavInstructionCard extends StatelessWidget {
  const NavInstructionCard({
    super.key,
    required this.index,
    required this.step,
    required this.toStepM,
    this.then,
  });

  /// Step number (animates the change).
  final int index;
  final RouteStep step;
  final double toStepM;
  final RouteStep? then;

  @override
  Widget build(BuildContext context) {
    const white70 = Color(0xB3FFFFFF);
    final next = then;
    final body = Column(
      key: ValueKey(index),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                maneuverIcon(step.maneuver),
                color: Colors.white,
                size: 36,
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    NavFormat.meters(toStepM),
                    style: AppTextStyles.h1.copyWith(color: Colors.white),
                    maxLines: 1,
                  ),
                  Text(
                    step.instruction,
                    style: AppTextStyles.title.copyWith(color: white70),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (next != null) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Then',
                  style: AppTextStyles.caption.copyWith(color: white70),
                ),
                const SizedBox(width: 6),
                Icon(
                  maneuverIcon(next.maneuver),
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    next.instruction,
                    style: AppTextStyles.caption.copyWith(color: Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.normal),
        switchInCurve: AppMotion.enter,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topLeft,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0.15, 0),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        ),
        child: body,
      ),
    );
  }
}

/// Bottom card while navigating: time left, distance, arrival, End.
class NavSummaryBar extends StatelessWidget {
  const NavSummaryBar({
    super.key,
    required this.remaining,
    required this.remainingM,
    required this.arrivalAt,
    required this.onEnd,
    this.onSteps,
  });

  final Duration remaining;
  final double remainingM;
  final DateTime arrivalAt;
  final VoidCallback onEnd;

  /// Phone only (web shows the list in the side panel).
  final VoidCallback? onSteps;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.elevated(Theme.of(context).brightness),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  MapFormat.duration(remaining),
                  style: AppTextStyles.h2.copyWith(color: AppColors.success),
                  maxLines: 1,
                ),
                Text(
                  '${NavFormat.meters(remainingM)} · '
                  'Arrive ${DateFormat.jm().format(arrivalAt)}',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (onSteps != null)
            IconButton.filled(
              tooltip: 'Steps',
              onPressed: onSteps,
              style: IconButton.styleFrom(
                backgroundColor: p.primarySoft,
                foregroundColor: context.isDark
                    ? const Color(0xFFA5B4FC)
                    : AppColors.primary,
              ),
              icon: const Icon(Icons.format_list_bulleted_rounded),
            ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton.icon(
            onPressed: onEnd,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            icon: const Icon(Icons.close_rounded, size: 20),
            label: const Text('End'),
          ),
        ],
      ),
    );
  }
}

/// ✨ "You have arrived" with a bouncy check.
class ArrivedCard extends StatelessWidget {
  const ArrivedCard({super.key, required this.venueName, required this.onDone});

  final String venueName;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const check = CircleAvatar(
      radius: 32,
      backgroundColor: AppColors.success,
      child: Icon(Icons.check_rounded, color: Colors.white, size: 38),
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.elevated(Theme.of(context).brightness),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (AppMotion.reduced(context))
            check
          else
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (_, s, child) => Transform.scale(scale: s, child: child),
              child: check,
            ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'You have arrived',
            style: AppTextStyles.h2.copyWith(color: p.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            venueName,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Done',
            icon: Icons.check_rounded,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}
