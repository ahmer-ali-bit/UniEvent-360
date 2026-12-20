import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/widgets.dart';
import '../../shell/brand_mark.dart';
import '../../shell/web_frame.dart';
import 'auth_top_bar.dart';

/// The frame of every auth screen — two layouts:
///
/// * **Phone (< 600)**: clean full-screen form + floating [AuthTopBar].
/// * **Web / tablet (≥ 600)**: a real website page — dark indigo navbar
///   (logo, theme, "Log in" / "Create account"), a two-tone pitch on the
///   left (when there is room), the form in a soft card on the right, and a
///   footer strip.
class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.child,
    this.showBack = false,
    this.onBack,
    this.maxFormWidth = 460,
    this.canPop = true,
  });

  final Widget child;

  /// Shows the back button. Default: pop, else login.
  final bool showBack;
  final VoidCallback? onBack;

  /// Width of the form on web (register uses a wider one).
  final double maxFormWidth;

  /// False on Verify / Complete-profile so the system back can't skip a step.
  final bool canPop;

  /// Width where the website layout starts.
  static const double webBreakpoint = 600;

  static bool isWeb(BuildContext context) =>
      context.screenWidth >= webBreakpoint;

  @override
  Widget build(BuildContext context) {
    final body = isWeb(context)
        ? _WebAuth(
            maxFormWidth: maxFormWidth,
            showBack: showBack,
            onBack: onBack,
            canPop: canPop,
            child: child,
          )
        : _PhoneArea(showBack: showBack, onBack: onBack, child: child);

    return PopScope(
      canPop: canPop,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Scaffold(resizeToAvoidBottomInset: true, body: body),
      ),
    );
  }
}

void _goBack(BuildContext context, VoidCallback? onBack) {
  if (onBack != null) {
    onBack();
  } else if (context.canPop()) {
    context.pop();
  } else {
    context.go(RouteNames.login);
  }
}

// ───────────────────────────── Phone ─────────────────────────────

/// Scrollable form column + the floating [AuthTopBar].
///
/// The form scrolls *under* the bar; a [ValueNotifier] carries the scroll
/// progress (0 → 1) to the bar so only the bar rebuilds, never the form.
class _PhoneArea extends StatefulWidget {
  const _PhoneArea({required this.child, required this.showBack, this.onBack});

  final Widget child;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  State<_PhoneArea> createState() => _PhoneAreaState();
}

