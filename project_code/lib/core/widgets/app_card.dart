import 'package:material_ui/material_ui.dart';

import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../utils/extensions.dart';
import 'animations/app_pressable.dart';

/// Clean white card (radius 20, soft shadow, no border in light mode).
/// Flat cards ([showShadow] false) and dark mode keep a hairline border.
/// Tappable if [onTap].
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.card,
    this.margin,
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = AppRadius.brLg,
    this.showShadow = true,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final BorderRadius radius;
  final bool showShadow;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final card = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.surface) : null,
        gradient: gradient,
        borderRadius: radius,
        border: gradient != null
            ? null
            : borderColor != null
            ? Border.all(color: borderColor!)
            : context.isDark || !showShadow
            ? Border.all(color: p.border)
            : null,
        boxShadow: showShadow
            ? AppShadows.card(Theme.of(context).brightness)
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (onTap == null) return card;
    return AppPressable(onTap: onTap, scale: 0.98, child: card);
  }
}
