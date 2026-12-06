import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/payout_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/payment_verification_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../approvals/widgets/approval_widgets.dart';
import '../../event_details/widgets/details_widgets.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../widgets/booking_widgets.dart';

/// M07 — Organizer Payments (`/o/payments`): live-mode payment proofs to approve or
/// reject (TID + receipt), decision history and payout accounts.
class VerifyPaymentsScreen extends StatelessWidget {
  const VerifyPaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => PaymentVerificationProvider(
        auth: c.read<AuthProvider>(),
        bookings: c.read<BookingRepository?>(),
        payouts: c.read<PayoutRepository?>(),
      )..start(),
      child: const _VerifyView(),
    );
  }
}

class _VerifyView extends StatefulWidget {
  const _VerifyView();

  @override
  State<_VerifyView> createState() => _VerifyViewState();
}

class _VerifyViewState extends State<_VerifyView> {
  int _tab = 0;
  String? _selected;

  void _setTab(PaymentVerificationProvider q, int i) {
    setState(() => _tab = i);
    if (i == 1 && !q.historyAsked) q.loadHistory(refresh: true);
  }

  Future<void> _payoutAccounts(PaymentVerificationProvider q) async {
    await context.push(RouteNames.organizerPayoutAccounts);
    if (mounted) await q.loadPayout();
  }

