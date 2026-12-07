import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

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
import '../../../data/services/qr_crypto_service.dart';
import '../../../providers/booking_view_provider.dart';
import '../../event_details/widgets/details_widgets.dart';
import '../../shell/web_page.dart';
import '../../tickets/widgets/ticket_widgets.dart';
import '../logic/booking_logic.dart';
import '../widgets/booking_widgets.dart';
import '../widgets/ticket_actions.dart';

/// M07 — Your Ticket (`/booking/:bookingId`): the whole order with an
/// encrypted QR per seat, PDF, calendar and share.
class BookingScreen extends StatelessWidget {
  const BookingScreen({super.key, required this.bookingId, this.clock});

  final String bookingId;

  /// Tests pin the clock (status badge + cancel window).
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => BookingViewProvider(
        bookings: c.read<BookingRepository?>(),
        details: c.read<EventDetailsRepository?>(),
        bookingId: bookingId,
        qr: QrCryptoService.fromConfig(),
        clock: clock,
      )..start(),
      child: const _TicketView(),
    );
  }
}

class _TicketView extends StatefulWidget {
  const _TicketView();

  @override
  State<_TicketView> createState() => _TicketViewState();
}

class _TicketViewState extends State<_TicketView> {
  final _shareKey = GlobalKey();
  bool _pdfBusy = false;
  bool _reminded = false;

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _pdf(BookingViewProvider v, BookingModel b) async {
    setState(() => _pdfBusy = true);
    await saveTicketPdf(
      context,
      booking: b,
      tickets: v.tickets,
      qr: [for (final t in v.tickets) v.qrFor(t)],
      endAt: v.event?.endAt,
    );
    if (mounted) setState(() => _pdfBusy = false);
  }

  Future<void> _calendar(BookingViewProvider v, BookingModel b) =>
      addTicketToCalendar(
        context,
        title: b.eventTitle,
        start: b.eventStartAt,
        end: v.event?.endAt ?? b.eventStartAt.add(const Duration(hours: 2)),
        venue: b.venueName,
        details: 'Booking #${b.bookingCode} · ${b.quantity} × ${b.tierName}',
      );

