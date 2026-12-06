import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/constants/interest_tags.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/bookmark_provider.dart';
import '../../bookmarks/widgets/bookmark_widgets.dart';
import '../../event_details/logic/event_details_logic.dart';
import '../logic/discovery_logic.dart';

/// Opens Event Details (M06) with the event already loaded; [heroTag]
/// lets the card's cover fly into the page.
void openEvent(BuildContext context, EventModel e, {String? heroTag}) =>
    context.push(
      RouteNames.event(e.id),
      extra: EventDetailsArgs(event: e, heroTag: heroTag),
    );

/// Gives a card a Hero tag of its own (the same event can sit in two
/// Home sections at once, and Hero tags must be unique on a page).
class _CardHero extends StatefulWidget {
  const _CardHero({required this.eventId, required this.builder});

  final String eventId;
  final Widget Function(String tag) builder;

  @override
  State<_CardHero> createState() => _CardHeroState();
}

class _CardHeroState extends State<_CardHero> {
  static int _next = 0;
  late final String _tag = 'event-${widget.eventId}-${_next++}';

  @override
  Widget build(BuildContext context) => widget.builder(_tag);
}

/// "Postponed" pill for cards (null for normal events).
Widget? postponedBadge(EventModel e) => e.status == EventStatus.postponed
    ? const StatusBadge(status: 'postponed', dense: true)
    : null;

/// What the small badge on a carousel card shows.
enum CardBadge { none, rank, when, countdown }

/// Big image card of a Home carousel / web grid for one event.
class DiscoveryCard extends StatelessWidget {
  const DiscoveryCard({
    super.key,
    required this.event,
    required this.user,
    required this.now,
    this.badge = CardBadge.none,
    this.rank = 0,
    this.showBooked = false,
    this.width,
  });

  final EventModel event;
  final UserModel? user;
  final DateTime now;
  final CardBadge badge;

  /// 1-based position for [CardBadge.rank].
  final int rank;

  /// "2.5K booked" instead of "1.2K interested".
  final bool showBooked;
  final double? width;