  Future<void> _approve(PaymentVerificationProvider q, BookingModel b) async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Approve payment?',
      message:
          'Confirm that ${Formatters.currency(b.total)} with TID '
          '${b.payment?.reference ?? '—'} reached your '
          '${b.paymentMethod.label} account. The ticket is issued instantly.',
      confirmLabel: 'Approve',
      icon: Icons.verified_rounded,
      color: AppColors.success,
    );
    if (!ok || !mounted) return;
    try {
      await q.approve(b);
      if (mounted) {
        context.showToast(
          'Payment approved — ticket issued',
          type: ToastType.success,
        );
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _reject(
    PaymentVerificationProvider q,
    BookingModel b,
    bool wide,
  ) async {
    final input = await showRejectForm(
      context,
      wide: wide,
      title: 'Reject Payment',
      confirmLabel: 'Reject Payment',
      quickReasons: false,
      feedback: false,
    );
    if (input == null || !mounted) return;
    try {
      await q.reject(b, input.reason);
      if (mounted) {
        context.showToast(
          'Payment rejected — seats released',
          type: ToastType.success,
        );
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  void _receipt(BookingModel b) {
    final url = b.payment?.proofUrl ?? '';
    if (url.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: AppNetworkImage(url: url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: AppSpacing.sm,
              right: AppSpacing.sm,
              child: IconButton.filledTonal(
                tooltip: 'Close',
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  _ProofCard _card(
    PaymentVerificationProvider q,
    BookingModel b, {
    required bool wide,
  }) => _ProofCard(
    booking: b,
    busy: q.isBusy(b.id),
    onApprove: () => _approve(q, b),
    onReject: () => _reject(q, b, wide),
    onReceipt: () => _receipt(b),
  );

  // ───────────────────────── Shared pieces ─────────────────────────

  List<Widget> _banners(PaymentVerificationProvider q) {
    final sandbox = context.watch<SettingsProvider>().settings.isSandbox;
    final pal = context.palette;
    final payout = q.payout;
    return [
      if (sandbox)
        const InfoBanner(
          icon: Icons.science_outlined,
          title: 'Sandbox mode is on',
          message:
              'Test payments confirm automatically. Proofs appear here when '
              'the admin switches payments to Live mode.',
        ),
      if (q.payoutLoaded && !(payout?.hasAny ?? false))
        InfoBanner(
          type: BannerType.warning,
          title: 'Add your payout accounts',
          message:
              'In Live mode students pay you directly. Add JazzCash, '
              'EasyPaisa or bank details first.',
          actionLabel: 'Add now',
          onAction: () => _payoutAccounts(q),
        )
      else if (payout != null)
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppColors.primary,
              ),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  'Payout: ${payout.methods.map((m) => m.label).join(' · ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: pal.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _payoutAccounts(q),
                child: const Text('Edit'),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _tabs(PaymentVerificationProvider q) => SegmentedTabs(
    tabs: const ['To verify', 'History'],
    selectedIndex: _tab,
    counts: [q.queue.length, null],
    onChanged: (i) => _setTab(q, i),
  );

  Widget? _queueState(PaymentVerificationProvider q) {
    if (q.error case final err?) {
      return ErrorState(message: err.message, onRetry: q.retry);
    }
    if (q.loading) {
      return const ShimmerList(
        itemCount: 3,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (q.queue.isEmpty) {
      return const EmptyState(
        icon: Icons.verified_outlined,
        title: 'All caught up',
        message: 'New payment proofs appear here instantly.',
      );
    }
    return null;
  }

  Widget _historyMore(PaymentVerificationProvider q) {
    if (q.historyLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: AppLoader(),
      );
    }
    if (!q.historyMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Center(
        child: AppButton.outline(
          label: 'Load more',
          fullWidth: false,
          size: AppButtonSize.sm,
          onPressed: q.loadHistory,
        ),
      ),
    );
  }

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(PaymentVerificationProvider q) {
    final List<Widget> body;
    if (_tab == 0) {
      body = switch (_queueState(q)) {
        final s? => [s],
        null => [
          for (final (i, b) in q.queue.indexed) ...[
            if (i > 0) AppSpacing.v12,
            _card(q, b, wide: false).staggered(i),
          ],
        ],
      };
    } else if (q.history.isEmpty && !q.historyLoading) {
      body = const [
        EmptyState(
          icon: Icons.history_rounded,
          title: 'No decisions yet',
          message: 'Approved and rejected payments show up here.',
        ),
      ];
    } else {
      body = [
        for (final (i, b) in q.history.indexed)
          _HistoryTile(booking: b).staggered(i),
        _historyMore(q),
      ];
    }
    return RefreshIndicator(
      onRefresh: () async {
        q.retry();
        if (_tab == 1) await q.loadHistory(refresh: true);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.huge,
        ),
        children: [
          for (final b in _banners(q)) ...[b.fadeInUp(), AppSpacing.v12],
          _tabs(q),
          AppSpacing.v16,
          ...body,
        ],
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _queueTable(PaymentVerificationProvider q, BookingModel? sel) {
    final pal = context.palette;
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: AppRadius.brLg,
        child: ApprovalTable(
          columns: const [
            ('Student', 3),
            ('Event', 4),
            ('Amount', 2),
            ('TID', 3),
            ('Sent', 2),
          ],
          rows: [
            for (final b in q.queue)
              (
                key: ValueKey(b.id),
                onTap: () => setState(() => _selected = b.id),
                cells: [
                  ApprovalTable.text(
                    context,
                    b.holderName,
                    b.holderRoll,
                    b.id == sel?.id ? AppColors.primary : null,
                  ),
                  ApprovalTable.text(
                    context,
                    b.eventTitle,
                    '${b.quantity} × ${b.tierName}',
                  ),
                  ApprovalTable.text(
                    context,
                    Formatters.currency(b.total),
                    b.paymentMethod.label,
                  ),
                  ApprovalTable.text(context, b.payment?.reference ?? '—'),
                  ApprovalTable.text(
                    context,
                    switch (b.payment?.submittedAt) {
                      final at? => Formatters.relative(at),
                      null => '',
                    },
                    null,
                    pal.textSecondary,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _historyTable(PaymentVerificationProvider q) {
    if (q.history.isEmpty && !q.historyLoading) {
      return const EmptyState(
        icon: Icons.history_rounded,
        title: 'No decisions yet',
        message: 'Approved and rejected payments show up here.',
      );
    }
    return Column(
      children: [
        AppCard(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: AppRadius.brLg,
            child: ApprovalTable(
              columns: const [
                ('Student', 3),
                ('Event', 4),
                ('Amount', 2),
                ('Decision', 2),
                ('Reason', 4),
                ('When', 2),
              ],
              rows: [
                for (final b in q.history)
                  (
                    key: ValueKey(b.id),
                    onTap: () {},
                    cells: [
                      ApprovalTable.text(context, b.holderName, b.holderRoll),
                      ApprovalTable.text(context, b.eventTitle, b.tierName),
                      ApprovalTable.text(
                        context,
                        Formatters.currency(b.total),
                        b.payment?.reference,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _DecisionChip(booking: b),
                      ),
                      ApprovalTable.text(context, b.rejectionReason ?? '—'),
                      ApprovalTable.text(
                        context,
                        Formatters.relative(b.updatedAt ?? b.createdAt),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        _historyMore(q),
      ],
    );
  }

  Widget _web(PaymentVerificationProvider q) {
    final pal = context.palette;
    final queue = q.queue;
    final sel = queue.isEmpty
        ? null
        : queue.firstWhere((b) => b.id == _selected, orElse: () => queue.first);
    final Widget content;
    if (_tab == 1) {
      content = _historyTable(q);
    } else if (_queueState(q) case final s?) {
      content = s;
    } else {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _queueTable(q, sel)),
          AppSpacing.h24,
          SizedBox(
            width: 400,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: sel == null
                  ? const SizedBox.shrink()
                  : KeyedSubtree(
                      key: ValueKey(sel.id),
                      child: _card(q, sel, wide: true),
                    ),
            ),
          ),
        ],
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1): () => _setTab(q, 0),
        const SingleActivator(LogicalKeyboardKey.digit2): () => _setTab(q, 1),
      },
      child: Focus(
        autofocus: true,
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
                        'Payment verification',
                        style: AppTextStyles.h2.copyWith(
                          color: pal.textPrimary,
                        ),
                      ),
                      AppSpacing.v4,
                      Text(
                        'Match the TID and amount with your wallet / bank '
                        'statement, then approve. Oldest first.',
                        style: AppTextStyles.caption.copyWith(
                          color: pal.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Payout accounts',
                  onPressed: () => _payoutAccounts(q),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () {
                    q.retry();
                    if (_tab == 1) q.loadHistory(refresh: true);
                  },
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            AppSpacing.v20,
            for (final b in _banners(q)) ...[b, AppSpacing.v16],
            Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: 'Keys 1 · 2',
                child: SizedBox(width: 420, child: _tabs(q)),
              ),
            ),
            AppSpacing.v20,
            content,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = context.watch<PaymentVerificationProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = bookingWide(context, c);
        // Web: the page bar has the title and Back.
        return Scaffold(
          appBar: wide
              ? null
              : const AppAppBar(
                  title: 'Payments',
                  actions: [NotificationBellButton()],
                ),
          body: SafeArea(top: false, child: wide ? _web(q) : _phone(q)),
        );
      },
    );
  }
}

/// One proof: student, amount, TID, sender, receipt, approve / reject.
class _ProofCard extends StatelessWidget {
  const _ProofCard({
    required this.booking,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onReceipt,
  });

  final BookingModel booking;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onReceipt;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = booking;
    final proof = b.payment;
    return DetailsCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppAvatar(name: b.holderName, size: 40),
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
                      b.holderRoll ?? '',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                Formatters.currency(b.total),
                style: AppTextStyles.h3.copyWith(color: AppColors.primary),
              ),
            ],
          ),
          AppSpacing.v8,
          Text(
            '${b.eventTitle} · ${b.quantity} × ${b.tierName}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v12,
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: p.surfaceVariant,
              borderRadius: AppRadius.brMd,
            ),
            child: Column(
              children: [
                KeyValueRow(label: 'Method', value: b.paymentMethod.label),
                KeyValueRow(
                  label: 'TID',
                  value: proof?.reference ?? '—',
                  copyable: proof != null,
                  valueStyle: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                KeyValueRow(label: 'Sender', value: proof?.payerName ?? '—'),
                KeyValueRow(
                  label: 'From account',
                  value: proof?.payerAccount ?? '—',
                ),
                if (proof != null)
                  KeyValueRow(
                    label: 'Sent',
                    value: Formatters.friendlyDateTime(proof.submittedAt),
                  ),
              ],
            ),
          ),
          if ((proof?.proofUrl ?? '').isNotEmpty) ...[
            AppSpacing.v12,
            AppPressable(
              onTap: onReceipt,
              semanticLabel: 'Open receipt',
              child: ClipRRect(
                borderRadius: AppRadius.brMd,
                child: Stack(
                  children: [
                    AppNetworkImage(
                      url: proof!.proofUrl,
                      height: 150,
                      width: double.infinity,
                    ),
                    Positioned(
                      right: AppSpacing.sm,
                      bottom: AppSpacing.sm,
                      child: StatusBadge.custom(
                        label: 'Tap to zoom',
                        color: Colors.black87,
                        dense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          AppSpacing.v16,
          Row(
            children: [
              Expanded(
                child: AppButton.outline(
                  label: 'Reject',
                  color: AppColors.error,
                  size: AppButtonSize.md,
                  onPressed: busy ? null : onReject,
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: AppButton(
                  label: 'Approve',
                  icon: Icons.check_rounded,
                  color: AppColors.success,
                  size: AppButtonSize.md,
                  isLoading: busy,
                  onPressed: busy ? null : onApprove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DecisionChip extends StatelessWidget {
  const _DecisionChip({required this.booking});

  final BookingModel booking;

  @override
  Widget build(BuildContext context) {
    final ok = booking.isConfirmed;
    return AppChip(
      dense: true,
      icon: ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
      color: ok ? AppColors.success : AppColors.error,
      label: ok ? 'Approved' : 'Rejected',
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.booking});

  final BookingModel booking;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = booking;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: b.holderName, size: 36),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.holderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
                Text(
                  '${b.eventTitle} · ${Formatters.currency(b.total)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                if (b.rejectionReason case final r? when r.isNotEmpty)
                  Text(
                    r,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.error,
                    ),
                  ),
              ],
            ),
          ),
          AppSpacing.h8,
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _DecisionChip(booking: b),
              AppSpacing.v4,
              Text(
                Formatters.relative(b.updatedAt ?? b.createdAt),
                style: AppTextStyles.caption.copyWith(color: p.textHint),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
