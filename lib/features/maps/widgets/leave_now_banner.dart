import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../logic/map_logic.dart';

/// FR040 — orange pill "Leave Now! Event in 1hr" when the user has a
/// ticket and the event starts within 3 hours. Before the leave time it
/// reads "Leave by 4:35 PM · Event in 2 hr". Updates itself every 30 s.
/// Shown on Venue Map (M04) and Event Details (M06).
class LeaveNowBanner extends StatefulWidget {
  const LeaveNowBanner({
    super.key,
    required this.startAt,
    this.travel,
    this.onClose,
    this.clock = DateTime.now,
  });

  final DateTime startAt;

  /// Live ETA (null = unknown → only the countdown).
  final Duration? travel;
  final VoidCallback? onClose;
  final DateTime Function() clock;

  @override
  State<LeaveNowBanner> createState() => _LeaveNowBannerState();
}

class _LeaveNowBannerState extends State<LeaveNowBanner> {
  late final Timer _timer = Timer.periodic(
    const Duration(seconds: 30),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    if (!LeaveNowLogic.inBannerWindow(now, widget.startAt)) {
      return const SizedBox.shrink();
    }
    final travel = widget.travel;
    final leaveAt = travel == null
        ? null
        : LeaveNowLogic.leaveAt(widget.startAt, travel);
    final urgent = leaveAt == null || !now.isBefore(leaveAt);
    final startsIn = MapFormat.startsIn(widget.startAt.difference(now));
    final text = urgent
        ? 'Leave Now! $startsIn'
        : 'Leave by ${DateFormat.jm().format(leaveAt)} · $startsIn';

    final dark = context.isDark;
    final fg = dark ? const Color(0xFFFDBA74) : const Color(0xFF9A3412);
    final pill = Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      decoration: BoxDecoration(
        color: dark
            ? AppColors.accent.withValues(alpha: 0.22)
            : const Color(0xFFFFF1DC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.schedule_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (widget.onClose != null)
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              color: fg,
              onPressed: widget.onClose,
              icon: const Icon(Icons.close_rounded),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );

    if (AppMotion.reduced(context)) return pill;
    final entered = pill
        .animate()
        .fadeIn(duration: AppMotion.normal)
        .slideY(begin: 0.6, end: 0, curve: AppMotion.enter);
    if (!urgent) return entered;
    // ✨ Gentle heartbeat while it's time to go.
    return entered
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .scaleXY(
          begin: 1,
          end: 1.04,
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeInOut,
        );
  }
}
