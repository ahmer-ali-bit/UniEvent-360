import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/event_details_repository.dart';
import '../../../data/repositories/ticket_repository.dart';
import '../../../data/services/qr_crypto_service.dart';
import '../../../providers/booking_view_provider.dart';
import '../../booking/logic/booking_logic.dart';
import '../../booking/widgets/booking_widgets.dart';
import '../../booking/widgets/ticket_actions.dart';
import '../../shell/web_page.dart';
import '../../events/logic/refund_policy.dart';
import '../logic/ticket_logic.dart';
import '../widgets/ticket_widgets.dart';

/// M08 — Ticket Details (`/ticket/:ticketId`): one seat's QR pass (swipe
/// for the other seats), stamps for used / cancelled, PDF, calendar,
/// share and self-cancel with refund.
class TicketDetailScreen extends StatelessWidget {
  const TicketDetailScreen({
    super.key,
    required this.ticketId,
    this.clock,
  });

  final String ticketId;

  /// Tests pin the clock: the badge ("Confirmed" / "Live now" / "Missed")
  /// and the cancel window both depend on it.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => BookingViewProvider(
        bookings: c.read<BookingRepository?>(),
        details: c.read<EventDetailsRepository?>(),
        ticketId: ticketId,
        qr: QrCryptoService.fromConfig(),
        wallet: c.read<TicketRepository?>(),
        clock: clock,
      )..start(),
      child: _DetailView(ticketId: ticketId),
    );
  }
}

class _DetailView extends StatefulWidget {
  const _DetailView({required this.ticketId});

  final String ticketId;

  @override
  State<_DetailView> createState() => _DetailViewState();
}

class _DetailViewState extends State<_DetailView> {
  static const _bannerH = 180.0;
  final _shareKey = GlobalKey();
  PageController? _pages;
  int _page = 0;
  bool _pdfBusy = false;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  PageController _controller(List<TicketModel> tickets) {
    final existing = _pages;
    if (existing != null) return existing;
    final i = tickets.indexWhere((t) => t.ticketId == widget.ticketId);
    _page = i < 0 ? 0 : i;
    return _pages = PageController(initialPage: _page);
  }

