import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/event_categories.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/event_details_repository.dart';
import '../../../data/repositories/waitlist_repository.dart';
import '../../../data/services/eta_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_details_provider.dart';
import '../../../providers/my_waitlist_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../discovery/logic/discovery_logic.dart';
import '../../events/logic/event_form_logic.dart';
import '../../maps/widgets/leave_now_banner.dart';
import '../../shell/web_page.dart';
import '../../waitlist/logic/waitlist_logic.dart';
import '../../waitlist/widgets/waitlist_widgets.dart';
import '../logic/event_details_logic.dart';
import '../widgets/details_widgets.dart';

/// M06 — Event Details (`/event/:id`). Phone: rounded cover, title
/// block, info card, flat sections and a bottom booking sheet; a white
/// bar fades in on scroll. Web: banner, content + booking panel, footer.
class EventDetailsScreen extends StatelessWidget {
  const EventDetailsScreen({
    super.key,
    required this.eventId,
    this.initial,
    this.heroTag,
  });

  final String eventId;
  final EventModel? initial;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => EventDetailsProvider(
        eventId: eventId,
        auth: c.read<AuthProvider>(),
        repository: c.read<EventDetailsRepository?>(),
        initial: initial,
        eta: c.read<EtaService?>(),
        waitlistRepo: c.read<WaitlistRepository?>(),
        bookings: c.read<BookingRepository?>(),
        feedbackDays: c.read<SettingsProvider>().settings.feedbackWindowDays,
      )..start(),
      child: _DetailsView(heroTag: heroTag ?? 'event-cover-$eventId'),
    );
  }
}

class _DetailsView extends StatefulWidget {
  const _DetailsView({required this.heroTag});
  final String heroTag;

  @override
  State<_DetailsView> createState() => _DetailsViewState();
}