  (String?, IconData?, Color) _badge() {
    final e = event;
    if (e.status == EventStatus.postponed) {
      return ('Postponed', Icons.update_rounded, AppColors.warning);
    }
    if (e.isLiveAt(now) && badge != CardBadge.none) {
      return ('Live now', Icons.sensors_rounded, AppColors.success);
    }
    return switch (badge) {
      CardBadge.none => (null, null, AppColors.primary),
      CardBadge.rank => (
        '#$rank',
        Icons.local_fire_department_rounded,
        AppColors.primary,
      ),
      CardBadge.when => (
        Formatters.friendlyDateTime(e.startAt, now: now),
        null,
        AppColors.primary,
      ),
      CardBadge.countdown => (
        switch (DateUtilsX.daysUntil(e.startAt, now: now)) {
          <= 1 => 'Tomorrow',
          final d => 'In $d days',
        },
        Icons.schedule_rounded,
        AppColors.primary,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final saved = context.watch<BookmarkProvider?>();
    final (label, icon, color) = _badge();
    return _CardHero(
      eventId: event.id,
      builder: (tag) => EventCardLarge(
        heroTag: tag,
        title: event.title,
        imageUrl: event.coverUrl,
        startAt: event.startAt,
        venueName: event.venueName,
        priceLabel: DiscoveryLogic.priceLabel(user, event),
        badge: label,
        badgeIcon: icon,
        badgeColor: color,
        interestedCount: showBooked
            ? event.counters.bookings
            : DiscoveryLogic.interested(event),
        countLabel: showBooked ? 'booked' : 'interested',
        width: width,
        isBookmarked: saved?.isSaved(event.id),
        onBookmarkChanged: (_) => toggleSaved(context, event),
        onTap: () => openEvent(context, event, heroTag: tag),
      ),
    );
  }
}

/// Small tile of the events map list.
class DiscoveryMiniCard extends StatelessWidget {
  const DiscoveryMiniCard({super.key, required this.event, required this.user});

  final EventModel event;
  final UserModel? user;

  @override
  Widget build(BuildContext context) => _CardHero(
    eventId: event.id,
    builder: (tag) => EventMiniCard(
      heroTag: tag,
      title: event.title,
      imageUrl: event.coverUrl,
      startAt: event.startAt,
      venueName: event.venueName,
      priceLabel: DiscoveryLogic.priceLabel(user, event),
      interestedCount: DiscoveryLogic.interested(event),
      badge: postponedBadge(event),
      onTap: () => openEvent(context, event, heroTag: tag),
    ),
  );
}

/// Search / Explore row with tag chips.
class DiscoveryListTile extends StatelessWidget {
  const DiscoveryListTile({super.key, required this.event, required this.user});

  final EventModel event;
  final UserModel? user;

  @override
  Widget build(BuildContext context) {
    final saved = context.watch<BookmarkProvider?>();
    return _CardHero(
      eventId: event.id,
      builder: (tag) => EventListTile(
        heroTag: tag,
        isBookmarked: saved?.isSaved(event.id),
        onBookmarkChanged: (_) => toggleSaved(context, event),
        title: event.title,
        imageUrl: event.coverUrl,
        startAt: event.startAt,
        venueName: event.venueName,
        priceLabel: DiscoveryLogic.priceLabel(user, event),
        interestedCount: DiscoveryLogic.interested(event),
        tags: [
          EventCategories.byId(event.category).label,
          for (final t in event.interestTags) InterestTags.labelOf(t),
        ],
        badge: postponedBadge(event),
        onTap: () => openEvent(context, event, heroTag: tag),
      ),
    );
  }
}

/// Section heading (Indigo icon tile + title + "See all") with a soft
/// entrance.
class DiscoverySection extends StatelessWidget {
  const DiscoverySection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.onSeeAll,
    this.index = 0,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.page),
  });

  final String title;
  final IconData icon;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  final Widget child;

  /// Order on the page (entrance delay).
  final int index;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sub = subtitle;
    final see = onSeeAll;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: padding,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 18, color: AppColors.primary),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h3.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (sub != null)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: p.textHint,
                          ),
                        ),
                    ],
                  ),
                ),
                if (see != null)
                  TextButton(
                    onPressed: see,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('See all'),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          AppSpacing.v12,
          child,
        ],
      ),
    ).fadeInUp(delay: AppMotion.stagger * (index * 2));
  }
}

/// Horizontal carousel of [DiscoveryCard]s (phone Home).
class DiscoveryCarousel extends StatelessWidget {
  const DiscoveryCarousel({
    super.key,
    required this.events,
    required this.user,
    required this.now,
    required this.cardWidth,
    this.badge = CardBadge.none,
    this.showBooked = false,
  });

  final List<EventModel> events;
  final UserModel? user;
  final DateTime now;
  final double cardWidth;
  final CardBadge badge;
  final bool showBooked;

  @override
  Widget build(BuildContext context) {
    // 16 = card padding, 20 = room for the soft shadow.
    final height =
        cardWidth * 0.58 + EventCardLarge.infoHeight(context) + 16 + 20;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          20,
        ),
        itemCount: events.length,
        separatorBuilder: (_, _) => AppSpacing.h12,
        itemBuilder: (context, i) => DiscoveryCard(
          key: ValueKey(events[i].id),
          event: events[i],
          user: user,
          now: now,
          badge: badge,
          rank: i + 1,
          showBooked: showBooked,
          width: cardWidth,
        ).staggered(i, axis: Axis.horizontal),
      ),
    );
  }
}

/// Responsive grid of big cards (web). Shows up to [rows] full rows.
class DiscoveryGrid extends StatelessWidget {
  const DiscoveryGrid({
    super.key,
    required this.events,
    required this.user,
    required this.now,
    this.rows = 1,
    this.badge = CardBadge.none,
    this.showBooked = false,
    this.minCardWidth = 250,
  });

  final List<EventModel> events;
  final UserModel? user;
  final DateTime now;

