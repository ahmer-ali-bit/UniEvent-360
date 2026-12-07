import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/repositories/ticket_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/my_tickets_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../feedback/logic/feedback_logic.dart';
import '../../shell/web_page.dart';
import '../logic/ticket_logic.dart';
import '../widgets/ticket_widgets.dart';

/// M08 — Student "Tickets" tab: Upcoming / Past / Cancelled wallet.
/// M11 — "Rate" chip on attended events inside the feedback window.
/// Phone: two-tone header + pill tabs + ticket cards.
/// Web: header with search + pill tabs + card grid + footer.
class MyTicketsScreen extends StatelessWidget {
  const MyTicketsScreen({super.key, this.clock});

  /// Tests pin the clock so a wallet badge cannot depend on the real time
  /// of day (the fixtures are shifted whole days ahead).
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => MyTicketsProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<TicketRepository?>(),
        clock: clock,
      )..start(),
      child: const _TicketsView(),
    );
  }
}

class _TicketsView extends StatefulWidget {
  const _TicketsView();

  @override
  State<_TicketsView> createState() => _TicketsViewState();
}

class _TicketsViewState extends State<_TicketsView> {
  static const _hint = 'Search event, venue or booking ID';
  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
  ];

  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggleSearch(MyTicketsProvider p) {
    setState(() => _searching = !_searching);
    if (!_searching) {
      _search.clear();
      p.search('');
    }
  }

  Future<void> _open(MyTicketsProvider p, TicketGroup g) async {
    await context.push(RouteNames.ticket(g.first.ticketId));
    if (mounted) await p.refresh();
  }

  void _openOrder(BookingModel b) => context.push(RouteNames.payment(b.id));

  void _openWaitlist() => context.push(RouteNames.waitlist);

  bool _onScroll(MyTicketsProvider p, ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical &&
        n.metrics.extentAfter < 400 &&
        p.hasMore &&
        !p.loadingMore) {
      p.loadMore();
    }
    return false;
  }

  // ───────────────────────── Shared pieces ─────────────────────────

  Widget _tabs(MyTicketsProvider p) => PillChipBar<TicketTab>(
    choices: [
      for (final t in TicketTab.values)
        PillChoice(t, t.label, count: p.countOf(t)),
    ],
    selected: p.tab,
    onSelected: p.setTab,
  );

  /// Offline banner (every tab) + open orders (Upcoming only).
  List<Widget> _top(MyTicketsProvider p, bool online) => [
    if (!online)
      const InfoBanner(
        type: BannerType.warning,
        icon: Icons.cloud_off_rounded,
        message: 'Offline — showing saved tickets',
      ),
    if (p.tab == TicketTab.upcoming)
      for (final b in p.orders)
        OpenOrderCard(
          key: ValueKey(b.id),
          booking: b,
          onTap: () => _openOrder(b),
          onExpired: () => setState(() {}),
        ),
  ];

  /// Loading / error / empty, or null when there are cards.
  Widget? _state(MyTicketsProvider p) {
    if (p.loading) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (p.error case final e?) {
      return ErrorState(message: e.message, onRetry: p.refresh);
    }
    if (p.groups.isEmpty) {
      return TicketsEmpty(
        tab: p.tab,
        searching: p.query.isNotEmpty,
        onBrowse: p.tab == TicketTab.upcoming
            ? () => context.go(RouteNames.studentExplore)
            : null,
      );
    }
    return null;
  }

  Widget _card(MyTicketsProvider p, TicketGroup g) {
    final e = p.eventOf(g.first.eventId);
    final days = context.read<SettingsProvider?>()?.settings.feedbackWindowDays;
    final rate =
        e != null &&
        days != null &&
        FeedbackLogic.canOffer(g.tickets, e, p.now, days);
    return TicketGroupCard(
      key: ValueKey(g.bookingId),
      group: g,
      event: e,
      badge: TicketLogic.groupBadge(g, e, p.now),
      onTap: () => _open(p, g),
      onRate: rate
          ? () => context.push(RouteNames.feedback(e.id), extra: e)
          : null,
    );
  }

  Widget _footer(MyTicketsProvider p) {
    if (p.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: AppLoader(),
      );
    }
    return const SizedBox(height: AppSpacing.xl);
  }

  Widget _grid(MyTicketsProvider p, int columns) {
    const gap = AppSpacing.lg;
    final groups = p.groups;
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, g) in groups.indexed) ...[
            if (i > 0) AppSpacing.v16,
            _card(p, g).staggered(i),
          ],
          _footer(p),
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
                for (final (i, g) in groups.indexed)
                  SizedBox(width: w, child: _card(p, g).staggered(i)),
              ],
            ),
            _footer(p),
          ],
        );
      },
    );
  }

  Widget _switcher(MyTicketsProvider p, Widget child) => AnimatedSwitcher(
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
    child: KeyedSubtree(key: ValueKey('${p.tab}-${p.loading}'), child: child),
  );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(MyTicketsProvider p, bool online) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) => _onScroll(p, n),
          child: RefreshIndicator(
            onRefresh: p.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                AppSpacing.huge,
              ),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: TwoToneTitle(main: 'My', soft: 'Tickets'),
                    ),
                    AppSpacing.h8,
                    CleanIconButton(
                      icon: _searching
                          ? Icons.close_rounded
                          : Icons.search_rounded,
                      tooltip: _searching ? 'Close search' : 'Search tickets',
                      onPressed: () => _toggleSearch(p),
                    ),
                    AppSpacing.h8,
                    CleanIconButton(
                      icon: Icons.hourglass_top_rounded,
                      tooltip: 'My Waitlist',
                      onPressed: _openWaitlist,
                    ),
                  ],
                ).fadeInUp(),
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.normal),
                  curve: AppMotion.emphasized,
                  alignment: Alignment.topCenter,
                  child: _searching
                      ? Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.lg),
                          child: AppSearchBar(
                            controller: _search,
                            autofocus: true,
                            hint: _hint,
                            debounce: const Duration(milliseconds: 250),
                            onChanged: p.search,
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                AppSpacing.v20,
                _tabs(p).fadeInUp(delay: AppMotion.stagger),
                AppSpacing.v16,
                for (final w in _top(p, online)) ...[
                  w.fadeInUp(),
                  AppSpacing.v12,
                ],
                _switcher(p, _state(p) ?? _grid(p, 1)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(MyTicketsProvider p, bool online) {
    final top = _top(p, online);
    return Scaffold(
      body: CallbackShortcuts(
        bindings: {
          for (final t in TicketTab.values)
            SingleActivator(_digits[t.index]): () => p.setTab(t),
          const SingleActivator(LogicalKeyboardKey.keyR): () => p.refresh(),
        },
        child: Focus(
          autofocus: true,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) => _onScroll(p, n),
            child: LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 1100
                    ? 3
                    : box.maxWidth >= 700
                    ? 2
                    : 1;
                return WebPage(
                  children: [
                    WebPageHeader(
                      main: 'My',
                      soft: 'Tickets',
                      subtitle:
                          'Your QR tickets — open one and show it at the '
                          'gate. Press 1–3 to switch tabs.',
                      actions: [
                        SizedBox(
                          width: 300,
                          child: AppSearchBar(
                            controller: _search,
                            hint: _hint,
                            debounce: const Duration(milliseconds: 250),
                            onChanged: p.search,
                          ),
                        ),
                        PillButton(
                          label: 'My Waitlist',
                          icon: Icons.hourglass_top_rounded,
                          style: PillButtonStyle.soft,
                          height: 46,
                          onPressed: _openWaitlist,
                        ),
                        CleanIconButton(
                          icon: Icons.refresh_rounded,
                          tooltip: 'Refresh (R)',
                          onPressed: p.refresh,
                        ),
                      ],
                    ),
                    AppSpacing.v24,
                    _tabs(p).fadeInUp(delay: AppMotion.stagger),
                    AppSpacing.v24,
                    if (top.isNotEmpty) ...[
                      Wrap(
                        spacing: AppSpacing.lg,
                        runSpacing: AppSpacing.lg,
                        children: [
                          for (final w in top)
                            SizedBox(width: 380, child: w.fadeInUp()),
                        ],
                      ),
                      AppSpacing.v24,
                    ],
                    _switcher(p, _state(p) ?? _grid(p, cols)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<MyTicketsProvider>();
    final online = context.watch<ConnectivityProvider>().isOnline;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return wide ? _web(p, online) : _phone(p, online);
      },
    );
  }
}