  Future<void> _share(BookingModel b) => shareTicket(context, b, _shareKey);

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final v = context.watch<BookingViewProvider>();
    final b = v.booking;
    if (b == null) {
      return Scaffold(
        appBar: const AppAppBar(title: 'Your Ticket', centerTitle: true),
        body: v.missing
            ? const EmptyState(
                icon: Icons.confirmation_number_outlined,
                title: 'Ticket not found',
                message: 'This ticket no longer exists.',
              )
            : v.error != null
            ? ErrorState(message: v.error!.message, onRetry: v.retry)
            : const AppLoader(),
      );
    }
    if (!b.isConfirmed) return _notConfirmed(b);
    if (!_reminded) {
      _reminded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) onBookingConfirmed(context, b, v.event);
      });
    }
    return LayoutBuilder(
      builder: (context, c) =>
          bookingWide(context, c) ? _web(v, b) : _phone(v, b),
    );
  }

  Widget _notConfirmed(BookingModel b) {
    return Scaffold(
      appBar: const AppAppBar(title: 'Your Ticket', centerTitle: true),
      body: EmptyState(
        icon: b.isPending
            ? Icons.hourglass_top_rounded
            : Icons.confirmation_number_outlined,
        title: b.isPending ? 'Payment under review' : 'No ticket yet',
        message: b.isPending
            ? 'Your ticket appears here once the organizer approves.'
            : 'This booking is not confirmed.',
        actionLabel: 'View status',
        onAction: () => context.pushReplacement(RouteNames.paymentResult(b.id)),
      ),
    );
  }

  Widget _shareButton(BookingModel b) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.sm),
    child: CleanIconButton(
      key: _shareKey,
      icon: Icons.ios_share_rounded,
      tooltip: 'Share ticket',
      onPressed: () => _share(b),
    ),
  );

  List<Widget> _actions(BookingViewProvider v, BookingModel b) => [
    TicketActionTile(
      icon: Icons.download_rounded,
      label: 'Download PDF',
      busy: _pdfBusy,
      onTap: () => _pdf(v, b),
    ),
    TicketActionTile(
      icon: Icons.event_available_outlined,
      label: 'Add to Calendar',
      onTap: () => _calendar(v, b),
    ),
    TicketActionTile(
      icon: Icons.ios_share_rounded,
      label: 'Share Ticket',
      onTap: () => _share(b),
    ),
  ];

  Widget _gateNote() => const InfoBanner(
    type: BannerType.warning,
    icon: Icons.info_outline_rounded,
    message:
        'Show the QR at any gate for entry. It works offline — turn the '
        'brightness up for faster scans.',
  );

  Widget _phone(BookingViewProvider v, BookingModel b) {
    final actions = _actions(v, b);
    return Scaffold(
      appBar: AppAppBar(
        title: 'Your Ticket',
        centerTitle: true,
        actions: [_shareButton(b)],
      ),
      body: ListView(
        padding: AppSpacing.pageAll,
        children: [
          _TicketCard(view: v, booking: b).fadeInUp(),
          AppSpacing.v16,
          Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) AppSpacing.h12,
                Expanded(child: actions[i].staggered(i + 1)),
              ],
            ],
          ),
          AppSpacing.v16,
          _gateNote().staggered(4),
          AppSpacing.v24,
        ],
      ),
    );
  }

  Widget _web(BookingViewProvider v, BookingModel b) {
    final pal = context.palette;
    final actions = _actions(v, b);
    return Scaffold(
      appBar: AppAppBar(title: 'Your Ticket', actions: [_shareButton(b)]),
      body: WebPage(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 420,
                child: _TicketCard(view: v, booking: b).fadeInUp(),
              ),
              AppSpacing.h24,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DetailsCard(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Booking details',
                            style: AppTextStyles.h3.copyWith(
                              color: pal.textPrimary,
                            ),
                          ),
                          AppSpacing.v12,
                          KeyValueRow(label: 'Holder', value: b.holderName),
                          if (b.holderRoll case final roll?)
                            KeyValueRow(label: 'Roll number', value: roll),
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
                          KeyValueRow(
                            label: 'Total',
                            value: Formatters.currency(
                              b.total,
                              freeLabel: true,
                            ),
                            valueStyle: AppTextStyles.title.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ).fadeInUp(delay: AppMotion.stagger),
                    AppSpacing.v16,
                    Row(
                      children: [
                        for (var i = 0; i < actions.length; i++) ...[
                          if (i > 0) AppSpacing.h12,
                          Expanded(child: actions[i]),
                        ],
                      ],
                    ).fadeInUp(delay: AppMotion.stagger * 2),
                    AppSpacing.v16,
                    _gateNote().fadeInUp(delay: AppMotion.stagger * 3),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Cover + info, perforation, QR (swipe between seats), booking lines.
class _TicketCard extends StatefulWidget {
  const _TicketCard({required this.view, required this.booking});

  final BookingViewProvider view;
  final BookingModel booking;

  @override
  State<_TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends State<_TicketCard> {
  final _topKey = GlobalKey();
  double _notchY = 300;
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Keeps the side notches exactly on the perforation line.
  void _measure() {
    final box = _topKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !mounted) return;
    final y = box.size.height;
    if ((y - _notchY).abs() > 0.5) setState(() => _notchY = y);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final pal = context.palette;
    final v = widget.view;
    final b = widget.booking;
    final e = v.event;
    final ended = e != null && e.endAt.isBefore(DateTime.now());
    return TicketShape(
      notchY: _notchY,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            key: _topKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 150,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if ((e?.coverUrl ?? '').isEmpty)
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                        ),
                        child: Icon(
                          Icons.confirmation_number_rounded,
                          size: 56,
                          color: Colors.white70,
                        ),
                      )
                    else
                      AppNetworkImage(url: e!.coverUrl, fit: BoxFit.cover),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppColors.imageOverlay,
                      ),
                    ),
                    const Positioned(
                      left: AppSpacing.lg,
                      right: AppSpacing.lg,
                      top: AppSpacing.md,
                      child: TicketBrandBar(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      b.eventTitle,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.h2.copyWith(color: pal.textPrimary),
                    ),
                    if ((e?.organizerName ?? '').isNotEmpty)
                      Text(
                        e!.organizerName,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body.copyWith(
                          color: pal.textSecondary,
                        ),
                      ),
                    AppSpacing.v12,
                    DetailLine(
                      icon: Icons.calendar_today_outlined,
                      label: 'Date',
                      value: Formatters.dateWithDay(b.eventStartAt),
                    ),
                    DetailLine(
                      icon: Icons.schedule_rounded,
                      label: 'Time',
                      value: e == null
                          ? Formatters.time(b.eventStartAt)
                          : Formatters.timeRange(b.eventStartAt, e.endAt),
                    ),
                    if (b.venueName.isNotEmpty)
                      DetailLine(
                        icon: Icons.location_on_outlined,
                        label: 'Venue',
                        value: b.venueName,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: DashedDivider(),
          ),
          AppSpacing.v16,
          _qr(v, ended),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              children: [
                TicketHolderBlock(booking: b, tierName: b.tierName),
                AppSpacing.v8,
                KeyValueRow(
                  label: 'Booking ID',
                  value: '#${b.bookingCode}',
                  copyable: true,
                ),
                if (b.quantity > 1)
                  KeyValueRow(
                    label: 'Quantity',
                    value: Formatters.ticketCount(b.quantity),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _qr(BookingViewProvider v, bool ended) {
    final pal = context.palette;
    if (!v.qrReady) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: InfoBanner(
          type: BannerType.error,
          message: 'QR keys are missing in env.json — tickets cannot be shown.',
        ),
      );
    }
    final tickets = v.tickets;
    if (!v.ticketsReady || tickets.isEmpty) {
      return const Center(
        child: SkeletonBox(width: 200, height: 200, radius: AppRadius.md),
      );
    }
    Widget one(TicketModel t) {
      final String? label = t.isUsed
          ? 'USED'
          : !t.isActive
          ? t.status.label.toUpperCase()
          : ended
          ? 'EXPIRED'
          : null;
      return Center(
        child: QrDisplay(
          data: v.qrFor(t) ?? '',
          maxSize: 200,
          dimmed: label != null,
          overlayLabel: label,
        ),
      );
    }

    if (tickets.length == 1) return one(tickets.first);
    return Column(
      children: [
        SizedBox(
          height: 216,
          child: PageView.builder(
            controller: _pages,
            itemCount: tickets.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => one(tickets[i]),
          ),
        ),
        AppSpacing.v8,
        Text(
          'Ticket ${_page + 1} of ${tickets.length} · '
          'Seat ${tickets[_page.clamp(0, tickets.length - 1)].seat}',
          style: AppTextStyles.caption.copyWith(color: pal.textSecondary),
        ),
        AppSpacing.v8,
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
        Text(
          'Swipe for the other tickets',
          style: AppTextStyles.caption.copyWith(color: pal.textHint),
        ),
      ],
    );
  }
}