class _DetailsViewState extends State<_DetailsView> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _shareKey = GlobalKey();
  bool _collapsed = false;
  bool _bannerClosed = false;

  /// Scroll offset where the cover is gone (set by the phone layout).
  double _collapseAt = 240;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final c = _scroll.hasClients && _scroll.offset > _collapseAt;
    if (c != _collapsed) setState(() => _collapsed = c);
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _share(EventModel e) async {
    final text = EventDetailsLogic.shareText(e);
    if (!kIsWeb) {
      final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
      try {
        await SharePlus.instance.share(
          ShareParams(
            text: text,
            subject: e.title,
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size,
          ),
        );
        return;
      } catch (_) {
        // falls through to copy
      }
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      context.showToast('Event details copied', type: ToastType.success);
    }
  }

  bool _hasPoint(EventModel e) => e.venueLat != 0 || e.venueLng != 0;

  Future<void> _viewMap(EventModel e) async {
    await context.push(
      e.venueId.isNotEmpty
          ? RouteNames.venueMap(e.venueId, eventId: e.id)
          : RouteNames.eventPlaceMap(e.id),
    );
  }

  void _openGallery(EventModel e, int i) =>
      context.push(RouteNames.eventGallery(e.id, index: i), extra: e);

  void _openSpeaker(EventModel e, int i) =>
      context.push(RouteNames.speaker(e.id, speakerRouteId(e, i)), extra: e);

  Future<void> _allSpeakers(EventModel e, bool wide) {
    void open(BuildContext ctx, int i) {
      Navigator.of(ctx).pop();
      _openSpeaker(e, i);
    }

    if (!wide) {
      return AppBottomSheet.show<void>(
        context,
        title: "Who's Coming? (${e.speakers.length})",
        child: Builder(
          builder: (ctx) => SpeakerList(event: e, onOpen: (i) => open(ctx, i)),
        ),
      );
    }
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Who's Coming? (${e.speakers.length})",
                  style: AppTextStyles.h3.copyWith(
                    color: ctx.palette.textPrimary,
                  ),
                ),
                AppSpacing.v12,
                SpeakerList(event: e, onOpen: (i) => open(ctx, i)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _qa(EventModel e) => context.push(RouteNames.eventQa(e.id));

  // ───────────────────────── Waitlist (M09) ─────────────────────────

  bool get _wide =>
      WebFrameScope.active(context) || MediaQuery.sizeOf(context).width >= 900;

  Future<void> _joinWaitlist(EventDetailsProvider p, EventModel e) async {
    final tiers = WaitlistLogic.joinable(p.stocks);
    if (tiers.isEmpty) return;
    final settings = context.read<SettingsProvider>().settings;
    final joined = await showWaitlistPanel<bool>(
      context,
      title: 'Join Waitlist',
      wide: _wide,
      builder: (_) => JoinWaitlistForm(
        eventTitle: e.title,
        tiers: tiers,
        offerMinutes: WaitlistLogic.offerMinutes(settings.waitlistOfferMinutes),
        onJoin: p.joinWaitlist,
      ),
    );
    if (joined == true && mounted) {
      context.showToast(
        "You're on the waitlist — we'll notify you",
        type: ToastType.success,
      );
    }
  }

  Future<void> _waitlistStatus(EventDetailsProvider p) async {
    final w = p.waitlist;
    if (w == null) return;
    final leave = await showWaitlistPanel<bool>(
      context,
      title: 'Your Waitlist Place',
      wide: _wide,
      builder: (ctx) => WaitlistStatusPanel(
        entry: w,
        position: p.position,
        onOpenList: () {
          Navigator.of(ctx).pop(false);
          context.push(RouteNames.waitlist);
        },
        onLeave: () => Navigator.of(ctx).pop(true),
      ),
    );
    if (leave != true || !mounted) return;
    final ok = await AppDialog.destructive(
      context,
      title: 'Leave waitlist?',
      message: "You'll lose your place in the queue.",
      confirmLabel: 'Leave',
      icon: Icons.logout_rounded,
    );
    if (!ok || !mounted) return;
    try {
      await p.leaveWaitlist();
      if (mounted) {
        context.showToast('You left the waitlist', type: ToastType.success);
      }
    } on AppException catch (err) {
      if (mounted) context.showToast(err.message, type: ToastType.error);
    }
  }

  Future<void> _claim(EventDetailsProvider p) async {
    try {
      final r = await p.claimOffer();
      if (r == null || !mounted) return;
      final (id, confirmed) = r;
      unawaited(
        context.push(
          confirmed ? RouteNames.paymentResult(id) : RouteNames.payment(id),
        ),
      );
    } on AppException catch (err) {
      if (mounted) context.showToast(err.message, type: ToastType.error);
    }
  }

  /// Orange "Slot Available!" card while my offer runs.
  Widget? _offer(EventDetailsProvider p, EventModel e) {
    final w = p.waitlist;
    if (w == null || !w.isOfferActiveAt(p.now)) return null;
    return OfferCard(
      key: ValueKey('offer-${w.offerExpiresAt}'),
      item: WaitlistItem(entry: w, event: e),
      now: p.now,
      busy: p.waitBusy,
      onBook: () => _claim(p),
      onTimeout: () => setState(() {}),
    );
  }

  void _onCta(EventDetailsProvider p, EventModel e) {
    final cta = p.cta;
    if (cta == null) return;
    HapticFeedback.lightImpact();
    final b = p.booking;
    switch (cta.kind) {
      case CtaKind.book || CtaKind.free:
        context.push(RouteNames.eventBook(e.id), extra: e);
      case CtaKind.waitlist:
        _joinWaitlist(p, e);
      case CtaKind.waitlisted:
        _waitlistStatus(p);
      case CtaKind.claimOffer:
        _claim(p);
      case CtaKind.viewTicket when b != null:
        context.push(RouteNames.booking(b.id));
      case CtaKind.completePayment when b != null:
        context.push(RouteNames.payment(b.id));
      case CtaKind.rate:
        context.push(RouteNames.feedback(e.id), extra: e);
      default:
        break;
    }
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventDetailsProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final e = p.event;
        if (e == null) return _state(p, wide);
        return wide ? _web(p, e, c.maxWidth) : _phone(p, e, c.maxWidth);
      },
    );
  }

  Widget _state(EventDetailsProvider p, bool wide) {
    final role = context.read<AuthProvider>().role;
    final Widget body;
    if (p.unavailable) {
      body = EmptyState(
        icon: Icons.event_busy_rounded,
        title: 'Event not available',
        message:
            'This event was removed or is not open for students right now.',
        actionLabel: 'Back to Home',
        onAction: role == null
            ? null
            : () => context.go(RouteNames.homeFor(role)),
      );
    } else if (p.error case final err?) {
      body = ErrorState(message: err.message, onRetry: p.retry);
    } else {
      body = DetailsSkeleton(wide: wide);
    }
    return Scaffold(
      appBar: p.loading && !wide ? null : const AppAppBar(title: 'Event'),
      body: FadeSwitcher(
        child: KeyedSubtree(key: ValueKey(body.runtimeType), child: body),
      ),
    );
  }

  Widget? _leaveNow(EventDetailsProvider p, EventModel e) {
    if (_bannerClosed || !(p.booking?.isConfirmed ?? false)) return null;
    return LeaveNowBanner(
      startAt: e.startAt,
      travel: p.travel,
      onClose: () => setState(() => _bannerClosed = true),
    );
  }

  /// Date, venue, rating and price in one soft card ([columns] 1 or 2).
  Widget _infoCard(EventDetailsProvider p, EventModel e, {int columns = 1}) {
    final rating = EventDetailsLogic.rating(e);
    final price = p.price;
    final rows = <Widget>[
      DateTimeTile(event: e),
      VenueTile(
        event: e,
        onViewMap: e.venueId.isNotEmpty || _hasPoint(e)
            ? () => _viewMap(e)
            : null,
      ),
      if (rating != null) RatingTile(value: rating.$1, reviews: rating.$2),
      if (price != null) PriceTile(price: price),
    ];
    final divider = Divider(height: 1, color: context.palette.border);
    final Widget body;
    if (columns == 1) {
      body = Column(
        children: [
          for (final (i, r) in rows.indexed) ...[if (i > 0) divider, r],
        ],
      );
    } else {
      body = Column(
        children: [
          for (var i = 0; i < rows.length; i += 2) ...[
            if (i > 0) divider,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: rows[i]),
                AppSpacing.h24,
                Expanded(
                  child: i + 1 < rows.length
                      ? rows[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ],
      );
    }
    return DetailsCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: body,
    );
  }

  List<Widget> _content(
    EventDetailsProvider p,
    EventModel e, {
    required bool wide,
  }) => [
    if (e.galleryUrls.isNotEmpty)
      GalleryStrip(
        eventId: e.id,
        urls: e.galleryUrls,
        grid: wide,
        onOpen: (i) => _openGallery(e, i),
      ),
    if (e.speakers.isNotEmpty)
      SpeakersSection(
        event: e,
        grid: wide,
        onOpen: (i) => _openSpeaker(e, i),
        onViewAll: () => _allSpeakers(e, wide),
      ),
    QaPreviewCard(onOpen: () => _qa(e)),
    if (_hasPoint(e)) LocationCard(event: e, onOpen: () => _viewMap(e)),
    EventTags(event: e),
  ];

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(EventDetailsProvider p, EventModel e, double width) {
    final cta = p.cta;
    final top = MediaQuery.paddingOf(context).top;
    final heroH = (width * 0.92).clamp(280.0, 420.0) + top;
    _collapseAt = heroH - kToolbarHeight - top - 24;
    final dark = context.isDark;
    final children = <Widget>[
      _TitleBlock(event: e),
      ?eventStateBanner(e, p.now),
      ?_leaveNow(p, e),
      ?_offer(p, e),
      _infoCard(p, e),
      AvailabilityCard(stocks: p.stocks, ready: p.inventoryReady),
      if (!e.isFree) RefundPolicyCard(event: e),
      AboutCard(text: e.description),
      ..._content(p, e, wide: false),
    ];
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _collapsed && !dark
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: Stack(
          children: [
            CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: _PhoneHero(
                    event: e,
                    heroTag: widget.heroTag,
                    height: heroH,
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.xl,
                    AppSpacing.page,
                    AppSpacing.xxxl,
                  ),
                  sliver: SliverList.separated(
                    itemCount: children.length,
                    separatorBuilder: (_, _) => AppSpacing.v24,
                    itemBuilder: (_, i) => children[i].staggered(i),
                  ),
                ),
              ],
            ),
            _PhoneTopBar(
              title: e.title,
              collapsed: _collapsed,
              shareKey: _shareKey,
              onShare: () => _share(e),
            ),
          ],
        ),
      ),
      bottomNavigationBar: cta == null
          ? null
          : CtaBar(
              cta: cta,
              interested: DiscoveryLogic.interested(e),
              onPressed: () => _onCta(p, e),
            ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(EventDetailsProvider p, EventModel e, double width) {
    final split = width >= 1000;
    final panel = _BookingPanel(
      provider: p,
      event: e,
      shareKey: _shareKey,
      onCta: () => _onCta(p, e),
      onShare: () => _share(e),
      onViewMap: () => _viewMap(e),
      showSeats: split,
    );
    final main = <Widget>[
      ?eventStateBanner(e, p.now),
      ?_leaveNow(p, e),
      ?_offer(p, e),
      _infoCard(p, e, columns: split ? 2 : 1),
      if (!split) ...[
        panel,
        AvailabilityCard(stocks: p.stocks, ready: p.inventoryReady),
      ],
      if (!e.isFree) RefundPolicyCard(event: e),
      AboutCard(text: e.description),
      ..._content(p, e, wide: true),
    ];
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < main.length; i++) ...[
          if (i > 0) AppSpacing.v32,
          main[i].staggered(i + 1),
        ],
      ],
    );
    return Scaffold(
      body: WebPage(
        children: [
          _WebBanner(event: e, heroTag: widget.heroTag, width: width),
          AppSpacing.v32,
          if (!split)
            column
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: column),
                const SizedBox(width: 32),
                SizedBox(
                  width: 380,
                  child: panel.fadeInUp(delay: AppMotion.stagger * 2),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ───────────────────────── Phone pieces ─────────────────────────

/// Rounded cover with a slow zoom-in and a floating date chip.
class _PhoneHero extends StatelessWidget {
  const _PhoneHero({
    required this.event,
    required this.heroTag,
    required this.height,
  });

  final EventModel event;
  final String heroTag;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cat = EventCategories.byId(event.category);
    final Widget image = event.coverUrl.isEmpty
        ? DecoratedBox(
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
            ),
            child: Icon(
              cat.icon,
              size: 72,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          )
        : AppNetworkImage(url: event.coverUrl, memCacheWidth: 1200);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(32),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Hero(
                  tag: heroTag,
                  child: AppMotion.reduced(context)
                      ? image
                      : image.animate().scale(
                          begin: const Offset(1.08, 1.08),
                          end: const Offset(1, 1),
                          duration: 1400.ms,
                          curve: Curves.easeOutCubic,
                        ),
                ),
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, 0.3, 0.7, 1],
                        colors: [
                          Color(0x66000000),
                          Color(0x00000000),
                          Color(0x00000000),
                          Color(0x55000000),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: AppSpacing.page,
            bottom: AppSpacing.lg,
            child: Container(
              width: 60,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Text(
                    Formatters.monthShort(event.startAt),
                    style: AppTextStyles.micro.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  Text(
                    Formatters.dayNumber(event.startAt),
                    style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                  ),
                ],
              ),
            ).fadeInUp(delay: AppMotion.stagger * 3),
          ),
        ],
      ),
    );
  }
}

