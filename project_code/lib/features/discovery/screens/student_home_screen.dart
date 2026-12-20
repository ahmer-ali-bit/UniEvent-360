import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../providers/discovery_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../../shell/web_page.dart';
import '../logic/search_filter_state.dart';
import '../widgets/discovery_widgets.dart';

/// M05 — Student Home (`/s/home`): For You, Trending, Today, This Week,
/// Coming Soon, Your Department and Recommended — all from ONE cached
/// query in [DiscoveryProvider] (zero extra reads per section).
class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  @override
  void initState() {
    super.initState();
    context.read<DiscoveryProvider>().start();
  }

  void _search({DiscoveryPreset? preset, String? category}) => context.push(
    Uri(
      path: RouteNames.search,
      queryParameters: {'preset': ?preset?.name, 'cat': ?category},
    ).toString(),
  );

  // ───────────────────────── Shared ─────────────────────────

  Widget? _state(DiscoveryProvider d, {required bool wide}) {
    if (!d.loaded) return HomeSkeleton(wide: wide);
    final err = d.error;
    if (err != null && d.events.isEmpty) {
      return ErrorState(message: err.message, onRetry: d.refresh);
    }
    if (d.events.isEmpty) {
      return EmptyState(
        icon: Icons.event_busy_rounded,
        title: 'No upcoming events',
        message:
            'New campus events show up here as soon as they are approved. '
            'Pull down to refresh.',
        actionLabel: 'Refresh',
        onAction: d.refresh,
      );
    }
    return null;
  }

  String _greeting(DiscoveryProvider d) {
    final h = DateUtilsX.toPkt(d.now).hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  /// One entry per Home section, in page order.
  List<_Section> _sections(DiscoveryProvider d) {
    final s = d.sections;
    final dept = d.user?.departmentCode;
    return [
      if (!_noInterests(d) && s.forYou.isNotEmpty)
        _Section(
          'For You',
          Icons.auto_awesome_rounded,
          DiscoveryPreset.forYou,
          s.forYou,
          subtitle: 'Picked from your interests',
        ),
      if (s.trending.isNotEmpty)
        _Section(
          'Trending Now',
          Icons.local_fire_department_rounded,
          DiscoveryPreset.trending,
          s.trending,
          badge: CardBadge.rank,
          booked: true,
        ),
      if (s.today.isNotEmpty)
        _Section(
          'Happening Today',
          Icons.today_rounded,
          DiscoveryPreset.today,
          s.today,
          badge: CardBadge.when,
        ),
      if (s.thisWeek.isNotEmpty)
        _Section(
          'This Week',
          Icons.date_range_rounded,
          DiscoveryPreset.thisWeek,
          s.thisWeek,
        ),
      if (s.comingSoon.isNotEmpty)
        _Section(
          'Coming Soon',
          Icons.rocket_launch_rounded,
          DiscoveryPreset.comingSoon,
          s.comingSoon,
          badge: CardBadge.countdown,
        ),
      if (dept != null && s.department.isNotEmpty)
        _Section(
          'Your Department ($dept)',
          Icons.account_balance_rounded,
          DiscoveryPreset.department,
          s.department,
        ),
      if (s.recommended.isNotEmpty)
        _Section(
          'Recommended for You',
          Icons.lightbulb_outline_rounded,
          DiscoveryPreset.recommended,
          s.recommended,
        ),
    ];
  }

  bool _noInterests(DiscoveryProvider d) =>
      d.user?.interestTags.isEmpty ?? true;

  // ───────────────────────── Phone ─────────────────────────

  Widget _header(DiscoveryProvider d) {
    final p = context.palette;
    final user = d.user;
    Widget wave = const Text('👋', style: TextStyle(fontSize: 18));
    if (!AppMotion.reduced(context)) {
      wave = wave
          .animate(delay: 500.ms)
          .shake(hz: 3, rotation: 0.35, offset: Offset.zero, duration: 1000.ms);
    }
    return Row(
      children: [
        AppAvatar(
          name: user?.name ?? '?',
          imageUrl: user?.photoUrl,
          size: 46,
          onTap: () => context.go(RouteNames.studentProfile),
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      _greeting(d),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                  AppSpacing.h4,
                  wave,
                ],
              ),
              Text(
                user?.firstName ?? 'there',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.title.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const NotificationBellButton(),
      ],
    );
  }

  /// Every section uses the same card size.
  Widget _phoneSection(_Section x, int i, DiscoveryProvider d, double w) =>
      DiscoverySection(
        title: x.title,
        icon: x.icon,
        subtitle: x.subtitle,
        index: i,
        onSeeAll: () => _search(preset: x.preset),
        child: DiscoveryCarousel(
          events: x.events,
          user: d.user,
          now: d.now,
          cardWidth: (w * 0.62).clamp(210.0, 300.0),
          badge: x.badge,
          showBooked: x.booked,
        ),
      );

  Widget _phone(DiscoveryProvider d) {
    final state = _state(d, wide: false);
    const pad = EdgeInsets.symmetric(horizontal: AppSpacing.page);
    final sections = _sections(d);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: d.refresh,
        child: LayoutBuilder(
          builder: (context, c) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              top: AppSpacing.md,
              bottom: AppSpacing.huge,
            ),
            children: [
              Padding(padding: pad, child: _header(d)).fadeInUp(),
              AppSpacing.v24,
              const Padding(
                padding: pad,
                child: TwoToneTitle(main: 'Discover', soft: 'campus events.'),
              ).fadeInUp(delay: AppMotion.stagger),
              AppSpacing.v16,
              Padding(
                padding: pad,
                child: Row(
                  children: [
                    Expanded(
                      child: AppSearchBar(readOnly: true, onTap: _search),
                    ),
                    AppSpacing.h12,
                    FilterSquareButton(onTap: _search),
                  ],
                ),
              ).fadeInUp(delay: AppMotion.stagger * 2),
              if (state != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxl),
                  child: state,
                )
              else ...[
                AppSpacing.v20,
                CategoryStrip(
                  events: d.events,
                  padding: pad,
                  onAll: _search,
                  onTap: (id) => _search(category: id),
                ),
                if (_noInterests(d))
                  DiscoverySection(
                    title: 'For You',
                    icon: Icons.auto_awesome_rounded,
                    child: const Padding(
                      padding: pad,
                      child: PickInterestsCard(),
                    ),
                  ),
                for (final (i, x) in sections.indexed)
                  _phoneSection(x, i + 1, d, c.maxWidth),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _webSection(_Section x, int i, DiscoveryProvider d) =>
      DiscoverySection(
        title: x.title,
        icon: x.icon,
        subtitle: x.subtitle,
        index: i,
        padding: EdgeInsets.zero,
        onSeeAll: () => _search(preset: x.preset),
        child: DiscoveryGrid(
          events: x.events,
          user: d.user,
          now: d.now,
          rows: x.preset == DiscoveryPreset.thisWeek ? 2 : 1,
          badge: x.badge,
          showBooked: x.booked,
        ),
      );

  Widget _web(DiscoveryProvider d) {
    final state = _state(d, wide: true);
    final name = d.user?.firstName ?? 'there';
    final s = d.sections;
    final featured = (s.trending.isNotEmpty ? s.trending : d.events)
        .take(5)
        .toList();
    final sections = _sections(d);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.slash): _search,
        const SingleActivator(LogicalKeyboardKey.keyR): d.refresh,
      },
      child: Focus(
        autofocus: true,
        child: RefreshIndicator(
          onRefresh: d.refresh,
          child: LayoutBuilder(
            builder: (context, c) {
              final rail = c.maxWidth >= 1100;
              return WebPage(
                children: [
                  WebPageHeader(
                    main: 'Hi $name,',
                    soft: "what's on today?",
                    subtitle: d.loaded
                        ? '${d.events.length} upcoming events at IUB. '
                              'Press / to search, R to refresh.'
                        : 'Discover what is happening at IUB.',
                    actions: [
                      SizedBox(
                        width: 280,
                        child: AppSearchBar(readOnly: true, onTap: _search),
                      ),
                      CleanIconButton(
                        icon: Icons.refresh_rounded,
                        tooltip: 'Refresh (R)',
                        onPressed: d.refresh,
                      ),
                      PillButton(
                        label: 'Explore all events',
                        icon: Icons.explore_rounded,
                        height: 46,
                        onPressed: () => context.go(RouteNames.studentExplore),
                      ),
                    ],
                  ),
                  AppSpacing.v32,
                  if (state != null)
                    state
                  else ...[
                    FeaturedCarousel(
                      events: featured,
                      user: d.user,
                      now: d.now,
                      height: (c.maxWidth * 0.3).clamp(300.0, 400.0),
                    ).fadeInUp(delay: AppMotion.stagger),
                    AppSpacing.v32,
                    CategoryStrip(
                      events: d.events,
                      onAll: () => context.go(RouteNames.studentExplore),
                      onTap: (id) => _search(category: id),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_noInterests(d))
                                const Padding(
                                  padding: EdgeInsets.only(top: AppSpacing.xxl),
                                  child: PickInterestsCard(),
                                ),
                              for (final (i, x) in sections.indexed)
                                _webSection(x, i, d),
                            ],
                          ),
                        ),
                        if (rail) ...[
                          const SizedBox(width: AppSpacing.xxxl),
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xxl),
                            child: SizedBox(
                              width: 320,
                              child: HomeSideRail(
                                events: d.events,
                                today: s.today,
                                user: d.user,
                                now: d.now,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.watch<DiscoveryProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(body: wide ? _web(d) : _phone(d));
      },
    );
  }
}

/// One Home section: heading, preset for "See all", events and look.
class _Section {
  const _Section(
    this.title,
    this.icon,
    this.preset,
    this.events, {
    this.subtitle,
    this.badge = CardBadge.none,
    this.booked = false,
  });

  final String title;
  final IconData icon;
  final DiscoveryPreset preset;
  final List<EventModel> events;
  final String? subtitle;
  final CardBadge badge;
  final bool booked;
}
