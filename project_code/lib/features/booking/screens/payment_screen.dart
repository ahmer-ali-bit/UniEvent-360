import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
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
import '../../../data/models/booking_models.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/event_details_repository.dart';
import '../../../data/repositories/payout_repository.dart';
import '../../../data/services/payment_gateway.dart';
import '../../../providers/payment_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../event_details/widgets/details_widgets.dart';
import '../../shell/web_page.dart';
import '../logic/booking_logic.dart';
import '../widgets/booking_widgets.dart';

/// M07 — Payment (`/payment/:bookingId`). Sandbox: test JazzCash /
/// EasyPaisa / card → MPIN/OTP → processing → confirm. Live: pay the
/// organizer directly, then send the TID + receipt for verification.
class PaymentScreen extends StatelessWidget {
  const PaymentScreen({super.key, required this.bookingId, this.gateway});

  final String bookingId;

  /// Tests inject a fast gateway.
  final PaymentGateway? gateway;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => PaymentProvider(
        bookingId: bookingId,
        bookings: c.read<BookingRepository?>(),
        details: c.read<EventDetailsRepository?>(),
        payouts: c.read<PayoutRepository?>(),
        settings: () => c.read<SettingsProvider>().settings,
        gateway: gateway ?? const SandboxPaymentGateway(),
      )..start(),
      child: const _PaymentView(),
    );
  }
}

class _PaymentView extends StatefulWidget {
  const _PaymentView();

  @override
  State<_PaymentView> createState() => _PaymentViewState();
}

class _PaymentViewState extends State<_PaymentView> {
  final _form = GlobalKey<FormState>();
  final _wallet = TextEditingController();
  final _walletName = TextEditingController();
  final _card = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  final _payer = TextEditingController();
  final _payerAccount = TextEditingController();
  final _tid = TextEditingController();
  XFile? _receipt;
  Uint8List? _receiptBytes;
  bool _summaryOpen = true;
  bool _leaving = false;