  /// Max rows (0 = all).
  final int rows;
  final CardBadge badge;
  final bool showBooked;
  final double minCardWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = AppSpacing.xl;
        final cols = ((c.maxWidth + gap) / (minCardWidth + gap)).floor().clamp(
          1,
          5,
        );
        final shown = rows == 0
            ? events
            : events.take(cols * rows).toList(growable: false);
        return Column(
          children: [
            for (var r = 0; r < shown.length; r += cols)
              Padding(
                padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = r; i < r + cols; i++) ...[
                      if (i > r) const SizedBox(width: gap),
                      Expanded(
                        child: i < shown.length
                            ? DiscoveryCard(
                                key: ValueKey(shown[i].id),
                                event: shown[i],
                                user: user,
                                now: now,
                                badge: badge,
                                rank: i + 1,
                                showBooked: showBooked,
                              ).staggered(i)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// "Pick your interests" card (For You without interests).
class PickInterestsCard extends StatelessWidget {
  const PickInterestsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: () => context.push(RouteNames.interests),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: AppRadius.brLg,
          boxShadow: cleanShadow(context, raised: true),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
              ),
            ),
            AppSpacing.h16,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pick your interests',
                    style: AppTextStyles.title.copyWith(color: Colors.white),
                  ),
                  AppSpacing.v4,
                  Text(
                    'Choose a few topics and we will pick events for you.',
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_rounded, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

/// Shimmer that matches the Home layout.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key, this.wide = false});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    Widget row(double h) => Row(
      children: [
        for (var i = 0; i < (wide ? 4 : 2); i++) ...[
          if (i > 0) AppSpacing.h12,
          Expanded(
            child: SkeletonBox(height: h, radius: AppRadius.lg),
          ),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide) ...[
            const SkeletonBox(height: 300, radius: AppRadius.xl),
            AppSpacing.v24,
          ],
          for (var s = 0; s < 3; s++) ...[
            AppSpacing.v20,
            const SkeletonBox(width: 160, height: 18),
            AppSpacing.v12,
            row(wide ? 220 : 170),
          ],
        ],
      ),
    );
  }
}

/// ✨ Web hero: auto-rotating featured events with parallax images.
class FeaturedCarousel extends StatefulWidget {
  const FeaturedCarousel({
    super.key,
    required this.events,
    required this.user,
    required this.now,
    this.height = 320,
  });

  final List<EventModel> events;
  final UserModel? user;
  final DateTime now;
  final double height;

