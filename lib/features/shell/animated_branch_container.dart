import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_motion.dart';

/// Shows the active tab of a role shell with a soft fade + slide, while
/// KEEPING every tab alive (scroll position, form text, etc. are preserved).
///
/// go_router's default `indexedStack` switches tabs instantly; this gives a
/// smoother feel. The widget tree of each tab never changes shape — only
/// opacity/offset animate — so no tab state is ever lost.
class AnimatedBranchContainer extends StatelessWidget {
  const AnimatedBranchContainer({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.of(context, AppMotion.normal);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          _Branch(
            active: i == currentIndex,
            duration: duration,
            child: children[i],
          ),
      ],
    );
  }
}

/// One tab. The fade/slide sit OUTSIDE [TickerMode], so the old tab can
/// finish fading out; only the tab's own content is paused while hidden.
class _Branch extends StatelessWidget {
  const _Branch({
    required this.active,
    required this.duration,
    required this.child,
  });

  final bool active;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !active,
      child: ExcludeSemantics(
        excluding: !active,
        child: AnimatedOpacity(
          opacity: active ? 1 : 0,
          duration: duration,
          curve: active ? AppMotion.enter : AppMotion.exit,
          child: AnimatedSlide(
            offset: active ? Offset.zero : const Offset(0, 0.015),
            duration: duration,
            curve: AppMotion.enter,
            child: TickerMode(
              enabled: active,
              child: FocusScope(canRequestFocus: active, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
