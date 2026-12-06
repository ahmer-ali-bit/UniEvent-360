import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/pref_keys.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/widgets.dart';
import '../../shell/brand_mark.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_illustrations.dart';
import '../widgets/auth_layout.dart';

/// First-launch intro (3 pages). Shown once — then a flag is saved on the
/// device and the router never sends the user here again.
///
/// Phone / tablet: swipeable PageView + Skip, dots, Next → Get Started.
/// Web / wide (≥ 900): all 3 pages side by side as hover cards.
///
/// ✨ Motion: while swiping, the art moves slower than the page (parallax)
/// and shrinks a little, the text fades, and the dots stretch like a worm
/// following your finger.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Page {
  const _Page(this.art, this.title, this.text);
  final OnboardingArtKind art;
  final String title;
  final String text;
}

const _pages = [
  _Page(
    OnboardingArtKind.discover,
    'Discover Events',
    'Find exciting events happening around your campus — concerts, '
        'seminars, sports and more.',
  ),
  _Page(
    OnboardingArtKind.scan,
    'Book & Scan Instantly',
    'Book your spot in seconds and get a secure QR ticket for '
        'seamless entry.',
  ),
  _Page(
    OnboardingArtKind.community,
    'Join Your Campus Community',
    'Connect, engage and be a part of your campus community — '
        'as a student, volunteer or organizer.',
  ),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == _pages.length - 1;

  /// Live page position while swiping, e.g. 0.4 = 40 % towards page 2.
  double get _page {
    if (_controller.hasClients && _controller.position.haveDimensions) {
      return _controller.page ?? _index.toDouble();
    }
    return _index.toDouble();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish({String target = RouteNames.login}) async {
    await context.read<SharedPreferences>().setBool(
      PrefKeys.onboardingDone,
      true,
    );
    if (mounted) context.go(target);
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.enter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.screenWidth >= 900;
    return Scaffold(
      body: SafeArea(child: wide ? _wide(context) : _paged(context)),
    );
  }

  // ───────────── Phone / tablet ─────────────
  Widget _paged(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.sm,
            0,
          ),
          child: Row(
            children: [
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: BrandMark(size: 32, showName: true),
                  ),
                ),
              ),
              AnimatedOpacity(
                duration: AppMotion.fast,
                opacity: _isLast ? 0 : 1,
                child: TextButton(
                  onPressed: _isLast ? null : _finish,
                  child: Text(
                    'Skip',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _controller,
            itemCount: _pages.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => _PageBody(
                page: _pages[i],
                delta: (i - _page).clamp(-1.0, 1.0),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.xl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Row(
                children: [
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) =>
                        _Dots(count: _pages.length, page: _page),
                  ),
                  AppSpacing.h16,
                  // Shrinks (never overflows) on tiny screens / big text.
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedSize(
                          duration: AppMotion.of(context, AppMotion.normal),
                          curve: AppMotion.enter,
                          child: AppButton(
                            label: _isLast ? 'Get Started' : 'Next',
                            trailingIcon: _isLast
                                ? Icons.rocket_launch_rounded
                                : Icons.arrow_forward_rounded,
                            fullWidth: false,
                            onPressed: _next,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ───────────── Web / wide ─────────────
  Widget _wide(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        AuthWebNavBar(
          action: AuthNavAction(
            prompt: 'Already have an account?',
            label: 'Log in',
            onTap: () => _finish(),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox.shrink(),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.huge),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AuthWebNavBar.contentMax,
                        ),
                        child: Column(
                          children: [
                            const SoftPill(
                              label: 'Welcome to UniEvent 360',
                              color: AppColors.primary,
                              icon: Icons.auto_awesome_rounded,
                            ),
                            AppSpacing.v16,
                            const AuthTitle(
                              main: 'Smart campus events,',
                              soft: 'seamless experiences.',
                              center: true,
                              size: 40,
                            ).animate().fadeIn().slideY(begin: 0.2),
                            AppSpacing.v12,
                            Text(
                              'The official event & ticketing platform of '
                              'The Islamia University of Bahawalpur.',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.body.copyWith(
                                color: p.textSecondary,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.huge),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < _pages.length; i++) ...[
                                    if (i > 0) AppSpacing.h24,
                                    Expanded(
                                      child: StaggeredItem(
                                        index: i,
                                        child: _HoverCard(page: _pages[i]),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.huge),
                            Wrap(
                              spacing: AppSpacing.md,
                              runSpacing: AppSpacing.md,
                              alignment: WrapAlignment.center,
                              children: [
                                SizedBox(
                                  width: 220,
                                  child: AppButton(
                                    label: 'Get Started',
                                    trailingIcon: Icons.rocket_launch_rounded,
                                    onPressed: _finish,
                                  ),
                                ),
                                SizedBox(
                                  width: 220,
                                  child: AppButton.outline(
                                    label: 'Create account',
                                    onPressed: () =>
                                        _finish(target: RouteNames.register),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const AuthWebFooter(padding: AppSpacing.huge),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One page: big illustration + title + text. Scrolls on short screens.
///
/// [delta] = how far this page is from the centre (-1 … 1) while swiping.
class _PageBody extends StatelessWidget {
  const _PageBody({required this.page, this.delta = 0});
  final _Page page;
  final double delta;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.reduced(context) ? 0.0 : delta;
    return LayoutBuilder(
      builder: (context, c) {
        final art = (c.maxHeight * 0.5).clamp(160.0, 320.0);
        // Parallax: art lags behind the page (moves ~70 % of the swipe).
        final artShift = -d * c.maxWidth * 0.3;
        final fade = (1 - d.abs() * 0.85).clamp(0.0, 1.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: Offset(artShift, 0),
                      child: Transform.scale(
                        scale: 1 - d.abs() * 0.18,
                        child: OnboardingArt(kind: page.art, size: art),
                      ),
                    ),
                    AppSpacing.v32,
                    Opacity(
                      opacity: fade,
                      child: Column(
                        children: [
                          Text(
                                page.title,
                                textAlign: TextAlign.center,
                                style: AppTextStyles.display.copyWith(
                                  color: p.textPrimary,
                                ),
                              )
                              .animate()
                              .fadeIn(delay: 120.ms, duration: AppMotion.slow)
                              .slideY(
                                begin: 0.25,
                                end: 0,
                                curve: AppMotion.enter,
                              ),
                          AppSpacing.v12,
                          Text(
                                page.text,
                                textAlign: TextAlign.center,
                                style: AppTextStyles.body.copyWith(
                                  color: p.textSecondary,
                                  height: 1.55,
                                ),
                              )
                              .animate()
                              .fadeIn(delay: 220.ms, duration: AppMotion.slow)
                              .slideY(
                                begin: 0.25,
                                end: 0,
                                curve: AppMotion.enter,
                              ),
                        ],
                      ),
                    ),
                    AppSpacing.v16,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Wide-screen card that lifts on hover.
class _HoverCard extends StatefulWidget {
  const _HoverCard({required this.page});
  final _Page page;

  @override
  State<_HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<_HoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.normal,
        curve: AppMotion.enter,
        transform: Matrix4.translationValues(0, _hover ? -8 : 0, 0),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: _hover
                ? AppColors.primary.withValues(alpha: 0.35)
                : (context.isDark ? p.border : Colors.transparent),
          ),
          boxShadow: cleanShadow(context),
        ),
        child: Column(
          children: [
            OnboardingArt(kind: widget.page.art, size: 220),
            AppSpacing.v16,
            Text(
              widget.page.title,
              textAlign: TextAlign.center,
              style: AppTextStyles.h2.copyWith(color: p.textPrimary),
            ),
            AppSpacing.v8,
            Text(
              widget.page.text,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: p.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ✨ Worm dots — follow the finger while swiping: the dot you are moving
/// towards stretches as the old one shrinks.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.page});
  final int count;
  final double page;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'Page ${page.round() + 1} of $count',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            Builder(
              builder: (context) {
                // 1 = this dot is the current page, 0 = far away.
                final t = (1 - (page - i).abs()).clamp(0.0, 1.0);
                return Container(
                  margin: const EdgeInsets.only(right: 6),
                  width: 8 + 16 * t,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Color.lerp(p.border, AppColors.primary, t),
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
