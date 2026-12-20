import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../theme/app_motion.dart';

/// Fades + slides a list/grid item up with a small delay based on [index].
///
/// Only the first [AppMotion.maxStaggerItems] items get a delay, and the
/// animation plays only once per widget instance (not on every scroll).
/// Use `myWidget.staggered(index)` for brevity.
class StaggeredItem extends StatelessWidget {
  const StaggeredItem({
    super.key,
    required this.index,
    required this.child,
    this.offsetY = 0.12,
    this.axis = Axis.vertical,
  });

  final int index;
  final Widget child;

  /// Slide distance as a fraction of the child's size.
  final double offsetY;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    final i = index.clamp(0, AppMotion.maxStaggerItems);
    final delay = AppMotion.stagger * i;
    final begin = axis == Axis.vertical
        ? Offset(0, offsetY)
        : Offset(offsetY, 0);
    return child
        .animate(delay: delay)
        .fadeIn(duration: AppMotion.normal, curve: AppMotion.enter)
        .slide(
          begin: begin,
          end: Offset.zero,
          duration: AppMotion.normal,
          curve: AppMotion.enter,
        );
  }
}

extension StaggeredX on Widget {
  /// Wraps this widget in a [StaggeredItem].
  Widget staggered(int index, {Axis axis = Axis.vertical}) =>
      StaggeredItem(index: index, axis: axis, child: this);

  /// Simple one-off entrance (fade + slight scale) for headers, cards, dialogs.
  Widget fadeInUp({Duration delay = Duration.zero}) =>
      _FadeInUp(delay: delay, child: this);
}

class _FadeInUp extends StatelessWidget {
  const _FadeInUp({required this.child, required this.delay});
  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return child
        .animate(delay: delay)
        .fadeIn(duration: AppMotion.normal, curve: AppMotion.enter)
        .moveY(
          begin: 16,
          end: 0,
          duration: AppMotion.normal,
          curve: AppMotion.enter,
        );
  }
}
