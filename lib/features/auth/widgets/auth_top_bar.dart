import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/extensions.dart';
import '../../shell/brand_mark.dart';

/// Where the user is inside a short auth journey ("Step 1 of 2").
class AuthStep {
  const AuthStep(this.current, this.total, this.label);
  final int current;
  final int total;
  final String label;
}

/// The floating top bar of every auth screen.
///
/// ```
///  [ ← ]        ( Step 1 of 2 · ▰▰▱ )        [ ☾ ]
/// ```
/// * **Left** – a soft "glass" back button (hover + press morph).
/// * **Centre** – a step capsule when the screen is part of a flow
///   (register → verify, forgot → link sent, Google → profile). Otherwise a
///   mini brand that slides in only after the user scrolls (collapsing title).
/// * **Right** – sun / moon theme switch that spins between icons.
///
/// The bar is transparent at the top; when content scrolls under it, it
/// turns into a solid surface with a hairline + soft shadow ([scroll] 0 → 1).
class AuthTopBar extends StatelessWidget {
  const AuthTopBar({
    super.key,
    required this.scroll,
    this.showBack = false,
    this.onBack,
  });

  static const double height = 60;

  /// 0 = at the top, 1 = scrolled ≥ 40 px.
  final ValueListenable<double> scroll;
  final bool showBack;
  final VoidCallback? onBack;

  /// One place that knows every auth flow. The step is read from the
  /// current route, so the screens don't need to pass anything.
  static const Map<String, AuthStep> flows = {
    RouteNames.register: AuthStep(1, 2, 'Create account'),
    RouteNames.verifyEmail: AuthStep(2, 2, 'Verify email'),
    RouteNames.forgotPassword: AuthStep(1, 2, 'Reset password'),
    RouteNames.resetLinkSent: AuthStep(2, 2, 'Check inbox'),
    RouteNames.completeProfile: AuthStep(2, 2, 'Your details'),
  };

  /// The step for the page this [context] belongs to (null outside a flow
  /// or when there is no go_router above, e.g. in widget tests).
  static AuthStep? stepOf(BuildContext context) {
    if (GoRouter.maybeOf(context) == null) return null;
    try {
      return flows[GoRouterState.of(context).matchedLocation];
    } on GoError {
      return null;
    }
  }

  /// Theme switch only when the app provides a [ThemeProvider].
  static bool hasTheme(BuildContext context) {
    try {
      Provider.of<ThemeProvider>(context, listen: false);
      return true;
    } on ProviderNotFoundException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    final step = stepOf(context);

    Widget slot(Widget? child) => SizedBox(
      width: 44,
      height: 44,
      child: child ?? const SizedBox.shrink(),
    );

    Widget left = slot(
      showBack
          ? _BarButton(
              tooltip: 'Back',
              icon: Icons.arrow_back_ios_new_rounded,
              iconSize: 18,
              nudge: const Offset(-3, 0),
              onTap:
                  onBack ??
                  () => context.canPop()
                      ? context.pop()
                      : context.go(RouteNames.login),
            )
          : null,
    );
    Widget right = slot(hasTheme(context) ? const _ThemeSwitch() : null);
    Widget center = step != null
        ? AuthStepCapsule(step: step)
        : _ScrollBrand(scroll: scroll);

    if (!reduced) {
      left = left
          .animate()
          .fadeIn(duration: AppMotion.normal)
          .slideX(begin: -0.6, end: 0, curve: AppMotion.enter);
      right = right
          .animate()
          .fadeIn(duration: AppMotion.normal)
          .slideX(begin: 0.6, end: 0, curve: AppMotion.enter);
      center = center
          .animate(delay: 80.ms)
          .fadeIn(duration: AppMotion.normal)
          .slideY(begin: -0.5, end: 0, curve: AppMotion.enter);
    }

    return ValueListenableBuilder<double>(
      valueListenable: scroll,
      builder: (context, s, child) => AnimatedContainer(
        duration: AppMotion.fast,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        decoration: BoxDecoration(
          // Colour alpha is animated directly (no Opacity layer on top).
          color: p.surface.withValues(alpha: 0.96 * s),
          border: Border(
            bottom: BorderSide(color: p.border.withValues(alpha: 0.8 * s)),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.06 * s),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: child,
      ),
      child: Row(
        children: [
          left,
          AppSpacing.h8,
          Expanded(child: Center(child: center)),
          AppSpacing.h8,
          right,
        ],
      ),
    );
  }
}

// ───────────────────────────── Buttons ─────────────────────────────

/// Rounded-square "glass" button: border + tint, grows primary on hover,
/// squeezes on press and nudges its icon (e.g. the arrow pulls left).
class _BarButton extends StatefulWidget {
  const _BarButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconSize = 20,
    this.nudge = Offset.zero,
    this.child,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;
  final Offset nudge;