  @override
  void dispose() {
    for (final c in [
      _wallet,
      _walletName,
      _card,
      _expiry,
      _cvv,
      _payer,
      _payerAccount,
      _tid,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _leave(String location) {
    if (_leaving || !mounted) return;
    _leaving = true;
    context.pushReplacement(location);
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<String?> _askPin(PaymentMethod m) {
    final card = m == PaymentMethod.card;
    return AppBottomSheet.show<String>(
      context,
      title: card ? 'Enter OTP' : 'Enter ${m.label} MPIN',
      child: _PinSheet(length: card ? 6 : 4, otp: card),
    );
  }

  Future<void> _paySandbox(PaymentProvider p) async {
    final m = p.method;
    final b = p.booking;
    if (m == null || b == null || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    context.unfocus();
    final pin = await _askPin(m);
    if (pin == null || !mounted) return;
    try {
      final r = await p.paySandbox(
        m == PaymentMethod.card ? _card.text : _wallet.text,
      );
      if (r == null || !mounted) return;
      if (r.success) {
        _leave(RouteNames.paymentResult(b.id));
      } else {
        context.push(
          Uri(
            path: RouteNames.paymentResult(b.id),
            queryParameters: {
              'code': r.failure?.code ?? '',
              'txn': r.transactionId,
              'at': '${r.at.millisecondsSinceEpoch}',
            },
          ).toString(),
        );
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _finalize(PaymentProvider p) async {
    try {
      await p.finalize();
      _leave(RouteNames.paymentResult(p.bookingId));
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _pickReceipt() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (!mounted) return;
      setState(() {
        _receipt = f;
        _receiptBytes = bytes;
      });
    } catch (_) {
      if (mounted) {
        context.showToast('Could not open photos', type: ToastType.error);
      }
    }
  }

  Future<void> _submitLive(PaymentProvider p) async {
    final b = p.booking;
    final m = p.method;
    final receipt = _receipt;
    if (b == null || m == null || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    if (receipt == null) {
      context.showToast('Upload the payment receipt', type: ToastType.warning);
      return;
    }
    final to = p.payout?.receiver(m);
    final ok = await AppDialog.confirm(
      context,
      title: 'Submit for verification?',
      message:
          'Make sure you sent ${Formatters.currency(b.total)} to '
          '${to?.$1 ?? 'the organizer'}. A wrong or reused transaction ID '
          'will be rejected.',
      confirmLabel: 'Submit',
      icon: Icons.verified_user_outlined,
    );
    if (!ok || !mounted) return;
    try {
      await p.submitProof(
        payerName: _payer.text,
        payerAccount: _payerAccount.text,
        reference: _tid.text,
        receipt: receipt,
      );
      _leave(RouteNames.paymentResult(b.id));
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _cancel(PaymentProvider p) async {
    final b = p.booking;
    if (b == null) return;
    final ok = await AppDialog.destructive(
      context,
      title: 'Cancel booking?',
      message: 'Your held seats will be released for others.',
      confirmLabel: 'Cancel booking',
      cancelLabel: 'Keep',
    );
    if (!ok || !mounted) return;
    try {
      await p.cancel();
      if (!mounted) return;
      context.showToast('Booking cancelled', type: ToastType.success);
      _leaving = true;
      context.pop();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PaymentProvider>();
    context.watch<SettingsProvider>();
    final b = p.booking;
    final stage = p.stage;
    if (b == null || stage == null) return _state(p);
    // Paid / under review / expired → the result page shows what's next.
    if (stage != PaymentStage.holding && p.unconfirmed == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _leave(RouteNames.paymentResult(b.id)),
      );
      return const Scaffold(body: AppLoader());
    }
    return LoadingOverlay(
      isLoading: p.busy,
      message: p.isLive
          ? 'Uploading receipt…\nPlease keep the app open.'
          : 'Processing payment…\nPlease do not close the app.',
      child: LayoutBuilder(
        builder: (context, c) =>
            bookingWide(context, c) ? _web(p, b) : _phone(p, b),
      ),
    );
  }

  Widget _state(PaymentProvider p) {
    final Widget body;
    if (p.missing) {
      body = const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Booking not found',
        message: 'This booking no longer exists.',
      );
    } else if (p.error case final err?) {
      body = ErrorState(message: err.message, onRetry: p.retry);
    } else {
      body = const AppLoader();
    }
    return Scaffold(
      appBar: const AppAppBar(title: 'Payment', centerTitle: true),
      body: body,
    );
  }

  String _payLabel(PaymentProvider p, BookingModel b) => p.isLive
      ? 'Submit for Verification'
      : 'Pay ${Formatters.currency(b.total)}';

  VoidCallback? _onPay(PaymentProvider p) {
    if (p.busy || p.method == null) return null;
    return p.isLive ? () => _submitLive(p) : () => _paySandbox(p);
  }

  List<Widget> _main(PaymentProvider p, BookingModel b) {
    final pal = context.palette;
    return [
      if (p.unconfirmed != null)
        InfoBanner(
          type: BannerType.error,
          title: 'Payment received — finishing up',
          message:
              'Your test payment went through but saving failed. '
              'Check your internet and tap Retry.',
          actionLabel: 'Retry',
          onAction: () => _finalize(p),
        ),
      Text(
        'Select Payment Method',
        style: AppTextStyles.h3.copyWith(color: pal.textPrimary),
      ),
      if (p.isLive) ..._liveMethods(p, b) else ..._sandboxMethods(p),
    ];
  }

  Widget _phone(PaymentProvider p, BookingModel b) {
    final side = _side(p, b, button: false);
    final main = _main(p, b);
    final items = [side.first, side[1], ...main, ...side.skip(2)];
    return Scaffold(
      appBar: const AppAppBar(
        title: 'Payment',
        centerTitle: true,
        actions: [SecureChip()],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: AppSpacing.pageAll,
          children: [
            const BookingSteps(current: 1),
            AppSpacing.v20,
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) AppSpacing.v16,
              items[i].staggered(i),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BookingBottomBar(
        child: AppButton(
          label: _payLabel(p, b),
          icon: p.isLive ? Icons.send_rounded : Icons.lock_rounded,
          isLoading: p.busy,
          onPressed: _onPay(p),
        ),
      ),
    );
  }

  Widget _web(PaymentProvider p, BookingModel b) {
    final main = _main(p, b);
    final side = _side(p, b, button: true);
    return Scaffold(
      appBar: const AppAppBar(title: 'Payment', actions: [SecureChip()]),
      body: Form(
        key: _form,
        child: WebPage(
          children: [
            const BookingSteps(current: 1),
            AppSpacing.v32,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < main.length; i++) ...[
                        if (i > 0) AppSpacing.v16,
                        main[i].staggered(i),
                      ],
                    ],
                  ),
                ),
                AppSpacing.h24,
                SizedBox(
                  width: 380,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < side.length; i++) ...[
                        if (i > 0) AppSpacing.v16,
                        side[i].fadeInUp(delay: AppMotion.stagger * (i + 2)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// [0] timer, [1] order summary, then totals (+ button on web).
  List<Widget> _side(
    PaymentProvider p,
    BookingModel b, {
    required bool button,
  }) {
    final pal = context.palette;
    return [
      Center(
        child: HoldTimer(
          until: b.reservedUntil ?? DateTime.now(),
          onFinished: p.expire,
        ),
      ),
      _summary(p, b),
      if (!p.isLive) const SandboxStrip(),
      DetailsCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PriceRow(
              label: 'Subtotal',
              value: Formatters.currency(b.unitPrice * b.quantity),
            ),
            Divider(height: AppSpacing.lg, color: pal.border),
            PriceRow(
              label: 'Total',
              value: Formatters.currency(b.total),
              strong: true,
              valueColor: AppColors.primary,
            ),
            if (button) ...[
              AppSpacing.v16,
              AppButton(
                label: _payLabel(p, b),
                icon: p.isLive ? Icons.send_rounded : Icons.lock_rounded,
                isLoading: p.busy,
                onPressed: _onPay(p),
              ),
            ],
          ],
        ),
      ),
      Center(
        child: TextButton.icon(
          onPressed: p.busy ? null : () => _cancel(p),
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text('Cancel booking & release seats'),
          style: TextButton.styleFrom(foregroundColor: pal.textSecondary),
        ),
      ),
    ];
  }

  Widget _summary(PaymentProvider p, BookingModel b) {
    final pal = context.palette;
    return DetailsCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: AppRadius.brMd,
            onTap: () => setState(() => _summaryOpen = !_summaryOpen),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Order Summary',
                      style: AppTextStyles.title.copyWith(
                        color: pal.textPrimary,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _summaryOpen ? 0.5 : 0,
                    duration: AppMotion.normal,
                    child: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.normal,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: !_summaryOpen
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: BookingEventCard(
                      title: b.eventTitle,
                      subtitle:
                          'Qty: ${Formatters.ticketCount(b.quantity)} · Tier: ${b.tierName}',
                      startAt: b.eventStartAt,
                      imageUrl: p.event?.coverUrl ?? '',
                      thumb: 64,
                      trailing: Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.sm),
                        child: Text(
                          Formatters.currency(b.total),
                          style: AppTextStyles.title.copyWith(
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Sandbox ─────────────────────────

  List<Widget> _sandboxMethods(PaymentProvider p) {
    final pal = context.palette;
    Widget walletForm(PaymentMethod m) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Mobile Number',
          hint: '03XX-XXXXXXX',
          controller: _wallet,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          prefixIcon: Icons.phone_iphone_rounded,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          validator: PaymentValidators.wallet,
        ),
        if (m == PaymentMethod.jazzcash) ...[
          AppSpacing.v12,
          AppTextField(
            label: 'Account Name',
            hint: 'Muhammad Ali',
            controller: _walletName,
            textCapitalization: TextCapitalization.words,
            prefixIcon: Icons.person_outline_rounded,
            validator: PaymentValidators.name,
          ),
        ],
        AppSpacing.v8,
        Text(
          'You will receive a payment prompt on this number.',
          style: AppTextStyles.caption.copyWith(color: AppColors.success),
        ),
      ],
    );
    final cardForm = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Card Number',
          hint: '4242 4242 4242 4242',
          controller: _card,
          keyboardType: TextInputType.number,
          prefixIcon: Icons.credit_card_rounded,
          inputFormatters: [_CardFormatter()],
          validator: PaymentValidators.card,
        ),
        AppSpacing.v12,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppTextField(
                label: 'Expiry',
                hint: 'MM/YY',
                controller: _expiry,
                keyboardType: TextInputType.number,
                inputFormatters: [_ExpiryFormatter()],
                validator: PaymentValidators.expiry,
              ),
            ),
            AppSpacing.h12,
            Expanded(
              child: AppTextField(
                label: 'CVV',
                hint: '123',
                controller: _cvv,
                obscure: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                validator: PaymentValidators.cvv,
              ),
            ),
          ],
        ),
      ],
    );
    return [
      for (final m in p.methods)
        MethodCard(
          method: m,
          selected: p.method == m,
          onTap: () => p.selectMethod(m),
          subtitle: m == PaymentMethod.card
              ? 'Debit / Credit Card'
              : 'Mobile Account',
          child: m == PaymentMethod.card ? cardForm : walletForm(m),
        ),
      DetailsCard(
        child: Row(
          children: [
            Icon(Icons.science_outlined, color: pal.textSecondary),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sandbox Mode',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: pal.textPrimary,
                    ),
                  ),
                  Text(
                    'Test payments only — no real money. Number ending 0000 '
                    '= insufficient balance, 1111 = timeout.',
                    style: AppTextStyles.caption.copyWith(
                      color: pal.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.h8,
            StatusBadge.custom(
              label: 'TEST',
              color: AppColors.info,
              dense: true,
            ),
          ],
        ),
      ),
    ];
  }

  // ───────────────────────── Live ─────────────────────────

  List<Widget> _liveMethods(PaymentProvider p, BookingModel b) {
    final pal = context.palette;
    if (!p.payoutLoaded) {
      return const [SkeletonBox(height: 120, radius: AppRadius.lg)];
    }
    if (p.methods.isEmpty) {
      return const [
        InfoBanner(
          type: BannerType.error,
          title: 'Online payment unavailable',
          message:
              "The organizer hasn't added payment accounts yet. Cancel this "
              'booking and try again later.',
        ),
      ];
    }
    final m = p.method;
    final to = m == null ? null : p.payout?.receiver(m);
    return [
      const InfoBanner(
        icon: Icons.verified_user_outlined,
        title: 'Pay the organizer directly',
        message:
            '1. Send the exact amount to the account below.\n'
            '2. Enter your transaction ID (TID) and upload the receipt.\n'
            '3. The organizer verifies it and your ticket appears here.',
      ),
      for (final method in p.methods)
        MethodCard(
          method: method,
          selected: m == method,
          onTap: () => p.selectMethod(method),
          subtitle: method == PaymentMethod.bank
              ? 'IBFT / Raast transfer'
              : 'Send money to wallet',
          child: to == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (to.$3 case final bank?)
                      KeyValueRow(label: 'Bank', value: bank),
                    KeyValueRow(label: 'Account title', value: to.$1),
                    KeyValueRow(
                      label: method == PaymentMethod.bank ? 'IBAN' : 'Number',
                      value: to.$2,
                      copyable: true,
                    ),
                    KeyValueRow(
                      label: 'Amount',
                      value: Formatters.currency(b.total),
                      copyable: true,
                      valueStyle: AppTextStyles.title.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
        ),
      DetailsCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Your payment details',
              style: AppTextStyles.title.copyWith(color: pal.textPrimary),
            ),
            AppSpacing.v12,
            AppTextField(
              label: 'Sender name',
              hint: 'Name on your account',
              controller: _payer,
              isRequired: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              prefixIcon: Icons.person_outline_rounded,
              validator: PaymentValidators.name,
            ),
            AppSpacing.v12,
            AppTextField(
              label: m == PaymentMethod.bank
                  ? 'Your IBAN / account number'
                  : 'Your wallet number',
              hint: m == PaymentMethod.bank ? 'PK36…' : '03XXXXXXXXX',
              controller: _payerAccount,
              isRequired: true,
              textInputAction: TextInputAction.next,
              prefixIcon: Icons.account_balance_wallet_outlined,
              inputFormatters: [LengthLimitingTextInputFormatter(34)],
              validator: PaymentValidators.account,
            ),
            AppSpacing.v12,
            AppTextField(
              label: 'Transaction ID (TID)',
              hint: 'e.g. 8F3K2L9Q1Z',
              controller: _tid,
              isRequired: true,
              textCapitalization: TextCapitalization.characters,
              prefixIcon: Icons.tag_rounded,
              inputFormatters: [LengthLimitingTextInputFormatter(30)],
              helperText: 'Shown in the SMS / receipt after you send money',
              validator: PaymentValidators.reference,
            ),
            AppSpacing.v16,
            _ReceiptPicker(bytes: _receiptBytes, onPick: _pickReceipt),
          ],
        ),
      ),
    ];
  }
}

/// Receipt upload box with preview.
class _ReceiptPicker extends StatelessWidget {
  const _ReceiptPicker({required this.bytes, required this.onPick});

  final Uint8List? bytes;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final img = bytes;
    return AppPressable(
      onTap: onPick,
      semanticLabel: 'Upload payment receipt',
      child: AnimatedContainer(
        duration: AppMotion.normal,
        height: img == null ? 96 : 180,
        decoration: BoxDecoration(
          color: p.surfaceVariant,
          borderRadius: AppRadius.brMd,
          border: Border.all(
            color: img == null ? p.border : AppColors.success,
            width: img == null ? 1 : 1.6,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: img == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.upload_file_rounded, color: p.textSecondary),
                  AppSpacing.v4,
                  Text(
                    'Upload payment receipt (screenshot)',
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(img, fit: BoxFit.cover),
                  Positioned(
                    right: AppSpacing.sm,
                    bottom: AppSpacing.sm,
                    child: StatusBadge.custom(
                      label: 'Change',
                      color: AppColors.primary,
                      dense: true,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Simulated MPIN / OTP entry (sandbox).
class _PinSheet extends StatefulWidget {
  const _PinSheet({required this.length, required this.otp});

  final int length;
  final bool otp;

  @override
  State<_PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<_PinSheet> {
  final _pin = TextEditingController();
  final _key = GlobalKey<FormState>();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _submit() {
    if (_key.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_pin.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Form(
      key: _key,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.otp
                ? 'Enter the ${widget.length}-digit code sent to your phone.'
                : 'Approve the payment with your ${widget.length}-digit MPIN.',
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v16,
          AppTextField(
            label: widget.otp ? 'OTP' : 'MPIN',
            controller: _pin,
            autofocus: true,
            obscure: !widget.otp,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            prefixIcon: Icons.password_rounded,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(widget.length),
            ],
            onSubmitted: (_) => _submit(),
            validator: (v) => PaymentValidators.pin(v, widget.length),
          ),
          AppSpacing.v8,
          Text(
            'Sandbox: any ${widget.length} digits work.',
            style: AppTextStyles.caption.copyWith(color: p.textHint),
          ),
          AppSpacing.v16,
          AppButton(label: 'Confirm Payment', onPressed: _submit),
        ],
      ),
    );
  }
}

/// `4242424242424242` → `4242 4242 4242 4242`.
class _CardFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue _, TextEditingValue v) {
    final d = PaymentValidators.digits(v.text);
    final cut = d.length > 19 ? d.substring(0, 19) : d;
    final out = StringBuffer();
    for (var i = 0; i < cut.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.write(cut[i]);
    }
    final text = out.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// `1228` → `12/28`.
class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    var d = PaymentValidators.digits(v.text);
    if (d.length > 4) d = d.substring(0, 4);
    final deleting = v.text.length < old.text.length;
    final text = d.length > 2 || (d.length == 2 && !deleting)
        ? '${d.substring(0, 2)}/${d.substring(2)}'
        : d;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
