import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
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
import '../../../data/models/event_model.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/event_details_repository.dart';
import '../../../data/repositories/payout_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/booking_flow_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../event_details/logic/event_details_logic.dart';
import '../../event_details/widgets/details_widgets.dart';
import '../../events/logic/event_form_logic.dart';
import '../../shell/web_page.dart';
import '../widgets/booking_widgets.dart';

/// M07 — Select Tickets (`/event/:id/book`): tier radio cards with live
/// "x left", quantity, price breakdown and the reserve button.
class SelectTicketsScreen extends StatelessWidget {
  const SelectTicketsScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => BookingFlowProvider(
        eventId: eventId,
        auth: c.read<AuthProvider>(),
        details: c.read<EventDetailsRepository?>(),
        bookings: c.read<BookingRepository?>(),
        payouts: c.read<PayoutRepository?>(),
        settings: () => c.read<SettingsProvider>().settings,
        initial: initial,
      )..start(),
      child: const _SelectView(),
    );
  }
}

class _SelectView extends StatefulWidget {
  const _SelectView();

  @override
  State<_SelectView> createState() => _SelectViewState();
}

class _SelectViewState extends State<_SelectView> {
  Future<void> _proceed(BookingFlowProvider p) async {
    try {
      final r = await p.proceed();
      if (r == null || !mounted) return;
      final (id, confirmed) = r;
      context.pushReplacement(
        confirmed ? RouteNames.paymentResult(id) : RouteNames.payment(id),
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  String _priceText(EventModel e, TierStock s) {
    if (s.price == 0) return 'Free';
    final t = s.tier;
    if (!EventFormLogic.outsidersOn(e) || t.studentPrice == t.outsiderPrice) {
      return Formatters.currency(s.price);
    }
    return '${Formatters.currency(t.studentPrice)} / '
        '${Formatters.currency(t.outsiderPrice)} (outsider)';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BookingFlowProvider>();
    context.watch<SettingsProvider>();
    final e = p.event;
    if (e == null) return _state(p);
    return LayoutBuilder(
      builder: (context, c) =>
          bookingWide(context, c) ? _web(p, e) : _phone(p, e),
    );
  }

  Widget _state(BookingFlowProvider p) {
    final Widget body;
    if (p.unavailable) {
      body = const EmptyState(
        icon: Icons.event_busy_rounded,
        title: 'Event not available',
        message: 'This event is no longer open for booking.',
      );
    } else if (p.error case final err?) {
      body = ErrorState(message: err.message, onRetry: p.retry);
    } else {
      body = ListView(
        padding: AppSpacing.pageAll,
        children: const [
          SkeletonBox(height: 96, radius: AppRadius.lg),
          AppSpacing.v24,
          SkeletonBox(height: 140, radius: AppRadius.lg),
          AppSpacing.v12,
          SkeletonBox(height: 140, radius: AppRadius.lg),
        ],
      );
    }
    return Scaffold(
      appBar: const AppAppBar(title: 'Select Tickets', centerTitle: true),
      body: body,
    );
  }

  // ───────────────────────── Sections ─────────────────────────

  Widget _header(EventModel e) => DetailsCard(
    child: BookingEventCard(
      title: e.title,
      subtitle: e.organizerName.isEmpty ? null : 'by ${e.organizerName}',
      startAt: e.startAt,
      imageUrl: e.coverUrl,
    ),
  );

  /// Already has seats / ticket for this event.
  Widget? _existing(BookingFlowProvider p) {
    final b = p.booking;
    if (b == null) return null;
    if (b.isConfirmed) {
      return InfoBanner(
        type: BannerType.success,
        title: 'You already have tickets',
        message: '${b.quantity} × ${b.tierName} for this event.',
        actionLabel: 'View ticket',
        onAction: () => context.push(RouteNames.booking(b.id)),
      );
    }
    if (b.isPending) {
      return InfoBanner(
        title: 'Payment under review',
        message: 'The organizer is checking your payment.',
        actionLabel: 'View status',
        onAction: () => context.push(RouteNames.paymentResult(b.id)),
      );
    }
    if (!b.isReservationExpiredAt(DateTime.now())) {
      return InfoBanner(
        type: BannerType.warning,
        title: 'Your seats are on hold',
        message: 'Complete the payment before the timer ends.',
        actionLabel: 'Pay now',
        onAction: () => context.pushReplacement(RouteNames.payment(b.id)),
      );
    }
    return null;
  }

  Widget _breakdown(BookingFlowProvider p) {
    final q = p.quote;
    final s = p.selected;
    if (q == null || s == null) return const SizedBox.shrink();
    final pal = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.person_outline_rounded,
              size: 18,
              color: AppColors.primary,
            ),
            AppSpacing.h8,
            Expanded(
              child: Text(
                'One ticket per student · issued in your name',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: pal.textPrimary,
                ),
              ),
            ),
          ],
        ),
        Divider(height: AppSpacing.xl, color: pal.border),
        PriceRow(
          label:
              'Ticket Price (${q.type == PricingType.student ? 'Student' : 'Outsider'})',
          value: Formatters.currency(q.unitPrice, freeLabel: true),
        ),
        Divider(height: AppSpacing.lg, color: pal.border),
        PriceRow(
          label: 'Total',
          value: Formatters.currency(q.total, freeLabel: true),
          strong: true,
          valueColor: AppColors.primary,
        ),
      ],
    );
  }

  List<Widget> _notes(BookingFlowProvider p) {
    final you = p.price?.youPay;
    return [
      if (p.blocker case final why?)
        InfoBanner(type: BannerType.warning, message: why)
      else if (you != null)
        InfoBanner(
          type: BannerType.success,
          icon: Icons.school_outlined,
          message: 'You pay: $you',
        ),
      if (p.isLive && !(p.quote?.isFree ?? true))
        const InfoBanner(
          icon: Icons.verified_user_outlined,
          message:
              'You will pay the organizer directly (JazzCash / EasyPaisa / '
              'bank) and upload the receipt. Seats stay held while they verify.',
        ),
      if (p.event case final e? when !e.isFree)
        RefundPolicyCard(event: e, dense: true),
    ];
  }

  Widget _tiers(BookingFlowProvider p, EventModel e, {required bool inline}) {
    final stocks = p.stocks;
    final sel = p.selected;
    if (stocks.isEmpty) {
      return const EmptyState(
        icon: Icons.confirmation_number_outlined,
        title: 'No tickets yet',
        message: 'The organizer has not added ticket types.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < stocks.length; i++) ...[
          if (i > 0) AppSpacing.v12,
          TierOptionCard(
            stock: stocks[i],
            selected: stocks[i].tier.id == sel?.tier.id,
            priceText: _priceText(e, stocks[i]),
            onTap: () => p.selectTier(stocks[i].tier.id),
            expanded: inline ? _breakdown(p) : null,
          ).staggered(i + 1),
        ],
      ],
    );
  }

  String _cta(BookingFlowProvider p) =>
      (p.quote?.isFree ?? false) ? 'Get Free Ticket' : 'Proceed to Payment';

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(BookingFlowProvider p, EventModel e) {
    final pal = context.palette;
    final existing = _existing(p);
    return Scaffold(
      appBar: const AppAppBar(title: 'Select Tickets', centerTitle: true),
      body: ListView(
        padding: AppSpacing.pageAll,
        children: [
          const BookingSteps(current: 0),
          AppSpacing.v20,
          _header(e).fadeInUp(),
          if (existing != null) ...[AppSpacing.v12, existing.fadeInUp()],
          AppSpacing.v20,
          Text(
            'Choose Your Tier',
            style: AppTextStyles.h3.copyWith(color: pal.textPrimary),
          ),
          AppSpacing.v12,
          _tiers(p, e, inline: true),
          for (final n in _notes(p)) ...[AppSpacing.v12, n.fadeInUp()],
          AppSpacing.v24,
        ],
      ),
      bottomNavigationBar: _TotalBar(
        total: p.quote?.total ?? 0,
        label: _cta(p),
        busy: p.busy,
        onPressed: p.canProceed ? () => _proceed(p) : null,
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(BookingFlowProvider p, EventModel e) {
    final pal = context.palette;
    final existing = _existing(p);
    final sel = p.selected;
    final panel = DetailsCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Order summary',
            style: AppTextStyles.h3.copyWith(color: pal.textPrimary),
          ),
          AppSpacing.v4,
          Text(
            sel == null ? 'Pick a ticket type' : sel.tier.name,
            style: AppTextStyles.body.copyWith(color: pal.textSecondary),
          ),
          AppSpacing.v16,
          _breakdown(p),
          for (final n in _notes(p)) ...[AppSpacing.v12, n],
          AppSpacing.v20,
          AppButton(
            label: _cta(p),
            icon: Icons.lock_outline_rounded,
            isLoading: p.busy,
            onPressed: p.canProceed ? () => _proceed(p) : null,
          ),
          AppSpacing.v8,
          Text(
            'Seats are held for ${p.settings.reservationHoldMinutes} minutes '
            'while you pay.',
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: pal.textHint),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: const AppAppBar(title: 'Select Tickets'),
      body: WebPage(
        children: [
          const BookingSteps(current: 0),
          AppSpacing.v32,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(e).fadeInUp(),
                    if (existing != null) ...[AppSpacing.v12, existing],
                    AppSpacing.v24,
                    Text(
                      'Choose Your Tier',
                      style: AppTextStyles.h3.copyWith(color: pal.textPrimary),
                    ),
                    AppSpacing.v12,
                    _tiers(p, e, inline: false),
                  ],
                ),
              ),
              AppSpacing.h24,
              SizedBox(
                width: 380,
                child: panel.fadeInUp(delay: AppMotion.stagger * 3),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Sticky "Total Rs. 1000 · Proceed to Payment" bar.
class _TotalBar extends StatelessWidget {
  const _TotalBar({
    required this.total,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final int total;
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return BookingBottomBar(
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              AnimatedCount(
                value: total,
                formatter: (v) => Formatters.currency(v, freeLabel: true),
                style: AppTextStyles.h3.copyWith(color: AppColors.primary),
              ),
            ],
          ),
          AppSpacing.h16,
          Expanded(
            child: AppButton(
              label: label,
              isLoading: busy,
              onPressed: onPressed,
            ),
          ),
        ],
      ),
    );
  }
}
