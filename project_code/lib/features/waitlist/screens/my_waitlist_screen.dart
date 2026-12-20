import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/waitlist_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/my_waitlist_provider.dart';
import '../../event_details/logic/event_details_logic.dart';
import '../../shell/web_page.dart';
import '../logic/waitlist_logic.dart';
import '../widgets/waitlist_widgets.dart';

/// M09 — My Waitlist (`/waitlist`): queue places with live offers.
/// Phone: two-tone header + filter pills + cards.
/// Web: KPIs + filter pills + card grid + footer.
class MyWaitlistScreen extends StatelessWidget {
  const MyWaitlistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => MyWaitlistProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<WaitlistRepository?>(),
        bookings: c.read<BookingRepository?>(),
      )..start(),
      child: const _WaitlistView(),
    );
  }
}

class _WaitlistView extends StatefulWidget {
  const _WaitlistView();

  @override
  State<_WaitlistView> createState() => _WaitlistViewState();
}

class _WaitlistViewState extends State<_WaitlistView> {
  static const _banner = "You'll be notified when a ticket becomes available";
  static const _filters = [
    (WaitlistView.waiting, 'Waiting'),
    (WaitlistView.offered, 'Offers'),
    (WaitlistView.expired, 'Expired'),
  ];

  /// null = All.
  WaitlistView? _filter;

  // ───────────────────────── Actions ─────────────────────────

  void _view(WaitlistItem i) => context.push(
    RouteNames.event(i.event.id),
    extra: EventDetailsArgs(event: i.event),
  );

  Future<void> _leave(MyWaitlistProvider p, WaitlistItem i) async {
    final pos = i.position;
    final ok = await AppDialog.destructive(
      context,
      title: 'Leave waitlist?',
      message: pos == null
          ? "You'll lose your place in the queue."
          : "You'll lose your place (#$pos) in the queue.",
      confirmLabel: 'Leave',
      icon: Icons.logout_rounded,
    );
    if (!ok || !mounted) return;
    await _run(() => p.leave(i), 'You left the waitlist');
  }