/// Back + share over the cover; turns into a white titled bar on scroll.
class _PhoneTopBar extends StatelessWidget {
  const _PhoneTopBar({
    required this.title,
    required this.collapsed,
    required this.shareKey,
    required this.onShare,
  });

  final String title;
  final bool collapsed;
  final GlobalKey shareKey;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = MediaQuery.paddingOf(context).top;
    final d = AppMotion.of(context, AppMotion.normal);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: AnimatedContainer(
        duration: d,
        curve: AppMotion.enter,
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          top + AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: collapsed ? p.surface : p.surface.withValues(alpha: 0),
          boxShadow: collapsed ? cleanShadow(context) : const [],
        ),
        child: Row(
          children: [
            CleanIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            AppSpacing.h12,
            Expanded(
              child: AnimatedOpacity(
                duration: d,
                opacity: collapsed ? 1 : 0,
                child: Text(
                  title,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            AppSpacing.h12,
            CleanIconButton(
              key: shareKey,
              icon: Icons.ios_share_rounded,
              tooltip: 'Share',
              onPressed: onShare,
            ),
          ],
        ),
      ),
    );
  }
}

/// Pills (category, level, audience), big title and the organizer.
class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cat = EventCategories.byId(e.category);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            PricePill(
              label: cat.label,
              color: AppColors.primary,
              icon: cat.icon,
            ),
            PricePill(
              label: EventFormLogic.levelLabel(e),
              color: AppColors.roleSuperAdmin,
            ),
            AudiencePill(event: e),
          ],
        ),
        AppSpacing.v12,
        Text(
          e.title,
          style: AppTextStyles.display.copyWith(color: p.textPrimary),
        ),
        if (e.organizerName.isNotEmpty) ...[
          AppSpacing.v12,
          Row(
            children: [
              AppAvatar(name: e.organizerName, size: 32),
              AppSpacing.h8,
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Organized by '),
                      TextSpan(
                        text: e.organizerName,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(color: p.textSecondary),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ───────────────────────── Web pieces ─────────────────────────

class _WebBanner extends StatelessWidget {
  const _WebBanner({
    required this.event,
    required this.heroTag,
    required this.width,
  });

  final EventModel event;
  final String heroTag;
  final double width;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final cat = EventCategories.byId(e.category);
    final height = (width * 0.3).clamp(300.0, 420.0);
    const glass = Color(0x33FFFFFF);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: heroTag,
              child: e.coverUrl.isEmpty
                  ? DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: AppColors.primaryGradient,
                      ),
                      child: Icon(
                        cat.icon,
                        size: 80,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    )
                  : AppNetworkImage(url: e.coverUrl, memCacheWidth: 1800),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.3, 1],
                  colors: [Color(0x00000000), Color(0xCC0F0D2E)],
                ),
              ),
            ),
            Positioned(
              left: AppSpacing.xxxl,
              right: AppSpacing.xxxl,
              bottom: AppSpacing.xxxl,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      SoftPill(
                        label: cat.label,
                        icon: cat.icon,
                        color: Colors.white,
                        background: glass,
                      ),
                      SoftPill(
                        label: EventFormLogic.levelLabel(e),
                        color: Colors.white,
                        background: glass,
                      ),
                    ],
                  ),
                  AppSpacing.v12,
                  Text(
                    e.title,
                    style: AppTextStyles.display.copyWith(
                      color: Colors.white,
                      fontSize: 40,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (e.organizerName.isNotEmpty) ...[
                    AppSpacing.v8,
                    Text(
                      'Organized by ${e.organizerName}',
                      style: AppTextStyles.body.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Right column on web: price, live seats, main button, share, summary.
class _BookingPanel extends StatelessWidget {
  const _BookingPanel({
    required this.provider,
    required this.event,
    required this.shareKey,
    required this.onCta,
    required this.onShare,
    required this.onViewMap,
    required this.showSeats,
  });

  final EventDetailsProvider provider;
  final EventModel event;
  final GlobalKey shareKey;
  final VoidCallback onCta;
  final VoidCallback onShare;
  final VoidCallback onViewMap;

  /// Live seats sit here only in the two-column layout.
  final bool showSeats;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final price = provider.price;
    final cta = provider.cta;
    Widget meta(IconData icon, String text, {VoidCallback? onTap}) => InkWell(
      onTap: onTap,
      borderRadius: AppRadius.brSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: p.textSecondary),
            AppSpacing.h12,
            Expanded(
              child: Text(
                text,
                style: AppTextStyles.body.copyWith(
                  color: onTap == null ? p.textPrimary : AppColors.primary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
    return DetailsCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (price != null) ...[
            Text(
              price.headline,
              style: AppTextStyles.h2.copyWith(color: p.textPrimary),
            ),
            if (price.youPay != null) ...[
              AppSpacing.v8,
              Align(
                alignment: Alignment.centerLeft,
                child: PricePill(
                  label: 'You pay: ${price.youPay}',
                  color: AppColors.primary,
                  icon: Icons.verified_rounded,
                ),
              ),
            ],
            AppSpacing.v20,
          ],
          if (showSeats) ...[
            AvailabilityCard(
              stocks: provider.stocks,
              ready: provider.inventoryReady,
            ),
            AppSpacing.v20,
          ],
          if (cta != null) ...[
            if (cta.note != null) ...[
              Text(
                cta.note!,
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              AppSpacing.v8,
            ],
            CtaButton(cta: cta, onPressed: onCta),
            AppSpacing.v12,
          ],
          Row(
            children: [
              InterestedCount(count: DiscoveryLogic.interested(e)),
              AppSpacing.h12,
              Expanded(
                child: PillButton(
                  key: shareKey,
                  label: 'Share',
                  icon: Icons.ios_share_rounded,
                  style: PillButtonStyle.soft,
                  height: 56,
                  onPressed: onShare,
                ),
              ),
            ],
          ),
          AppSpacing.v20,
          Divider(height: 1, color: p.border),
          AppSpacing.v12,
          meta(
            Icons.calendar_month_rounded,
            '${Formatters.dateWithDay(e.startAt)}\n'
            '${Formatters.timeRange(e.startAt, e.endAt)}',
          ),
          meta(
            Icons.location_on_outlined,
            e.venueName.isEmpty ? 'Venue to be announced' : e.venueName,
            onTap: e.venueId.isNotEmpty || e.venueLat != 0 || e.venueLng != 0
                ? onViewMap
                : null,
          ),
          if (e.organizerName.isNotEmpty)
            meta(Icons.person_outline_rounded, 'By ${e.organizerName}'),
        ],
      ),
    );
  }
}