  @override
  State<FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<FeaturedCarousel> {
  final _page = PageController();
  Timer? _timer;
  int _index = 0;
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => _auto());
  }

  void _auto() {
    if (_hover || !mounted || widget.events.length < 2) return;
    if (AppMotion.reduced(context)) return;
    _go(_index + 1);
  }

  void _go(int i) {
    if (!_page.hasClients) return;
    final n = widget.events.length;
    _page.animateToPage(
      (i % n + n) % n,
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.emphasized,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  Widget _slide(EventModel e, int i) {
    final price = DiscoveryLogic.priceLabel(widget.user, e);
    final soft = Colors.white.withValues(alpha: 0.85);
    return AnimatedBuilder(
      animation: _page,
      builder: (context, child) {
        final page = _page.hasClients && _page.position.haveDimensions
            ? (_page.page ?? 0)
            : 0.0;
        final shift = (page - i) * 60;
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: Offset(shift, 0),
              child: Transform.scale(
                scale: 1.12,
                child: AppNetworkImage(url: e.coverUrl, memCacheWidth: 1400),
              ),
            ),
            child!,
          ],
        );
      },
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xF21E1B4B), Color(0x991E1B4B), Color(0x001E1B4B)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxxl),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppChip(
                    label: e.status == EventStatus.postponed
                        ? 'Postponed'
                        : DiscoveryLogic.isTrending(e)
                        ? 'Trending #${i + 1}'
                        : 'Featured',
                    icon: Icons.local_fire_department_rounded,
                    color: e.status == EventStatus.postponed
                        ? AppColors.warning
                        : AppColors.primary,
                    filled: true,
                  ),
                  AppSpacing.v16,
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.display.copyWith(
                      color: Colors.white,
                      fontSize: 34,
                      height: 1.1,
                      letterSpacing: -0.8,
                    ),
                  ),
                  AppSpacing.v12,
                  Text(
                    '${Formatters.friendlyDateTime(e.startAt, now: widget.now)}'
                    '  ·  ${e.venueName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body.copyWith(color: soft),
                  ),
                  AppSpacing.v16,
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SoftPill(
                        label: price,
                        color: Colors.white,
                        background: Colors.white.withValues(alpha: 0.18),
                      ),
                      Text(
                        '${Formatters.compact(DiscoveryLogic.interested(e))} '
                        'interested',
                        style: AppTextStyles.caption.copyWith(color: soft),
                      ),
                    ],
                  ),
                  AppSpacing.v24,
                  PillButton(
                    label: 'View details',
                    icon: Icons.arrow_forward_rounded,
                    color: Colors.white,
                    style: PillButtonStyle.soft,
                    height: 46,
                    onPressed: () => openEvent(context, e),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final events = widget.events;
    return MouseRegion(
      onEnter: (_) => _hover = true,
      onExit: (_) => _hover = false,
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: cleanShadow(context, raised: true),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            PageView.builder(
              controller: _page,
              itemCount: events.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => _slide(events[i], i),
            ),
            if (events.length > 1)
              Positioned(
                right: AppSpacing.xl,
                bottom: AppSpacing.xl,
                child: Row(
                  children: [
                    for (var i = 0; i < events.length; i++)
                      AnimatedContainer(
                        duration: AppMotion.of(context, AppMotion.normal),
                        curve: AppMotion.enter,
                        margin: const EdgeInsets.only(right: 6),
                        width: i == _index ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(
                            alpha: i == _index ? 1 : 0.45,
                          ),
                          borderRadius: AppRadius.brPill,
                        ),
                      ),
                    AppSpacing.h8,
                    _Arrow(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Previous',
                      onTap: () => _go(_index - 1),
                    ),
                    AppSpacing.h8,
                    _Arrow(
                      icon: Icons.chevron_right_rounded,
                      tooltip: 'Next',
                      onTap: () => _go(_index + 1),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: tooltip,
    onPressed: onTap,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.2),
      foregroundColor: Colors.white,
    ),
    icon: Icon(icon),
  );
}

/// Round category tiles with live counts ("All" first). Tap → Search.
class CategoryStrip extends StatelessWidget {
  const CategoryStrip({
    super.key,
    required this.events,
    required this.onTap,
    required this.onAll,
    this.padding = EdgeInsets.zero,
  });

  final List<EventModel> events;
  final ValueChanged<String> onTap;
  final VoidCallback onAll;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final e in events) {
      counts[e.category] = (counts[e.category] ?? 0) + 1;
    }
    final cats = [
      for (final c in EventCategories.all)
        if ((counts[c.id] ?? 0) > 0) c,
    ];
    if (cats.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return SizedBox(
      height: 64 + 34 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: padding,
        itemCount: cats.length + 1,
        separatorBuilder: (_, _) => AppSpacing.h8,
        itemBuilder: (_, i) => i == 0
            ? _CategoryTile(
                label: 'All',
                icon: Icons.apps_rounded,
                color: AppColors.primary,
                count: events.length,
                filled: true,
                tooltip: 'Browse all events',
                onTap: onAll,
              )
            : _CategoryTile(
                label: cats[i - 1].label,
                icon: cats[i - 1].icon,
                color: cats[i - 1].color,
                count: counts[cats[i - 1].id] ?? 0,
                tooltip: 'Browse ${cats[i - 1].label} events',
                onTap: () => onTap(cats[i - 1].id),
              ).staggered(i, axis: Axis.horizontal),
      ),
    );
  }
}

class _CategoryTile extends StatefulWidget {
  const _CategoryTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.count,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final IconData icon;
  final Color color;
  final int count;
  final String tooltip;
  final VoidCallback onTap;