  Future<void> _book(MyWaitlistProvider p, WaitlistItem i) async {
    HapticFeedback.mediumImpact();
    try {
      final r = await p.claim(i);
      if (r == null || !mounted) return;
      final (id, confirmed) = r;
      await context.push(
        confirmed ? RouteNames.paymentResult(id) : RouteNames.payment(id),
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) context.showToast(done, type: ToastType.success);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _card(MyWaitlistProvider p, WaitlistItem i) {
    final busy = p.busyKey == i.key;
    final now = p.now;
    final Widget card = switch (WaitlistLogic.view(i.entry, now)) {
      WaitlistView.offered => OfferCard(
        item: i,
        now: now,
        busy: busy,
        onBook: () => _book(p, i),
        onTimeout: () => p.offerTimedOut(i),
      ),
      WaitlistView.waiting => WaitlistCard(
        item: i,
        now: now,
        busy: busy,
        onView: () => _view(i),
        onLeave: () => _leave(p, i),
      ),
      WaitlistView.expired => ExpiredOfferCard(
        item: i,
        busy: busy,
        onRemove: () => _run(() => p.leave(i), 'Removed'),
        onRejoin: () => _run(() => p.rejoin(i), "You're back in the queue"),
      ),
    };
    return AnimatedSwitcher(
      key: ValueKey(i.key),
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(a),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(WaitlistLogic.view(i.entry, now)),
        child: card,
      ),
    );
  }

  int _count(MyWaitlistProvider p, WaitlistView v) =>
      p.items.where((i) => WaitlistLogic.view(i.entry, p.now) == v).length;

  List<WaitlistItem> _shown(MyWaitlistProvider p) {
    final f = _filter;
    if (f == null) return p.items;
    return [
      for (final i in p.items)
        if (WaitlistLogic.view(i.entry, p.now) == f) i,
    ];
  }

  List<PillChoice<WaitlistView?>> _choices(MyWaitlistProvider p) => [
    const PillChoice(null, 'All'),
    for (final (v, label) in _filters)
      PillChoice(v, label, count: _count(p, v)),
  ];

  /// Loading / error / empty, or null when there are cards.
  Widget? _state(MyWaitlistProvider p) {
    if (p.loading) {
      return const ShimmerList(
        itemCount: 3,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (p.error case final e?) {
      return ErrorState(message: e.message, onRetry: p.refresh);
    }
    if (p.items.isEmpty) {
      return WaitlistEmpty(
        onBrowse: () => context.go(RouteNames.studentExplore),
      ).fadeInUp();
    }
    if (_shown(p).isEmpty) {
      return EmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: 'Nothing here right now',
        message: 'No places match this filter.',
        compact: true,
        actionLabel: 'Show all',
        onAction: () => setState(() => _filter = null),
      ).fadeInUp();
    }
    return null;
  }

  Widget _countLine(MyWaitlistProvider p) {
    final pal = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.hourglass_top_rounded,
          size: 18,
          color: AppColors.primary,
        ),
        AppSpacing.h8,
        Flexible(
          child: AnimatedCount(
            value: p.items.length,
            suffix: p.items.length == 1 ? ' place' : ' places',
            style: AppTextStyles.bodyMedium.copyWith(color: pal.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _switcher(MyWaitlistProvider p, Widget child) => AnimatedSwitcher(
    duration: AppMotion.of(context, AppMotion.normal),
    switchInCurve: AppMotion.enter,
    switchOutCurve: AppMotion.exit,
    transitionBuilder: (c, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.03),
          end: Offset.zero,
        ).animate(a),
        child: c,
      ),
    ),
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [...previous, ?current],
    ),
    child: KeyedSubtree(key: ValueKey('$_filter-${p.loading}'), child: child),
  );

  Widget _grid(MyWaitlistProvider p, int columns) {
    final items = _shown(p);
    const gap = AppSpacing.lg;
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (n, i) in items.indexed) ...[
            if (n > 0) AppSpacing.v16,
            _card(p, i).staggered(n),
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - gap * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (n, i) in items.indexed)
                  SizedBox(width: w, child: _card(p, i).staggered(n)),
              ],
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(MyWaitlistProvider p) {
    final canPop = context.canPop();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: p.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.huge,
            ),
            children: [
              Row(
                children: [
                  if (canPop) ...[
                    CleanIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Back',
                      onPressed: () => context.pop(),
                    ),
                    AppSpacing.h12,
                  ],
                  const Expanded(
                    child: TwoToneTitle(main: 'My', soft: 'Waitlist'),
                  ),
                ],
              ).fadeInUp(),
              AppSpacing.v20,
              if (p.items.isNotEmpty) ...[
                PillChipBar<WaitlistView?>(
                  choices: _choices(p),
                  selected: _filter,
                  onSelected: (v) => setState(() => _filter = v),
                ).fadeInUp(delay: AppMotion.stagger),
                AppSpacing.v16,
                _countLine(p),
                AppSpacing.v12,
              ],
              const InfoBanner(
                icon: Icons.notifications_active_outlined,
                message: _banner,
              ).fadeInUp(delay: AppMotion.stagger),
              AppSpacing.v16,
              _switcher(p, _state(p) ?? _grid(p, 1)),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _kpis(MyWaitlistProvider p) {
    final tiles = [
      StatCard(
        label: 'In queue',
        value: _count(p, WaitlistView.waiting),
        icon: Icons.hourglass_top_rounded,
        color: AppColors.primary,
      ),
      StatCard(
        label: 'Seats offered',
        value: p.offers,
        icon: Icons.bolt_rounded,
        color: AppColors.accent,
      ),
      StatCard(
        label: 'Expired offers',
        value: _count(p, WaitlistView.expired),
        icon: Icons.timer_off_outlined,
        color: AppColors.error,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth >= 700 ? 3 : 1;
        const gap = AppSpacing.lg;
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (n, t) in tiles.indexed)
              SizedBox(width: w, child: t.staggered(n)),
          ],
        );
      },
    );
  }

  Widget _web(MyWaitlistProvider p) {
    return Scaffold(
      appBar: AppAppBar(
        title: 'My Waitlist',
        actions: [
          CleanIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Refresh (R)',
            onPressed: p.refresh,
          ),
        ],
      ),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyR): () => p.refresh(),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 1100
                  ? 3
                  : box.maxWidth >= 700
                  ? 2
                  : 1;
              return WebPage(
                children: [
                  if (!p.loading && p.items.isNotEmpty) ...[
                    _kpis(p),
                    AppSpacing.v24,
                  ],
                  const InfoBanner(
                    icon: Icons.notifications_active_outlined,
                    message: _banner,
                  ).fadeInUp(),
                  AppSpacing.v24,
                  if (p.items.isNotEmpty) ...[
                    Row(
                      children: [
                        Expanded(
                          child: PillChipBar<WaitlistView?>(
                            choices: _choices(p),
                            selected: _filter,
                            onSelected: (v) => setState(() => _filter = v),
                          ),
                        ),
                        AppSpacing.h16,
                        _countLine(p),
                      ],
                    ).fadeInUp(delay: AppMotion.stagger),
                    AppSpacing.v24,
                  ],
                  _switcher(p, _state(p) ?? _grid(p, cols)),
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
    final p = context.watch<MyWaitlistProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return wide ? _web(p) : _phone(p);
      },
    );
  }
}
