import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/app_motion.dart';

/// Wraps any widget with a subtle press-scale (0.96) + light haptic.
/// Used inside [AppButton], event cards, stat cards, etc.
class AppPressable extends StatefulWidget {
  const AppPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.haptic = true,
    this.enabled = true,
    this.borderRadius,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  final bool enabled;

  /// When set, an ink ripple clipped to this radius is drawn on tap.
  final BorderRadius? borderRadius;
  final String? semanticLabel;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _pressed = false;

  bool get _active =>
      widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _set(bool v) {
    if (!_active || _pressed == v) return;
    setState(() => _pressed = v);
  }

  void _handleTap() {
    if (widget.haptic) HapticFeedback.lightImpact();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    Widget child = widget.child;
    if (widget.borderRadius != null && _active) {
      child = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: widget.borderRadius,
          onTap: widget.onTap == null ? null : _handleTap,
          onLongPress: widget.onLongPress,
          onHighlightChanged: _set,
          child: child,
        ),
      );
    } else if (_active) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap == null ? null : _handleTap,
        onLongPress: widget.onLongPress,
        child: child,
      );
    }
    return Semantics(
      button: _active,
      label: widget.semanticLabel,
      child: AnimatedScale(
        scale: _pressed && !reduced ? widget.scale : 1,
        duration: AppMotion.fast,
        curve: AppMotion.enter,
        child: child,
      ),
    );
  }
}
