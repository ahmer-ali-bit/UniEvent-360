import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/refund_provider.dart';
import '../logic/inventory_logic.dart';
import '../widgets/inventory_widgets.dart';

/// M20 — Process Refund (`/o/booking/:bookingId/refund`). Pops `true`
/// after a refund or cancel.
class RefundScreen extends StatelessWidget {
  const RefundScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => RefundProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<InventoryRepository?>(),
        bookingId: bookingId,
      )..load(),
      child: const _RefundView(),
    );
  }
}

class _RefundView extends StatefulWidget {
  const _RefundView();

  @override
  State<_RefundView> createState() => _RefundViewState();
}

class _RefundViewState extends State<_RefundView> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  RefundReason _reason = RefundReason.changeOfPlans;
  int? _prefilled;

  RefundProvider get _r => context.read<RefundProvider>();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Full refundable amount once the booking arrives.
  void _prefill(RefundProvider r) {
    if (!r.loaded || r.booking == null || _prefilled == r.max) return;
    final max = _prefilled = r.max;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _amount.text = '$max';
    });
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _refund() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final amount = int.parse(_amount.text.replaceAll(RegExp('[^0-9]'), ''));
    final ok = await AppDialog.confirm(
      context,
      title: 'Refund ${Formatters.currency(amount)}?',
      message: amount < _r.max
          ? 'Partial refund — every ticket of this booking is cancelled.'
          : 'Every ticket of this booking is cancelled.',
      confirmLabel: 'Confirm Refund',
      icon: Icons.currency_exchange_rounded,
      color: AppColors.error,
    );
    if (ok) await _submit(amount);
  }

  Future<void> _cancel() async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Cancel without refund?',
      message:
          'The tickets stop working and the seats go back on sale. No '
          'money is recorded as returned.',
      confirmLabel: 'Cancel Booking',
      cancelLabel: 'Keep',
    );
    if (ok) await _submit(0);
  }

  Future<void> _submit(int amount) async {
    if (!mounted) return;
    final note = _note.text.trim();
    try {
      final status = await _r.submit(
        amount: amount,
        reason: _reason,
        note: note.isEmpty ? null : note,
      );
      if (status == null || !mounted) return;
      context.showToast(
        status == BookingStatus.refunded
            ? 'Refund recorded — tickets cancelled'
            : 'Booking cancelled',
        type: ToastType.success,
      );
      context.pop(true);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Text(
      text,
      style: AppTextStyles.title.copyWith(color: context.palette.textPrimary),
    ),
  );

  Widget _summary(RefundProvider r, BookingModel b) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading('Booking Summary'),
          Row(
            children: [
              AppAvatar(name: b.holderName, size: 48),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.holderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      b.holderRoll ?? b.bookingCode,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              bookingStatusPill(b),
            ],
          ),
          AppSpacing.v12,
          KeyValueRow(label: 'Event', value: r.event?.title ?? b.eventTitle),
          KeyValueRow(label: 'Tier', value: b.tierName),
          KeyValueRow(
            label: 'Quantity',
            value: b.cancelledSeats > 0
                ? '${b.activeSeats} of ${b.quantity} active'
                : '${b.quantity}',
          ),
          Divider(color: p.border, height: AppSpacing.xl),
          KeyValueRow(
            label: 'Amount Paid',
            value: Formatters.currency(b.total),
          ),
          if (b.refundedAmount > 0)
            KeyValueRow(
              label: 'Already refunded',
              value: Formatters.currency(b.refundedAmount),
            ),
          KeyValueRow(
            label: 'Payment Method',
            value: switch (b.paymentMode) {
              PaymentMode.sandbox => '${b.paymentMethod.label} (test)',
              _ => b.paymentMethod.label,
            },
          ),
        ],
      ),
    );
  }

  Widget _details(RefundProvider r, BookingModel b, bool allowed) {
    final p = context.palette;
    final paid = r.max > 0;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading('Refund Details'),
            if (paid) ...[
              AppTextField(
                controller: _amount,
                label: 'Refund Amount',
                isRequired: true,
                enabled: allowed,
                prefixIcon: Icons.payments_outlined,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) => InventoryLogic.refundAmount(v, r.max),
                helperText: 'Max refundable: ${Formatters.currency(r.max)}',
              ),
              AppSpacing.v16,
            ],
            Text(
              'Reason',
              style: AppTextStyles.label.copyWith(color: p.textPrimary),
            ),
            AppSpacing.v8,
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final reason in RefundReason.values)
                  ChoiceChip(
                    label: Text(reason.label),
                    selected: _reason == reason,
                    onSelected: allowed
                        ? (_) => setState(() => _reason = reason)
                        : null,
                  ),
              ],
            ),
            AppSpacing.v16,
            AppTextField(
              controller: _note,
              hint: 'Note for the student (optional)',
              enabled: allowed,
              maxLength: InventoryLogic.noteMax,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
            ),
            AppSpacing.v12,
            InfoBanner(
              type: BannerType.warning,
              icon: Icons.info_outline_rounded,
              message: InventoryLogic.refundNotice(b),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buttons(RefundProvider r, bool allowed) => [
    if (r.max > 0) ...[
      AppButton.danger(
        label: 'Confirm Refund',
        icon: Icons.currency_exchange_rounded,
        isLoading: r.saving,
        onPressed: allowed && !r.saving ? _refund : null,
      ),
      AppSpacing.v12,
    ],
    AppButton.outline(
      label: 'Cancel Booking',
      icon: Icons.close_rounded,
      color: AppColors.error,
      onPressed: allowed && !r.saving ? _cancel : null,
    ),
  ];

  Widget? _blocked(RefundProvider r) => switch (r.allowed) {
    (false, final why?) => InfoBanner(type: BannerType.error, message: why),
    _ => null,
  };

  Widget? _state(RefundProvider r) {
    if (!r.loaded) {
      return const ShimmerList(
        itemCount: 3,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (r.error case final err?) {
      return ErrorState(message: err.message, onRetry: r.load);
    }
    if (r.booking == null) {
      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Booking not found',
        message: 'It may have been removed or the link is wrong.',
      );
    }
    return null;
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(RefundProvider r, BookingModel b) {
    final (allowed, _) = r.allowed;
    final blocked = _blocked(r);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.huge,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (blocked != null) ...[blocked.fadeInUp(), AppSpacing.v12],
        _summary(r, b).staggered(0),
        AppSpacing.v16,
        _details(r, b, allowed).staggered(1),
        AppSpacing.v20,
        ..._buttons(r, allowed),
      ],
    );
  }

  Widget _web(RefundProvider r, BookingModel b) {
    final (allowed, _) = r.allowed;
    final blocked = _blocked(r);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (blocked != null) ...[blocked, AppSpacing.v16],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _summary(r, b).staggered(0)),
                  AppSpacing.h24,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _details(r, b, allowed).staggered(1),
                        AppSpacing.v20,
                        ..._buttons(r, allowed),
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

  @override
  Widget build(BuildContext context) {
    final r = context.watch<RefundProvider>();
    _prefill(r);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final state = _state(r);
        final b = r.booking;
        final Widget body = state != null || b == null
            ? SingleChildScrollView(
                padding: AppSpacing.pageAll,
                child: state ?? const SizedBox.shrink(),
              )
            : (wide ? _web(r, b) : _phone(r, b));
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide
                ? body
                : Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.md,
                          AppSpacing.page,
                          AppSpacing.sm,
                        ),
                        child: CleanHeader(main: 'Process', soft: 'Refund'),
                      ),
                      Expanded(child: body),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