class _PhoneAreaState extends State<_PhoneArea> {
  final _scroll = ValueNotifier<double>(0);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      _scroll.value = (n.metrics.pixels / 40).clamp(0.0, 1.0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    const top = AuthTopBar.height + AppSpacing.xs;
    const bottom = AppSpacing.xxl;

    return SafeArea(
      child: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    top,
                    AppSpacing.xl,
                    bottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - top - bottom).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    child: Center(child: widget.child),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AuthTopBar(
              scroll: _scroll,
              showBack: widget.showBack,
              onBack: widget.onBack,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Web ─────────────────────────────

class _WebAuth extends StatelessWidget {
  const _WebAuth({
    required this.child,
    required this.maxFormWidth,
    required this.showBack,
    required this.canPop,
    this.onBack,
  });

  final Widget child;
  final double maxFormWidth;
  final bool showBack;
  final bool canPop;
  final VoidCallback? onBack;

  /// Login → "Create account"; other public pages → "Log in";
  /// locked steps (verify, complete profile, blocked) → nothing.
  AuthNavAction? _action(BuildContext context) {
    if (!canPop) return null;
    String? route;
    if (GoRouter.maybeOf(context) != null) {
      try {
        route = GoRouterState.of(context).matchedLocation;
      } on GoError {
        route = null;
      }
    }
    if (route == RouteNames.login) {
      return AuthNavAction(
        prompt: 'New to ${AppConfig.appName}?',
        label: 'Create account',
        onTap: () => context.push(RouteNames.register),
      );
    }
    return AuthNavAction(
      prompt: 'Already have an account?',
      label: 'Log in',
      onTap: () =>
          context.canPop() ? context.pop() : context.go(RouteNames.login),
    );
  }

  @override
  Widget build(BuildContext context) {
    final narrow = context.screenWidth < 760;
    final pad = narrow ? AppSpacing.xxl : AppSpacing.huge;
    final card = _FormCard(
      showBack: showBack,
      onBack: onBack,
      compact: narrow,
      child: child,
    );

    return Column(
      children: [
        AuthWebNavBar(action: _action(context)),
        Expanded(
          child: Stack(
            children: [
              const Positioned.fill(child: _Aurora()),
              LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox.shrink(),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: pad,
                            vertical: AppSpacing.huge,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: AuthWebNavBar.contentMax,
                              ),
                              child: LayoutBuilder(
                                builder: (context, inner) {
                                  final formW =
                                      maxFormWidth + AppSpacing.huge * 2;
                                  final side =
                                      inner.maxWidth >= formW + 64 + 360;
                                  if (!side) {
                                    return Center(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: formW,
                                        ),
                                        child: card,
                                      ),
                                    );
                                  }
                                  return Row(
                                    children: [
                                      const Expanded(child: _Pitch()),
                                      const SizedBox(width: 64),
                                      SizedBox(width: formW, child: card),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                        AuthWebFooter(padding: pad),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// White soft card that holds the form (back + step capsule on top).
class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.child,
    required this.showBack,
    required this.compact,
    this.onBack,
  });

  final Widget child;
  final bool showBack;
  final bool compact;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final step = AuthTopBar.stepOf(context);
    final pad = compact ? AppSpacing.xxl : AppSpacing.huge;
    Widget card = Container(
      padding: EdgeInsets.fromLTRB(pad, AppSpacing.xxxl, pad, AppSpacing.xxxl),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(28),
        border: context.isDark ? Border.all(color: p.border) : null,
        boxShadow: cleanShadow(context),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showBack || step != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
              child: Row(
                children: [
                  if (showBack)
                    CleanIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Back',
                      onPressed: () => _goBack(context, onBack),
                    ),
                  const Spacer(),
                  if (step != null) AuthStepCapsule(step: step),
                ],
              ),
            ),
          child,
        ],
      ),
    );
    if (!AppMotion.reduced(context)) {
      card = card
          .animate()
          .fadeIn(duration: AppMotion.slow)
          .slideY(begin: 0.04, end: 0, curve: AppMotion.enter);
    }
    return card;
  }
}

/// Navbar call-to-action ("Already have an account? [Log in]").
class AuthNavAction {
  const AuthNavAction({
    required this.prompt,
    required this.label,
    required this.onTap,
  });

  final String prompt;
  final String label;
  final VoidCallback onTap;
}

/// Dark indigo website navbar of the public (signed-out) pages.
class AuthWebNavBar extends StatelessWidget {
  const AuthWebNavBar({super.key, this.action});

  final AuthNavAction? action;

  static const double contentMax = 1200;

  @override
  Widget build(BuildContext context) {
    final width = context.screenWidth;
    final a = action;
    return Container(
      height: 72,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF17153B), Color(0xFF1E1B4B), Color(0xFF2B2670)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: contentMax),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: width < 760 ? AppSpacing.xxl : AppSpacing.huge,
              ),
              child: Row(
                children: [
                  const Flexible(
                    child: BrandMark(
                      size: 38,
                      showName: true,
                      nameColor: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  if (AuthTopBar.hasTheme(context))
                    const ThemeToggleButton(color: Colors.white),
                  if (a != null) ...[
                    if (width >= 860) ...[
                      AppSpacing.h16,
                      Text(
                        a.prompt,
                        style: AppTextStyles.body.copyWith(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                    AppSpacing.h12,
                    _NavCta(label: a.label, onTap: a.onTap),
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

/// White pill on the navbar. ✨ Lifts + grows a little on hover.
class _NavCta extends StatefulWidget {
  const _NavCta({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_NavCta> createState() => _NavCtaState();
}

class _NavCtaState extends State<_NavCta> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = AppMotion.of(context, AppMotion.fast);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hover ? 1.04 : 1,
            duration: d,
            child: AnimatedContainer(
              duration: d,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _hover ? Colors.white : const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(40),
              ),
              child: Text(
                widget.label,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: const Color(0xFF1E1B4B),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin footer strip: copyright + "Secure QR ticketing".
class AuthWebFooter extends StatelessWidget {
  const AuthWebFooter({super.key, required this.padding});

  final double padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.caption.copyWith(color: p.textHint);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AuthWebNavBar.contentMax),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: padding,
              vertical: AppSpacing.lg,
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xxl,
              runSpacing: AppSpacing.sm,
              children: [
                Text(
                  '© ${DateTime.now().year} ${AppConfig.appName} · '
                  'The Islamia University of Bahawalpur',
                  style: style,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 16,
                      color: AppColors.success.withValues(alpha: 0.8),
                    ),
                    AppSpacing.h8,
                    Text('Secure QR ticketing', style: style),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two soft Indigo glows drifting slowly behind the page.
class _Aurora extends StatelessWidget {
  const _Aurora();

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final a = context.isDark ? 0.16 : 0.08;
    Widget glow(double size, int ms, double dx) {
      Widget g = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              AppColors.primary.withValues(alpha: a),
              AppColors.primary.withValues(alpha: 0),
            ],
          ),
        ),
      );
      if (!reduced) {
        g = g
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .move(
              begin: Offset.zero,
              end: Offset(dx, 24),
              duration: ms.ms,
              curve: Curves.easeInOut,
            );
      }
      return g;
    }

    return IgnorePointer(
      child: ClipRect(
        child: Stack(
          children: [
            Positioned(left: -240, top: -280, child: glow(620, 7000, 40)),
            Positioned(right: -220, bottom: -240, child: glow(520, 8000, -40)),
          ],
        ),
      ),
    );
  }
}

/// Left side on wide web: pill, two-tone headline, features, trust chips.
class _Pitch extends StatelessWidget {
  const _Pitch();

  static const _points = [
    (
      Icons.travel_explore_rounded,
      'Discover every campus event',
      'Seminars, concerts, sports and workshops — all in one place.',
    ),
    (
      Icons.qr_code_2_rounded,
      'Book in seconds',
      'Encrypted QR tickets that can never be copied or faked.',
    ),
    (
      Icons.groups_rounded,
      'One app for everyone',
      'Students, volunteers, organizers and admins.',
    ),
  ];

  static const _trust = [
    (Icons.lock_outline_rounded, 'Encrypted QR'),
    (Icons.school_outlined, 'IUB accounts only'),
    (Icons.bolt_rounded, 'Real-time updates'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    Widget enter(Widget w, int i) => reduced
        ? w
        : w
              .animate(delay: (120 + i * 90).ms)
              .fadeIn(duration: AppMotion.slow)
              .slideX(begin: -0.04, end: 0, curve: AppMotion.enter);

    final items = <Widget>[
      const Align(
        alignment: Alignment.centerLeft,
        child: SoftPill(
          label: 'The Islamia University of Bahawalpur',
          color: AppColors.primary,
          icon: Icons.school_rounded,
        ),
      ),
      const TwoToneTitle(
        main: 'Every campus event,',
        soft: 'one tap away.',
        size: 44,
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Text(
          'Discover events, book your seat and walk in with a secure QR '
          'ticket — the official event platform of IUB.',
          style: AppTextStyles.body.copyWith(
            color: p.textSecondary,
            fontSize: 16,
            height: 1.55,
          ),
        ),
      ),
      Column(
        children: [
          for (final (icon, title, text) in _points)
            _Point(icon: icon, title: title, text: text),
        ],
      ),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final (icon, label) in _trust)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: p.surfaceVariant,
                borderRadius: BorderRadius.circular(40),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: AppColors.primary),
                  AppSpacing.h8,
                  Text(
                    label,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ];
    const gaps = [
      AppSpacing.xxl,
      AppSpacing.lg,
      AppSpacing.xxxl,
      AppSpacing.md,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) SizedBox(height: gaps[i - 1]),
          enter(items[i], i),
        ],
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.title.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                AppSpacing.v4,
                Text(
                  text,
                  style: AppTextStyles.caption.copyWith(
                    color: p.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