  void _step(int delta, int count) {
    final next = (_page + delta).clamp(0, count - 1);
    if (next == _page) return;
    _pages?.animateToPage(
      next,
      duration: AppMotion.normal,
      curve: AppMotion.emphasized,
    );
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _pdf(
    BookingViewProvider v,
    BookingModel b,
    TicketModel t,
  ) async {
    setState(() => _pdfBusy = true);
    await saveTicketPdf(
      context,
      booking: b,
      tickets: [t],
      qr: [v.qrFor(t)],
      endAt: v.event?.endAt,
    );
    if (mounted) setState(() => _pdfBusy = false);
  }

  Future<void> _calendar(BookingViewProvider v, BookingModel b, TicketModel t) {
    final start = v.event?.startAt ?? b.eventStartAt;
    return addTicketToCalendar(
      context,
      title: b.eventTitle,
      start: start,
      end: v.event?.endAt ?? start.add(const Duration(hours: 2)),
      venue: b.venueName,
      details: 'Ticket ${TicketLogic.displayId(t, b.quantity)} · ${t.tierName}',
    );
  }

  Future<void> _cancel(BookingViewProvider v, TicketModel t) async {
    final (ok, why) = v.cancelState(t);
    if (!ok) {
      context.showToast(why ?? 'Cannot cancel', type: ToastType.warning);
      return;
    }
    final yes = await AppDialog.confirm(
      context,
      title: 'Cancel this ticket?',
      message: t.price > 0
          ? 'You will receive a full refund of '
                '${Formatters.currency(t.price)} to your original payment '
                'method.'
          : 'Your seat will be released for someone else.',
      confirmLabel: 'Yes, Cancel',
      cancelLabel: 'No, Keep It',
      icon: Icons.priority_high_rounded,
      color: AppColors.error,
    );
    if (!yes || !mounted) return;
    final lastSeat = !v.tickets.any(
      (x) => x.ticketId != t.ticketId && x.isActive,
    );
    try {
      final refund = await v.cancel(t);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      if (lastSeat) onTicketsReleased(context, t.eventId);
      context.showToast(
        refund > 0
            ? 'Ticket cancelled — ${Formatters.currency(refund)} refunded'
            : 'Ticket cancelled — seat released',
        type: ToastType.success,
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final v = context.watch<BookingViewProvider>();
    final b = v.booking;
    if (b == null || (v.ticketsReady && v.tickets.isEmpty)) {
      return _plain(
        v.loading || (b != null && !v.ticketsReady)
            ? const AppLoader()
            : v.error != null
            ? ErrorState(message: v.error!.message, onRetry: v.retry)
            : const EmptyState(
                icon: Icons.confirmation_number_outlined,
                title: 'Ticket not found',
                message: 'This ticket no longer exists.',
              ),
      );
    }
    if (!b.isConfirmed && b.refund == null) {
      return _plain(
        EmptyState(
          icon: b.isPending
              ? Icons.hourglass_top_rounded
              : Icons.confirmation_number_outlined,
          title: b.isPending ? 'Payment under review' : 'No ticket yet',
          message: b.isPending
              ? 'Your ticket appears here once the organizer approves.'
              : 'This booking is not confirmed.',
          actionLabel: 'View status',
          onAction: () =>
              context.pushReplacement(RouteNames.paymentResult(b.id)),
        ),
      );
    }
    if (!v.ticketsReady) return _plain(const AppLoader());
    final tickets = v.tickets;
    final pages = _controller(tickets);
    final t = tickets[_page.clamp(0, tickets.length - 1)];
    return LayoutBuilder(
      builder: (context, c) => bookingWide(context, c)
          ? _web(v, b, tickets, t, pages)
          : _phone(v, b, tickets, t, pages),
    );
  }

  Widget _plain(Widget body) => Scaffold(
    appBar: const AppAppBar(title: 'Ticket Details', centerTitle: true),
    body: body,
  );

  Widget _shareButton(BookingModel b) => CleanIconButton(
    key: _shareKey,
    icon: Icons.ios_share_rounded,
    tooltip: 'Share ticket',
    onPressed: () => shareTicket(context, b, _shareKey),
  );

  Widget _phone(
    BookingViewProvider v,
    BookingModel b,
    List<TicketModel> tickets,
    TicketModel t,
    PageController pages,
  ) {
    final canPop = context.canPop();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.page,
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
                  child: TwoToneTitle(main: 'Ticket', soft: 'Details'),
                ),
                AppSpacing.h8,
                _shareButton(b),
              ],
            ).fadeInUp(),
            AppSpacing.v20,
            _pass(v, b, tickets, t, pages).fadeInUp(),
            AppSpacing.v16,
            _actions(v, b, t),
            if (_policy(v, t) case final note?) ...[
              AppSpacing.v12,
              note.fadeInUp(delay: AppMotion.stagger * 5),
            ],
            AppSpacing.v24,
          ],
        ),
      ),
    );
  }

  Widget _web(
    BookingViewProvider v,
    BookingModel b,
    List<TicketModel> tickets,
    TicketModel t,
    PageController pages,
  ) {
    final pal = context.palette;
    final refund = b.refund;
    return Scaffold(
      appBar: AppAppBar(title: 'Ticket Details', actions: [_shareButton(b)]),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _step(-1, tickets.length),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _step(1, tickets.length),
        },
        child: Focus(
          autofocus: true,
          child: WebPage(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 420,
                    child: _pass(v, b, tickets, t, pages).fadeInUp(),
                  ),
                  AppSpacing.h24,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CleanCard(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Ticket information',
                                style: AppTextStyles.h3.copyWith(
                                  color: pal.textPrimary,
                                ),
                              ),
                              AppSpacing.v12,
                              KeyValueRow(label: 'Holder', value: b.holderName),
                              if (b.holderRoll case final roll?)
                                KeyValueRow(label: 'Roll number', value: roll),
                              KeyValueRow(
                                label: 'Seat',
                                value: '${t.seat} of ${b.quantity}',
                              ),
                              KeyValueRow(
                                label: 'Booked on',
                                value: Formatters.dateTime(
                                  b.confirmedAt ?? b.createdAt,
                                ),
                              ),
                              KeyValueRow(
                                label: 'Paid with',
                                value: BookingLogic.paidWith(b),
                              ),
                              if (b.transactionId case final txn?)
                                KeyValueRow(
                                  label: 'Transaction ID',
                                  value: txn,
                                  copyable: true,
                                ),
                              if (refund != null && refund.amount > 0)
                                KeyValueRow(
                                  label: 'Refunded',
                                  value:
                                      '${Formatters.currency(refund.amount)}'
                                      ' · ${Formatters.date(refund.processedAt)}',
                                  valueStyle: AppTextStyles.bodyMedium.copyWith(
                                    color: AppColors.success,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ).fadeInUp(delay: AppMotion.stagger),
                        AppSpacing.v16,
                        _actions(v, b, t),
                        if (_policy(v, t) case final note?) ...[
                          AppSpacing.v16,
                          note.fadeInUp(delay: AppMotion.stagger * 5),
                        ],
                        if (tickets.length > 1) ...[
                          AppSpacing.v12,
                          Text(
                            'Tip: use ← → to switch tickets',
                            style: AppTextStyles.caption.copyWith(
                              color: pal.textHint,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Pass ─────────────────────────

  Widget _pass(
    BookingViewProvider v,
    BookingModel b,
    List<TicketModel> tickets,
    TicketModel t,
    PageController pages,
  ) {
    final pal = context.palette;
    final e = v.event;
    final start = e?.startAt ?? b.eventStartAt;
    final badge = TicketLogic.badge(t, e, v.now);
    final cover = e?.coverUrl ?? '';
    final faded =
        badge != TicketBadge.confirmed &&
        badge != TicketBadge.live &&
        badge != TicketBadge.postponed;
    final Widget image = cover.isEmpty
        ? const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.primaryGradient),
            child: Align(
              alignment: Alignment(0, -0.4),
              child: Icon(
                Icons.confirmation_number_rounded,
                size: 56,
                color: Colors.white54,
              ),
            ),
          )
        : AppNetworkImage(url: cover, fit: BoxFit.cover);
    return TicketShape(
      notchY: _bannerH + 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _bannerH,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (faded)
                  ColorFiltered(colorFilter: greyscale, child: image)
                else
                  image,
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.imageOverlay),
                ),
                Positioned(
                  left: AppSpacing.lg,
                  right: AppSpacing.lg,
                  top: AppSpacing.md,
                  child: TicketBrandBar(
                    trailing: TicketBadgeChip(badge: badge),
                  ),
                ),
                Positioned(
                  left: AppSpacing.lg,
                  right: AppSpacing.lg,
                  bottom: AppSpacing.md,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.eventTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h3.copyWith(color: Colors.white),
                      ),
                      AppSpacing.v4,
                      Text(
                        '${Formatters.dateWithDay(start)} · '
                        '${e == null ? Formatters.time(start) : Formatters.timeRange(start, e.endAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: Colors.white.withValues(alpha: 0.92),
                        ),
                      ),
                      if (b.venueName.isNotEmpty)
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                b.venueName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(
            height: 28,
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: DashedDivider(),
              ),
            ),
          ),
          _qrArea(v, tickets, pages),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: _gateLine(b, t, badge),
          ),
          if (tickets.length > 1) _dots(tickets, t),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: DashedDivider(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              0,
            ),
            child: TicketHolderBlock(booking: b),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      'Ticket ID',
                      style: AppTextStyles.body.copyWith(
                        color: pal.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Flexible(
                      flex: 3,
                      child: Text(
                        TicketLogic.displayId(t, b.quantity),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy ticket ID',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => copyText(
                        context,
                        TicketLogic.displayId(t, b.quantity),
                        'Ticket ID',
                      ),
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 18,
                        color: pal.textSecondary,
                      ),
                    ),
                  ],
                ),
                AppSpacing.v8,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _cell('Tier', TierChip(name: t.tierName)),
                    _cell(
                      'Price',
                      Text(
                        Formatters.currency(t.price, freeLabel: true),
                        style: AppTextStyles.title.copyWith(
                          color: pal.textPrimary,
                        ),
                      ),
                    ),
                    _cell('Status', _status(badge)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(String label, Widget value) {
    final pal = context.palette;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(color: pal.textSecondary),
          ),
          AppSpacing.v4,
          value,
        ],
      ),
    );
  }

  Widget _status(TicketBadge badge) {
    final c = TicketBadgeChip.colorOf(badge);
    final icon = switch (badge) {
      TicketBadge.confirmed => Icons.check_circle_rounded,
      TicketBadge.live => Icons.sensors_rounded,
      TicketBadge.postponed => Icons.update_rounded,
      TicketBadge.used => Icons.verified_rounded,
      TicketBadge.missed => Icons.event_busy_rounded,
      TicketBadge.refunded => Icons.currency_exchange_rounded,
      TicketBadge.cancelled ||
      TicketBadge.eventCancelled => Icons.cancel_rounded,
    };
    return AnimatedSwitcher(
      duration: AppMotion.normal,
      child: Row(
        key: ValueKey(badge),
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              badge.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(
                color: c,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _qrArea(
    BookingViewProvider v,
    List<TicketModel> tickets,
    PageController pages,
  ) {
    if (!v.qrReady) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: InfoBanner(
          type: BannerType.error,
          message: 'QR keys are missing in env.json — tickets cannot be shown.',
        ),
      );
    }
    Widget one(TicketModel t) {
      final badge = TicketLogic.badge(t, v.event, v.now);
      final stamp = switch (badge) {
        TicketBadge.used => TicketStamp(
          label: t.usedGate == null ? 'Used' : 'Used at ${t.usedGate}',
          sub: t.usedAt == null ? null : Formatters.time(t.usedAt!),
          color: const Color(0xFF475569),
        ),
        TicketBadge.refunded => const TicketStamp(
          label: 'Cancelled',
          sub: 'REFUNDED',
          color: AppColors.error,
        ),
        TicketBadge.cancelled => const TicketStamp(
          label: 'Cancelled',
          color: AppColors.error,
        ),
        TicketBadge.eventCancelled => const TicketStamp(
          label: 'Event cancelled',
          color: AppColors.error,
        ),
        TicketBadge.missed => const TicketStamp(
          label: 'Expired',
          color: Color(0xFF475569),
        ),
        _ => null,
      };
      return Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            QrDisplay(
              data: v.qrFor(t) ?? '',
              maxSize: 200,
              dimmed: stamp != null,
            ),
            if (stamp != null) KeyedSubtree(key: ValueKey(badge), child: stamp),
          ],
        ),
      );
    }

    if (tickets.length == 1) return one(tickets.first);
    return SizedBox(
      height: 236,
      child: PageView.builder(
        controller: pages,
        itemCount: tickets.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (_, i) => one(tickets[i]),
      ),
    );
  }

  Widget _gateLine(BookingModel b, TicketModel t, TicketBadge badge) {
    final pal = context.palette;
    Text line(String s, [Color? c]) => Text(
      s,
      textAlign: TextAlign.center,
      style: AppTextStyles.caption.copyWith(color: c ?? pal.textSecondary),
    );
    final Widget child = switch (badge) {
      TicketBadge.confirmed ||
      TicketBadge.live ||
      TicketBadge.postponed => Column(
        children: [
          Text(
            'Show this at the gate',
            style: AppTextStyles.title.copyWith(color: pal.textPrimary),
          ),
          AppSpacing.v4,
          line('Works offline — turn your brightness up for a faster scan'),
        ],
      ),
      TicketBadge.used => line(
        t.usedAt == null
            ? 'Used at the gate'
            : 'Used on ${Formatters.dateWithDay(t.usedAt!)} · '
                  '${Formatters.time(t.usedAt!)}'
                  '${t.usedGate == null ? '' : ' at ${t.usedGate}'}',
      ),
      TicketBadge.refunded => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Refund Status: ',
            style: AppTextStyles.bodyMedium.copyWith(color: pal.textSecondary),
          ),
          const Icon(
            Icons.check_circle_rounded,
            size: 16,
            color: AppColors.success,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Refunded on '
              '${Formatters.date(b.refund?.processedAt ?? DateTime.now())}',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      TicketBadge.cancelled => line('Cancelled — your seat was released'),
      TicketBadge.eventCancelled => line(
        'The organizer cancelled this event.',
        AppColors.error,
      ),
      TicketBadge.missed => line('This event has ended.'),
    };
    return AnimatedSwitcher(
      duration: AppMotion.normal,
      child: KeyedSubtree(key: ValueKey(badge), child: child),
    );
  }

  Widget _dots(List<TicketModel> tickets, TicketModel t) {
    final pal = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < tickets.length; i++)
                AnimatedContainer(
                  duration: AppMotion.normal,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _page ? AppColors.primary : pal.border,
                    borderRadius: AppRadius.brPill,
                  ),
                ),
            ],
          ),
          AppSpacing.v4,
          Text(
            'Ticket ${_page + 1} of ${tickets.length} · Seat ${t.seat} · '
            'swipe for others',
            style: AppTextStyles.caption.copyWith(color: pal.textHint),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Actions ─────────────────────────

  Widget _actions(BookingViewProvider v, BookingModel b, TicketModel t) {
    final tiles = <Widget>[
      if (t.isActive) ...[
        TicketActionTile(
          icon: Icons.picture_as_pdf_outlined,
          label: 'Save PDF',
          busy: _pdfBusy,
          onTap: () => _pdf(v, b, t),
        ),
        TicketActionTile(
          icon: Icons.event_available_outlined,
          label: 'Add to Calendar',
          onTap: () => _calendar(v, b, t),
        ),
      ] else
        TicketActionTile(
          icon: Icons.event_outlined,
          label: 'View Event',
          onTap: () => context.push(RouteNames.event(b.eventId)),
        ),
      TicketActionTile(
        icon: Icons.ios_share_rounded,
        label: 'Share',
        onTap: () => shareTicket(context, b, _shareKey),
      ),
      if (TicketLogic.showCancel(t))
        TicketActionTile(
          icon: Icons.cancel_outlined,
          label: 'Cancel Ticket',
          danger: true,
          enabled: v.cancelState(t).$1,
          busy: v.isCancelling(t),
          onTap: () => _cancel(v, t),
        ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final perRow = c.maxWidth < 360 && tiles.length > 2 ? 2 : tiles.length;
        const gap = AppSpacing.md;
        final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, tile) in tiles.indexed)
              SizedBox(width: w, child: tile.staggered(i + 1)),
          ],
        );
      },
    );
  }

  /// "Free cancellation until …" or why it is closed.
  Widget? _policy(BookingViewProvider v, TicketModel t) {
    if (!TicketLogic.showCancel(t)) return null;
    final e = v.event;
    final (ok, why) = v.cancelState(t);
    if (ok && e != null) {
      return InfoBanner(
        type: BannerType.success,
        icon: Icons.event_available_outlined,
        message:
            'Free cancellation until '
            '${Formatters.dateTime(RefundPolicy.closesAt(e))}'
            '${t.price > 0 ? ' · full refund' : ''}',
      );
    }
    if (why == null || e == null) return null;
    return InfoBanner(icon: Icons.info_outline_rounded, message: why);
  }
}
