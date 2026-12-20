import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../data/services/qr_crypto_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_bookings_provider.dart';
import '../../approvals/widgets/approval_widgets.dart';
import '../../booking/widgets/ticket_actions.dart';
import '../logic/inventory_logic.dart';
import '../widgets/inventory_widgets.dart';

/// M20 — All Bookings of one event (`/o/event/:id/bookings`).
class EventBookingsScreen extends StatelessWidget {
  const EventBookingsScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => EventBookingsProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<InventoryRepository?>(),
        eventId: eventId,
        initial: initial,
      )..start(),
      child: const _BookingsView(),
    );
  }
}

class _BookingsView extends StatefulWidget {
  const _BookingsView();

  @override
  State<_BookingsView> createState() => _BookingsViewState();
}

class _BookingsViewState extends State<_BookingsView> {
  final _search = TextEditingController();
  bool _searching = false;

  EventBookingsProvider get _b => context.read<EventBookingsProvider>();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching) {
      _search.clear();
      _b.setQuery('');
    }
  }

  Future<void> _act(BookingModel b, BookingAction a, bool wide) async {
    switch (a) {
      case BookingAction.details:
        await _details(b, wide);
      case BookingAction.refund:
        final done = await context.push<bool>(RouteNames.organizerRefund(b.id));
        if (done == true && mounted) await _b.reload();
      case BookingAction.resend:
        await _resend(b);
      case BookingAction.cancel:
        await _cancel(b);
    }
  }

  Future<void> _details(BookingModel b, bool wide) {
    final tickets = _b.tickets(b);
    return showInventoryPanel<void>(
      context,
      wide: wide,
      title: 'Booking Details',
      builder: (_) => FutureBuilder<List<TicketModel>>(
        future: tickets,
        builder: (_, snap) => BookingDetailsView(
          booking: b,
          tickets: snap.hasError ? const [] : snap.data,
        ),
      ),
    );
  }

  /// App account → notification again; no account → the PDF to share.
  Future<void> _resend(BookingModel b) async {
    final q = _b;
    try {
      if (b.userId != null) {
        await q.resend(b);
        if (mounted) {
          context.showToast(
            'Ticket sent to ${b.holderName}\'s app',
            type: ToastType.success,
          );
        }
        return;
      }
      final qr = QrCryptoService.fromConfig();
      if (qr == null) {
        context.showToast('QR keys are missing', type: ToastType.error);
        return;
      }
      final tickets = [
        for (final t in await q.tickets(b))
          if (t.isActive) t,
      ];
      if (!mounted) return;
      await saveTicketPdf(
        context,
        booking: b,
        tickets: tickets,
        qr: [for (final t in tickets) qr.encode(t.ticketId, t.eventId)],
        endAt: q.event?.endAt,
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _cancel(BookingModel b) async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Cancel this booking?',
      message: b.total - b.refundedAmount > 0
          ? 'The tickets stop working and the seats go back on sale. No '
                'money is returned — use Refund to give money back.'
          : 'The tickets stop working and the seats go back on sale.',
      confirmLabel: 'Cancel Booking',
      cancelLabel: 'Keep',
    );
    if (!ok || !mounted) return;
    try {
      await _b.cancel(b, 'Cancelled by the organizer');
      if (mounted) {
        context.showToast('Booking cancelled', type: ToastType.success);
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _menu(EventBookingsProvider q, BookingModel b, bool wide) =>
      BookingMenu(
        booking: b,
        canRefund: q.canRefund(b),
        busy: q.isBusy(b.id),
        onSelected: (a) => _act(b, a, wide),
      );

  Widget _chips(EventBookingsProvider q) => PillChipBar<BookingFilter>(
    choices: [for (final f in BookingFilter.values) PillChoice(f, f.label)],
    selected: q.filter,
    onSelected: q.setFilter,
  );

  Widget _searchField(EventBookingsProvider q) => AppSearchBar(
    controller: _search,
    autofocus: _searching,
    hint: 'Name, roll number or code',
    debounce: Duration.zero,
    onChanged: q.setQuery,
  );

  Widget _summary(EventBookingsProvider q) {
    final p = context.palette;
    final s = q.summary;
    Widget half(IconData icon, Color color, Widget value, String label) => Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: AppRadius.brMd,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              value,
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
    final style = AppTextStyles.h3.copyWith(color: p.textPrimary);
    Widget count(int? v, {bool money = false}) => v == null
        ? const SkeletonBox(width: 64, height: 22)
        : AnimatedCount(
            value: v,
            style: style,
            formatter: money ? Formatters.currency : null,
          );
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Expanded(
            child: half(
              Icons.people_outline_rounded,
              AppColors.primary,
              count(s?.count),
              'bookings',
            ),
          ),
          Container(
            width: 1,
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            color: p.border,
          ),
          Expanded(
            child: half(
              Icons.account_balance_wallet_outlined,
              AppColors.accent,
              count(s?.amount, money: true),
              q.filter.showsRefunds ? 'refunded' : 'collected',
            ),
          ),
        ],
      ),
    );
  }

  Widget? _state(EventBookingsProvider q) {
    if (q.error case final err? when q.items.isEmpty) {
      return ErrorState(message: err.message, onRetry: q.reload);
    }
    if (!q.loaded) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (q.items.isEmpty) {
      return EmptyState(
        icon: Icons.receipt_long_outlined,
        title: q.query.isEmpty ? 'No bookings yet' : 'No matches',
        message: q.query.isEmpty
            ? 'Bookings for this filter appear here.'
            : 'Try another name, roll number or code.',
      );
    }
    return null;
  }

  Widget _footer(EventBookingsProvider q) {
    final p = context.palette;
    if (q.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: AppLoader(),
      );
    }
    if (q.hasMore) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: Center(
          child: PillButton(
            label: 'Load more',
            style: PillButtonStyle.soft,
            onPressed: q.loadMore,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: Text(
          'End of list',
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ),
    );
  }

  bool _onScroll(EventBookingsProvider q, ScrollNotification n) {
    if (n.metrics.extentAfter < 400 && q.hasMore && !q.loadingMore) {
      q.loadMore();
    }
    return false;
  }

  Widget _switcher(Widget child, Object key) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 300),
    switchInCurve: Curves.easeOutCubic,
    child: KeyedSubtree(key: ValueKey(key), child: child),
  );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(EventBookingsProvider q) {
    final state = _state(q);
    final items = q.items;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.sm,
          ),
          child: CleanHeader(
            main: 'All',
            soft: 'Bookings',
            subtitle: q.event?.title,
            actions: [
              CleanIconButton(
                icon: _searching ? Icons.close_rounded : Icons.search_rounded,
                tooltip: _searching ? 'Close search' : 'Search',
                onPressed: _toggleSearch,
              ),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) => _onScroll(q, n),
            child: RefreshIndicator(
              onRefresh: q.reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.huge,
                ),
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    child: _searching
                        ? Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: _searchField(q),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  _chips(q),
                  AppSpacing.v12,
                  _summary(q).fadeInUp(),
                  AppSpacing.v12,
                  _switcher(
                    state ??
                        Column(
                          children: [
                            for (final (i, b) in items.indexed) ...[
                              if (i > 0) AppSpacing.v12,
                              BookingTile(
                                key: ValueKey(b.id),
                                booking: b,
                                menu: _menu(q, b, false),
                                onTap: () => _details(b, false),
                              ).staggered(i),
                            ],
                            _footer(q),
                          ],
                        ),
                    '${q.filter}-${state == null}',
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _table(EventBookingsProvider q) {
    final p = context.palette;
    return CleanCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: AppRadius.brLg,
        child: ApprovalTable(
          columns: const [
            ('Student', 4),
            ('Tier', 2),
            ('Qty × Price', 2),
            ('Channel', 2),
            ('Status', 2),
            ('Booked', 2),
            ('', 0),
          ],
          rows: [
            for (final b in q.items)
              (
                key: ValueKey(b.id),
                onTap: () => _details(b, true),
                cells: [
                  Row(
                    children: [
                      AppAvatar(name: b.holderName, size: 32),
                      AppSpacing.h12,
                      Expanded(
                        child: ApprovalTable.text(
                          context,
                          b.holderName,
                          b.holderRoll ?? b.bookingCode,
                        ),
                      ),
                    ],
                  ),
                  ApprovalTable.text(context, b.tierName),
                  ApprovalTable.text(
                    context,
                    '${b.quantity} × '
                    '${Formatters.currency(b.unitPrice, freeLabel: true)}',
                  ),
                  Row(
                    children: [
                      Icon(channelOf(b).$1, size: 16, color: p.textSecondary),
                      AppSpacing.h4,
                      Flexible(
                        child: ApprovalTable.text(context, channelOf(b).$2),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: bookingStatusPill(b),
                  ),
                  ApprovalTable.text(
                    context,
                    Formatters.relative(b.createdAt),
                    null,
                    p.textSecondary,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _menu(q, b, true),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _web(EventBookingsProvider q) {
    final p = context.palette;
    final state = _state(q);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) => _onScroll(q, n),
      child: RefreshIndicator(
        onRefresh: q.reload,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'All bookings',
                        style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                      ),
                      AppSpacing.v4,
                      Text(
                        q.event?.title ?? '',
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 320, child: _searchField(q)),
                AppSpacing.h12,
                CleanIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh',
                  onPressed: q.reload,
                ),
              ],
            ),
            AppSpacing.v20,
            Row(
              children: [
                Expanded(child: _chips(q)),
                AppSpacing.h24,
                SizedBox(width: 420, child: _summary(q)),
              ],
            ),
            AppSpacing.v20,
            _switcher(
              state ?? Column(children: [_table(q), _footer(q)]),
              '${q.filter}-${state == null}',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = context.watch<EventBookingsProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(q) : _phone(q)),
        );
      },
    );
  }
}