  /// Custom content (used by the theme switch); replaces [icon].
  final Widget? child;

  @override
  State<_BarButton> createState() => _BarButtonState();
}

class _BarButtonState extends State<_BarButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hot = _hover || _down;
    final duration = AppMotion.reduced(context)
        ? Duration.zero
        : AppMotion.fast;
    final iconColor = hot ? AppColors.primary : p.textPrimary;

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _down = true),
            onTapCancel: () => setState(() => _down = false),
            onTapUp: (_) => setState(() => _down = false),
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onTap();
            },
            child: AnimatedScale(
              scale: _down ? 0.88 : 1,
              duration: duration,
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: duration,
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: hot
                      ? p.primarySoft
                      : p.surface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(_down ? 22 : 14),
                  border: Border.all(
                    color: hot
                        ? AppColors.primary.withValues(alpha: 0.35)
                        : p.border,
                  ),
                ),
                alignment: Alignment.center,
                child: AnimatedSlide(
                  offset: _down
                      ? Offset(widget.nudge.dx / 20, widget.nudge.dy / 20)
                      : Offset.zero,
                  duration: duration,
                  child: IconTheme.merge(
                    data: IconThemeData(color: iconColor),
                    child:
                        widget.child ??
                        Icon(widget.icon, size: widget.iconSize),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sun ↔ moon: the old icon spins + shrinks out, the new one spins in.
class _ThemeSwitch extends StatelessWidget {
  const _ThemeSwitch();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final reduced = AppMotion.reduced(context);
    return _BarButton(
      tooltip: dark ? 'Light mode' : 'Dark mode',
      icon: Icons.dark_mode_rounded,
      onTap: () =>
          context.read<ThemeProvider>().toggle(Theme.of(context).brightness),
      child: AnimatedSwitcher(
        duration: reduced ? Duration.zero : AppMotion.slow,
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) => RotationTransition(
          turns: Tween<double>(begin: -0.35, end: 0).animate(a),
          child: ScaleTransition(scale: a, child: child),
        ),
        child: Icon(
          dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          key: ValueKey(dark),
          size: 20,
          color: dark ? const Color(0xFFFBBF24) : AppColors.primary,
        ),
      ),
    );
  }
}

// ───────────────────────────── Centre ─────────────────────────────

/// "Step 1 of 2 · Create account" + segmented progress that fills in when
/// the screen opens (so arriving on step 2 visibly completes the bar).
class AuthStepCapsule extends StatelessWidget {
  const AuthStepCapsule({super.key, required this.step});
  final AuthStep step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);

    return Semantics(
      label: 'Step ${step.current} of ${step.total}, ${step.label}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Number bubble.
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${step.current}',
                  style: AppTextStyles.label.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              AppSpacing.h8,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    maxLines: 1,
                    style: AppTextStyles.label.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 1; i <= step.total; i++) ...[
                        if (i > 1) const SizedBox(width: 4),
                        _Segment(
                          // Earlier steps are already full; the current one
                          // fills in now.
                          filled: i < step.current,
                          filling: i == step.current,
                          animate: !reduced,
                        ),
                      ],
                      AppSpacing.h8,
                      Text(
                        '${step.current}/${step.total}',
                        style: AppTextStyles.micro.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.filled,
    required this.filling,
    required this.animate,
  });

  final bool filled;
  final bool filling;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final track = context.palette.border;
    final target = filled || filling ? 1.0 : 0.0;
    return Container(
      width: 22,
      height: 4,
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(2),
      ),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: filling && animate ? 0 : target, end: target),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mini logo + name that rises into the bar once the page is scrolled
/// (the big logo inside the form has gone off-screen by then).
class _ScrollBrand extends StatelessWidget {
  const _ScrollBrand({required this.scroll});
  final ValueListenable<double> scroll;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<double>(
      valueListenable: scroll,
      builder: (context, s, child) {
        final v = Curves.easeOut.transform(s.clamp(0.0, 1.0));
        return IgnorePointer(
          ignoring: v < 0.5,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - v)),
            child: Opacity(opacity: v, child: child),
          ),
        );
      },
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 26),
            AppSpacing.h8,
            Text(
              AppConfig.appName,
              maxLines: 1,
              style: AppTextStyles.title.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
