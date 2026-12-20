import 'package:material_ui/material_ui.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/extensions.dart';
import 'gooey_loader.dart';

/// Swaps one piece of UI for another *inside the same box* while the box
/// smoothly grows/shrinks to the new height — e.g. a bottom sheet that goes
/// Form → "Processing…" → Success without closing.
///
/// Give every state's child a different `key` (e.g. `ValueKey('form')`),
/// that is how the switcher knows the content changed.
class MorphSwitcher extends StatelessWidget {
  const MorphSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 420),
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final Duration duration;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final d = AppMotion.of(context, duration);
    return AnimatedSize(
      duration: d,
      curve: AppMotion.emphasized,
      alignment: alignment,
      child: AnimatedSwitcher(
        duration: d,
        switchInCurve: AppMotion.enter,
        switchOutCurve: AppMotion.exit,
        // Old + new child share the same top edge while cross-fading.
        layoutBuilder: (current, previous) =>
            Stack(alignment: alignment, children: [...previous, ?current]),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.94, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Centered gooey loader + message, used as the "working…" state inside a
/// [MorphSwitcher] (payment sheet, booking, account creation).
class ProcessingView extends StatelessWidget {
  const ProcessingView({
    super.key,
    required this.message,
    this.subtitle,
    this.color,
  });

  final String message;
  final String? subtitle;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      label: message,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.huge,
          horizontal: AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GooeyLoader(size: 72, color: color),
            AppSpacing.v16,
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.title.copyWith(color: p.textPrimary),
            ),
            if (subtitle != null) ...[
              AppSpacing.v4,
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