  /// Solid Indigo tile ("All").
  final bool filled;

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = widget;
    return Tooltip(
      message: w.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AppPressable(
          onTap: w.onTap,
          semanticLabel: '${w.label}, ${w.count} events',
          child: SizedBox(
            width: 76,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.normal),
                      curve: AppMotion.enter,
                      width: 62,
                      height: 62,
                      transform: Matrix4.translationValues(
                        0,
                        _hover ? -3 : 0,
                        0,
                      ),
                      decoration: BoxDecoration(
                        color: w.filled
                            ? AppColors.primary
                            : w.color.withValues(alpha: _hover ? 0.2 : 0.12),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: w.filled || _hover
                            ? cleanShadow(context, raised: true)
                            : const [],
                      ),
                      child: Icon(
                        w.icon,
                        size: 26,
                        color: w.filled ? Colors.white : w.color,
                      ),
                    ),
                    Positioned(
                      top: -4,
                      right: -4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: AppRadius.brPill,
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          '${w.count}',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.micro.copyWith(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                AppSpacing.v8,
                Text(
                  w.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(
                    color: w.filled ? AppColors.primary : p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Square Indigo filter button with a count badge (Home + Search).
class FilterSquareButton extends StatelessWidget {
  const FilterSquareButton({super.key, required this.onTap, this.count = 0});

  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      backgroundColor: p.textPrimary,
      textColor: p.surface,
      child: Tooltip(
        message: 'Filters',
        child: Material(
          color: AppColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: const SizedBox.square(
              dimension: 50,
              child: Icon(Icons.tune_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}

/// Web Home right rail: quick numbers, today's agenda and interests.
class HomeSideRail extends StatelessWidget {
  const HomeSideRail({
    super.key,
    required this.events,
    required this.today,
    required this.user,
    required this.now,
  });

  final List<EventModel> events;
  final List<EventModel> today;
  final UserModel? user;
  final DateTime now;

  Widget _card(
    BuildContext context,
    String title,
    Widget child, {
    Widget? action,
  }) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyles.title.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          AppSpacing.v16,
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final free = events.where((e) => DiscoveryLogic.priceFor(user, e) == 0);
    final week = events.where((e) => DiscoveryLogic.isThisWeek(e, now));
    final tags = user?.interestTags ?? const <String>[];
    Widget stat(String label, int v, IconData icon, Color c) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: c),
          ),
          AppSpacing.h12,
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
          ),
          AnimatedCount(
            value: v,
            style: AppTextStyles.h3.copyWith(color: p.textPrimary),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          context,
          'At a glance',
          Column(
            children: [
              stat(
                'Upcoming events',
                events.length,
                Icons.event_rounded,
                AppColors.primary,
              ),
              stat(
                'This week',
                week.length,
                Icons.date_range_rounded,
                AppColors.info,
              ),
              stat(
                'Free to attend',
                free.length,
                Icons.money_off_rounded,
                AppColors.success,
              ),
            ],
          ),
        ).fadeInUp(),
        AppSpacing.v20,
        _card(
          context,
          'Today on campus',
          today.isEmpty
              ? Text(
                  'Nothing scheduled for today.',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                )
              : Column(
                  children: [
                    for (final e in today.take(5))
                      Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadius.brMd,
                          ),
                          onTap: () => openEvent(context, e),
                          leading: Container(
                            width: 58,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: e.isLiveAt(now)
                                  ? AppColors.success.withValues(alpha: 0.12)
                                  : p.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              e.isLiveAt(now)
                                  ? 'LIVE'
                                  : Formatters.time(e.startAt),
                              textAlign: TextAlign.center,
                              style: AppTextStyles.micro.copyWith(
                                color: e.isLiveAt(now)
                                    ? AppColors.success
                                    : AppColors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            e.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            e.venueName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ).fadeInUp(delay: AppMotion.stagger * 2),
        AppSpacing.v20,
        _card(
          context,
          'Your interests',
          tags.isEmpty
              ? Text(
                  'Add interests to get better picks.',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in tags)
                      SoftPill(
                        label: InterestTags.labelOf(t),
                        icon: InterestTags.byId(t)?.icon,
                        color: AppColors.primary,
                      ),
                  ],
                ),
          action: TextButton(
            onPressed: () => context.push(RouteNames.interests),
            child: Text(tags.isEmpty ? 'Add' : 'Edit'),
          ),
        ).fadeInUp(delay: AppMotion.stagger * 4),
      ],
    );
  }
}
