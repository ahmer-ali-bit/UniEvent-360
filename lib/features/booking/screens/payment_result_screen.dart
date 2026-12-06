import 'package:material_ui/material_ui.dart';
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
import '../../../data/services/payment_gateway.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/booking_view_provider.dart';
import '../../event_details/widgets/details_widgets.dart';
import '../logic/booking_logic.dart';
import '../widgets/booking_widgets.dart';

/// M07 — Payment result (`/payment-result/:bookingId`).
/// `?code=` present → a sandbox payment just failed. Otherwise the live
/// booking decides: confirmed / under review / rejected / expired.
class PaymentResultScreen extends StatelessWidget {
  const PaymentResultScreen({
    super.key,
    required this.bookingId,
    this.failureCode,
    this.transactionId,
    this.failedAt,
  });

  final String bookingId;
  final String? failureCode;
  final String? transactionId;
  final DateTime? failedAt;

  @override
  Widget build(BuildContext context) {
    if (failureCode case final code?) {
      return _FailedView(
        bookingId: bookingId,
        failure: PaymentFailure.fromCode(code),
        code: code,
        transactionId: transactionId ?? '',
        at: failedAt ?? DateTime.now(),
      );
    }
    return ChangeNotifierProvider(
      create: (c) => BookingViewProvider(
        bookings: c.read<BookingRepository?>(),
        details: c.read<EventDetailsRepository?>(),
        bookingId: bookingId,
      )..start(),
      child: const _ResultView(),
    );
  }
}

/// Centered, max 520 wide, scrolls on small phones.
class _ResultFrame extends StatelessWidget {
  const _ResultFrame({required this.children, this.tint});

  final List<Widget> children;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Scaffold(
      appBar: const AppAppBar(title: '', showBack: false),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              (tint ?? AppColors.primary).withValues(alpha: 0.07),
              pal.background,
            ],
            stops: const [0, 0.55],
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: AppSpacing.pageAll,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < children.length; i++)
                      children[i].staggered(i),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _heading(BuildContext context, String title, String message, Color c) {
  return Column(
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: AppTextStyles.h2.copyWith(color: c),
      ),
      AppSpacing.v8,
      Text(
        message,
        textAlign: TextAlign.center,
        style: AppTextStyles.body.copyWith(
          color: context.palette.textSecondary,
        ),
      ),
    ],
  );
}

// ───────────────────────── Booking-driven states ─────────────────────────

class _ResultView extends StatefulWidget {
  const _ResultView();

