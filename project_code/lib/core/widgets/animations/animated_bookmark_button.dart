import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';

/// Bookmark / heart toggle with a bouncy scale animation.
class AnimatedBookmarkButton extends StatefulWidget {
  const AnimatedBookmarkButton({
    super.key,
    required this.isActive,
    required this.onChanged,
    this.size = 24,
    this.activeColor = AppColors.primary,
    this.inactiveColor,
    this.style = BookmarkStyle.bookmark,
    this.backgroundColor,
  });

  final bool isActive;
  final ValueChanged<bool>? onChanged;
  final double size;
  final Color activeColor;
  final Color? inactiveColor;
  final BookmarkStyle style;

  /// Optional circular background (e.g. on top of images).
  final Color? backgroundColor;

  @override
  State<AnimatedBookmarkButton> createState() => _AnimatedBookmarkButtonState();
}

enum BookmarkStyle { bookmark, heart }

class _AnimatedBookmarkButtonState extends State<AnimatedBookmarkButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.slow,
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1, end: 1.35), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.35, end: 0.9), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 0.9, end: 1), weight: 35),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));

  @override
  void didUpdateWidget(covariant AnimatedBookmarkButton old) {
    super.didUpdateWidget(old);
    if (!old.isActive && widget.isActive && !AppMotion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inactive =
        widget.inactiveColor ?? Theme.of(context).colorScheme.onSurfaceVariant;
    final isHeart = widget.style == BookmarkStyle.heart;
    final icon = widget.isActive
        ? (isHeart ? Icons.favorite_rounded : Icons.bookmark_rounded)
        : (isHeart
              ? Icons.favorite_border_rounded
              : Icons.bookmark_border_rounded);
    final color = widget.isActive
        ? (isHeart ? AppColors.error : widget.activeColor)
        : inactive;

    Widget btn = ScaleTransition(
      scale: _scale,
      child: AnimatedSwitcher(
        duration: AppMotion.fast,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
        child: Icon(
          icon,
          key: ValueKey(widget.isActive),
          color: color,
          size: widget.size,
        ),
      ),
    );
    if (widget.backgroundColor != null) {
      btn = DecoratedBox(
        decoration: BoxDecoration(
          color: widget.backgroundColor,
          shape: BoxShape.circle,
        ),
        child: Padding(padding: const EdgeInsets.all(6), child: btn),
      );
    }
    return Semantics(
      button: true,
      toggled: widget.isActive,
      label: isHeart ? 'Like' : 'Bookmark',
      child: InkResponse(
        radius: widget.size,
        onTap: widget.onChanged == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onChanged!(!widget.isActive);
              },
        child: Padding(padding: const EdgeInsets.all(4), child: btn),
      ),
    );
  }
}
