import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// "Clean" design kit (M10 onward): white space, one accent (Indigo),
/// soft shadows, pill shapes, big two-tone headlines.

/// Big headline: dark first part + soft grey second part.
/// e.g. "Saved Events." + "Never miss one."
class TwoToneTitle extends StatelessWidget {
  const TwoToneTitle({
    super.key,
    required this.main,
    required this.soft,
    this.size = 28,
  });

  final String main;
  final String soft;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.h1.copyWith(
      fontSize: size,
      height: 1.15,
      letterSpacing: -0.6,
      fontWeight: FontWeight.w800,
    );
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$main ',
              style: style.copyWith(color: p.textPrimary),
            ),
            TextSpan(
              text: soft,
              style: style.copyWith(color: p.textHint),
            ),
          ],
        ),
      ),
    );
  }
}

/// Soft card shadow of the clean style (none in dark mode).
List<BoxShadow> cleanShadow(BuildContext context, {bool raised = false}) =>
    Theme.of(context).brightness == Brightness.dark
    ? const []
    : [
        BoxShadow(
          color: const Color(
            0xFF1E1B4B,
          ).withValues(alpha: raised ? 0.12 : 0.06),
          blurRadius: raised ? 32 : 24,
          offset: Offset(0, raised ? 14 : 8),
        ),
      ];

/// White rounded card (radius 24) with a soft shadow. On web it lifts on
/// hover; on touch it shrinks a little while pressed.
class CleanCard extends StatefulWidget {
  const CleanCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.sm + 2),
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  static const BorderRadius radius = BorderRadius.all(Radius.circular(24));

  @override
  State<CleanCard> createState() => _CleanCardState();
}

class _CleanCardState extends State<CleanCard> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final d = AppMotion.of(context, AppMotion.fast);
    final tap = widget.onTap;
    return Semantics(
      button: tap != null,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: tap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: tap == null ? null : (_) => setState(() => _down = true),
          onTapUp: tap == null ? null : (_) => setState(() => _down = false),
          onTapCancel: tap == null ? null : () => setState(() => _down = false),
          onTap: tap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  tap();
                },
          child: AnimatedScale(
            scale: _down ? 0.98 : 1,
            duration: d,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.normal),
              curve: AppMotion.enter,
              transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
              padding: widget.padding,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: CleanCard.radius,
                border: dark ? Border.all(color: p.border) : null,
                boxShadow: cleanShadow(context, raised: _hover),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// One option of a [PillChipBar].
class PillChoice<T> {
  const PillChoice(this.value, this.label, {this.count});
  final T value;
  final String label;

  /// Small number after the label (hidden when null or 0).
  final int? count;
}

/// Row of pill filters. Selected = Indigo with a soft glow, others =
/// light grey. Scrolls sideways when it does not fit.
class PillChipBar<T> extends StatelessWidget {
  const PillChipBar({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
  });

  final List<PillChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (i, c) in choices.indexed) ...[
            if (i > 0) AppSpacing.h8,
            _Pill<T>(
              choice: c,
              active: c.value == selected,
              onTap: () => onSelected(c.value),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill<T> extends StatelessWidget {
  const _Pill({
    required this.choice,
    required this.active,
    required this.onTap,
  });

  final PillChoice<T> choice;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final fg = active ? Colors.white : p.textSecondary;
    final n = choice.count ?? 0;
    return Semantics(
      button: true,
      selected: active,
      label: choice.label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: active ? 1.0 : 0.96,
        duration: d,
        curve: AppMotion.bounce,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: d,
              curve: AppMotion.enter,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: active ? AppColors.primary : p.surfaceVariant,
                borderRadius: BorderRadius.circular(999),
                boxShadow: active ? _accentGlow : const [],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: d,
                    style: AppTextStyles.label.copyWith(
                      color: fg,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    ),
                    child: Text(choice.label),
                  ),
                  if (n > 0) ...[
                    const SizedBox(width: 6),
                    AnimatedContainer(
                      duration: d,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? Colors.white.withValues(alpha: 0.22)
                            : p.surface,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$n',
                        style: AppTextStyles.micro.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indigo glow under selected / filled pills.
final List<BoxShadow> _accentGlow = [
  BoxShadow(
    color: AppColors.primary.withValues(alpha: 0.28),
    blurRadius: 14,
    offset: const Offset(0, 6),
  ),
];

/// Small rounded label, e.g. "Rs. 500" or "Reminder set for …".
class SoftPill extends StatelessWidget {
  const SoftPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.background,
  });

  final String label;
  final Color color;
  final IconData? icon;

  /// Defaults to [color] at 12 %.
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.micro.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum PillButtonStyle { filled, soft }

/// Pill-shaped button (filled Indigo, or soft tinted).
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = PillButtonStyle.filled,
    this.color = AppColors.primary,
    this.height = 40,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final PillButtonStyle style;
  final Color color;
  final double height;

  /// Full width (e.g. the main button of a page).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final off = onPressed == null;
    final filled = style == PillButtonStyle.filled;
    final bg = off
        ? p.surfaceVariant
        : filled
        ? color
        : color.withValues(alpha: 0.12);
    final fg = off
        ? p.textHint
        : filled
        ? Colors.white
        : color;
    final btn = AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      height: height,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        boxShadow: filled && !off ? _accentGlow : const [],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                },
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 0.45),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: !off,
      label: label,
      excludeSemantics: true,
      child: btn,
    );
  }
}

/// Round light-grey icon button (headers).
class CleanIconButton extends StatelessWidget {
  const CleanIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.surfaceVariant,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, size: 21, color: p.textPrimary),
          ),
        ),
      ),
    );
  }
}

/// Rounded box with a dashed border (empty states, drop zones).
class DashedBox extends StatelessWidget {
  const DashedBox({
    super.key,
    required this.child,
    this.color,
    this.radius = 24,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
  });

  final Widget child;
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashPainter(
        color: color ?? AppColors.primary.withValues(alpha: 0.35),
        radius: radius,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rr = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(0.7);
    for (final m in (Path()..addRRect(rr)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.radius != radius;
}