  @override
  State<_ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<_ResultView> {
  bool _celebrated = false;

  void _home() {
    final role = context.read<AuthProvider>().user?.role;
    context.go(
      role == null ? RouteNames.studentHome : RouteNames.homeFor(role),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<BookingViewProvider>();
    final b = v.booking;
    if (b == null) {
      return Scaffold(
        appBar: const AppAppBar(title: 'Booking'),
        body: v.missing
            ? const EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Booking not found',
                message: 'This booking no longer exists.',
              )
            : v.error != null
            ? ErrorState(message: v.error!.message, onRetry: v.retry)
            : const AppLoader(),
      );
    }
    final stage = BookingLogic.stage(b, DateTime.now());
    if (stage == PaymentStage.confirmed && !_celebrated) {
      _celebrated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) onBookingConfirmed(context, b, v.event);
      });
    }
    return switch (stage) {
      PaymentStage.confirmed => _success(b, v),
      PaymentStage.verifying => _review(b, v),
      PaymentStage.holding => _holding(b),
      _ => _closed(b, stage),
    };
  }

  Widget _details(BookingModel b, BookingViewProvider v, {String? paid}) {
    return DetailsCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BookingEventCard(
            title: b.eventTitle,
            subtitle: v.event?.organizerName,
            startAt: b.eventStartAt,
            imageUrl: v.event?.coverUrl ?? '',
            thumb: 56,
          ),
          AppSpacing.v12,
          DetailLine(
            icon: Icons.calendar_today_outlined,
            label: 'Date',
            value: Formatters.date(b.eventStartAt),
          ),
          DetailLine(
            icon: Icons.schedule_rounded,
            label: 'Time',
            value: Formatters.time(b.eventStartAt),
          ),
          DetailLine(
            icon: Icons.star_outline_rounded,
            label: 'Tier',
            value: b.tierName,
          ),
          DetailLine(
            icon: Icons.confirmation_number_outlined,
            label: 'Quantity',
            value: Formatters.ticketCount(b.quantity),
          ),
          DetailLine(
            icon: Icons.payments_outlined,
            label: paid ?? 'Amount Paid',
            value: Formatters.currency(b.total, freeLabel: true),
            valueColor: AppColors.success,
          ),
        ],
      ),
    );
  }

  Widget _code(BookingModel b, Color c) {
    return AppPressable(
      onTap: () => copyText(context, b.bookingCode, 'Booking ID'),
      semanticLabel: 'Copy booking ID',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.06),
          borderRadius: AppRadius.brLg,
          border: Border.all(color: c.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            Text(
              'Booking ID',
              style: AppTextStyles.caption.copyWith(
                color: context.palette.textSecondary,
              ),
            ),
            AppSpacing.v4,
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    child: Text(
                      '#${b.bookingCode}',
                      style: AppTextStyles.h2.copyWith(color: c),
                    ),
                  ),
                ),
                AppSpacing.h8,
                Icon(Icons.copy_rounded, size: 20, color: c),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _success(BookingModel b, BookingViewProvider v) {
    final free = b.total == 0;
    return _ResultFrame(
      tint: AppColors.success,
      children: [
        SuccessCelebration(
          title: free ? 'Booking Confirmed! 🎉' : 'Payment Successful! 🎉',
          message: 'Your booking is confirmed.',
          color: AppColors.success,
        ),
        AppSpacing.v24,
        _code(b, AppColors.success),
        AppSpacing.v16,
        _details(b, v),
        AppSpacing.v24,
        AppButton(
          label: 'View Ticket',
          icon: Icons.qr_code_2_rounded,
          color: AppColors.success,
          onPressed: () => context.pushReplacement(RouteNames.booking(b.id)),
        ),
        AppSpacing.v12,
        AppButton.outline(label: 'Back to Home', onPressed: _home),
      ],
    );
  }

  Widget _review(BookingModel b, BookingViewProvider v) {
    final tid = b.payment?.reference;
    return _ResultFrame(
      tint: AppColors.warning,
      children: [
        const Center(
          child: ResultBadge(
            icon: Icons.hourglass_top_rounded,
            color: AppColors.warning,
          ),
        ),
        AppSpacing.v20,
        _heading(
          context,
          'Payment Under Review',
          'The organizer is verifying your payment'
              '${tid == null ? '' : ' (TID $tid)'}. Your seats stay held and '
              'you will get a notification as soon as it is approved.',
          AppColors.warning,
        ),
        AppSpacing.v24,
        _code(b, AppColors.warning),
        AppSpacing.v16,
        _details(b, v, paid: 'Amount Sent'),
        AppSpacing.v24,
        AppButton(
          label: 'Back to Event',
          icon: Icons.event_rounded,
          onPressed: () => context.pushReplacement(RouteNames.event(b.eventId)),
        ),
        AppSpacing.v12,
        AppButton.outline(label: 'Back to Home', onPressed: _home),
      ],
    );
  }

  Widget _holding(BookingModel b) {
    return _ResultFrame(
      children: [
        const Center(
          child: ResultBadge(
            icon: Icons.timer_outlined,
            color: AppColors.primary,
          ),
        ),
        AppSpacing.v20,
        _heading(
          context,
          'Seats on hold',
          'Finish the payment before the timer runs out.',
          AppColors.primary,
        ),
        AppSpacing.v24,
        AppButton(
          label: 'Complete Payment',
          color: AppColors.primary,
          onPressed: () => context.pushReplacement(RouteNames.payment(b.id)),
        ),
      ],
    );
  }

  Widget _closed(BookingModel b, PaymentStage stage) {
    final (title, message, icon, color) = switch (stage) {
      PaymentStage.rejected => (
        'Payment Rejected',
        b.rejectionReason?.isNotEmpty == true
            ? 'Reason: ${b.rejectionReason}'
            : 'The organizer could not verify your payment.',
        Icons.gpp_bad_outlined,
        AppColors.error,
      ),
      PaymentStage.cancelled => (
        'Booking Cancelled',
        'Your held seats were released.',
        Icons.event_busy_rounded,
        AppColors.error,
      ),
      _ => (
        'Hold Expired',
        'Time ran out and the seats were released. You can book again.',
        Icons.timer_off_outlined,
        AppColors.warning,
      ),
    };
    return _ResultFrame(
      tint: color,
      children: [
        Center(
          child: ResultBadge(icon: icon, color: color),
        ),
        AppSpacing.v20,
        _heading(context, title, message, color),
        if (stage == PaymentStage.rejected) ...[
          AppSpacing.v16,
          const InfoBanner(
            message:
                'If you really paid, contact the organizer with your '
                'receipt. A rejected transaction ID cannot be used again.',
          ),
        ],
        AppSpacing.v24,
        AppButton(
          label: 'Book Again',
          icon: Icons.refresh_rounded,
          onPressed: () =>
              context.pushReplacement(RouteNames.eventBook(b.eventId)),
        ),
        AppSpacing.v12,
        AppButton.outline(label: 'Back to Home', onPressed: _home),
      ],
    );
  }
}

// ───────────────────────── Sandbox failure ─────────────────────────

class _FailedView extends StatefulWidget {
  const _FailedView({
    required this.bookingId,
    required this.failure,
    required this.code,
    required this.transactionId,
    required this.at,
  });

  final String bookingId;
  final PaymentFailure? failure;
  final String code;
  final String transactionId;
  final DateTime at;

  @override
  State<_FailedView> createState() => _FailedViewState();
}

class _FailedViewState extends State<_FailedView> {
  bool _open = true;
  bool _busy = false;

  void _retry() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.pushReplacement(RouteNames.payment(widget.bookingId));
    }
  }

  Future<void> _cancel() async {
    final repo = context.read<BookingRepository?>();
    if (repo == null) return;
    final ok = await AppDialog.destructive(
      context,
      title: 'Cancel booking?',
      message: 'Your held seats will be released for others.',
      confirmLabel: 'Cancel booking',
      cancelLabel: 'Keep',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await repo.cancel(widget.bookingId);
      if (!mounted) return;
      context.showToast('Booking cancelled', type: ToastType.success);
      final role = context.read<AuthProvider>().user?.role;
      context.go(
        role == null ? RouteNames.studentHome : RouteNames.homeFor(role),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      context.showToast(e.message, type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return _ResultFrame(
      tint: AppColors.error,
      children: [
        const Center(
          child: ResultBadge(icon: Icons.close_rounded, color: AppColors.error),
        ),
        AppSpacing.v20,
        _heading(
          context,
          'Payment Failed',
          widget.failure?.message ?? 'The payment did not go through.',
          AppColors.error,
        ),
        AppSpacing.v24,
        DetailsCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: AppRadius.brMd,
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Error Details',
                          style: AppTextStyles.title.copyWith(
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _open ? 0 : 0.5,
                        duration: AppMotion.normal,
                        child: const Icon(Icons.keyboard_arrow_up_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: AppMotion.normal,
                alignment: Alignment.topCenter,
                child: !_open
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.md,
                        ),
                        child: Column(
                          children: [
                            KeyValueRow(
                              label: 'Error Code',
                              value: widget.code,
                            ),
                            KeyValueRow(
                              label: 'Timestamp',
                              value: Formatters.dateTime(widget.at),
                            ),
                            if (widget.transactionId.isNotEmpty)
                              KeyValueRow(
                                label: 'Transaction ID',
                                value: widget.transactionId,
                                copyable: true,
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
        AppSpacing.v12,
        const InfoBanner(
          type: BannerType.success,
          icon: Icons.shield_outlined,
          message: 'No money was taken. Your seats are still on hold.',
        ),
        AppSpacing.v24,
        AppButton(
          label: 'Retry Payment',
          icon: Icons.refresh_rounded,
          color: AppColors.error,
          onPressed: _busy ? null : _retry,
        ),
        AppSpacing.v12,
        AppButton.outline(
          label: 'Cancel Booking',
          color: AppColors.error,
          isLoading: _busy,
          onPressed: _busy ? null : _cancel,
        ),
        AppSpacing.v16,
        Center(
          child: TextButton.icon(
            onPressed: () => context.push(RouteNames.helpChat),
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: const Text('Need help? Contact support'),
          ),
        ),
      ],
    );
  }
}
