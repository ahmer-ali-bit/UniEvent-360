import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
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
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../data/services/qr_crypto_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/walk_in_provider.dart';
import '../../booking/widgets/ticket_actions.dart';
import '../logic/inventory_logic.dart';
import '../widgets/inventory_widgets.dart';

/// M20 — Issue Walk-in Ticket (`/o/event/:id/walk-in`).
class WalkInScreen extends StatelessWidget {
  const WalkInScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => WalkInProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<InventoryRepository?>(),
        eventId: eventId,
        initial: initial,
        maxPerStudent: c
            .read<SettingsProvider>()
            .settings
            .maxTicketsPerUserPerEvent,
      )..start(),
      child: const _WalkInView(),
    );
  }
}

class _WalkInView extends StatefulWidget {
  const _WalkInView();

  @override
  State<_WalkInView> createState() => _WalkInViewState();
}

class _WalkInViewState extends State<_WalkInView> {
  final _roll = TextEditingController();
  final _name = TextEditingController();

  WalkInProvider get _w => context.read<WalkInProvider>();

  @override
  void dispose() {
    _roll.dispose();
    _name.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _issue(bool wide) async {
    final w = _w;
    FocusScope.of(context).unfocus();
    try {
      await w.issue();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
      return;
    }
    final r = w.result;
    if (r == null || !mounted) return;
    final again = await showInventoryPanel<bool>(
      context,
      wide: wide,
      title: 'Ticket Issued',
      dismissible: false,
      builder: (ctx) => _IssuedView(
        booking: r.$1,
        tickets: r.$2,
        endAt: w.event?.endAt,
        onAnother: () => Navigator.of(ctx).pop(true),
        onDone: () => Navigator.of(ctx).pop(false),
      ),
    );
    if (!mounted) return;
    if (again ?? false) {
      _roll.clear();
      _name.clear();
      w.reset();
    } else {
      context.pop();
    }
  }

  /// Shows an issued walk-in again (QR + Save / Share PDF).
  Future<void> _reopen(BookingModel b, bool wide) async {
    final w = _w;
    final List<TicketModel> tickets;
    try {
      tickets = await w.ticketsOf(b);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
      return;
    }
    if (!mounted) return;
    final active = [
      for (final t in tickets)
        if (t.status != TicketStatus.cancelled &&
            t.status != TicketStatus.refunded)
          t,
    ];
    if (active.isEmpty) {
      context.showToast('No active tickets on this booking');
      return;
    }
    await showInventoryPanel<void>(
      context,
      wide: wide,
      title: 'Walk-in Ticket',
      builder: (ctx) => _IssuedView(
        booking: b,
        tickets: active,
        endAt: w.event?.endAt,
        onDone: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _label(String text, {bool required = false}) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: AppColors.error),
              ),
          ],
        ),
        style: AppTextStyles.label.copyWith(color: p.textPrimary),
      ),
    );
  }

  Widget? _rollSuffix(WalkInProvider w) => switch (w.rollState) {
    RollState.looking => const Padding(
      padding: EdgeInsets.all(AppSpacing.md),
      child: SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
    RollState.linked || RollState.unregistered => const Icon(
      Icons.check_rounded,
      color: AppColors.success,
    ),
    RollState.failed => const Icon(
      Icons.error_outline_rounded,
      color: AppColors.error,
    ),
    RollState.invalid when w.rollError != null => const Icon(
      Icons.error_outline_rounded,
      color: AppColors.error,
    ),
    _ => null,
  };

  Widget _rollHint(WalkInProvider w) {
    final (text, color) = switch (w.rollState) {
      RollState.looking => (
        'Looking up the student…',
        context.palette.textSecondary,
      ),
      RollState.linked => (
        'App account found — ticket goes to their wallet',
        AppColors.success,
      ),
      RollState.unregistered => (
        'Department detected · no app account, type the name',
        AppColors.success,
      ),
      RollState.failed ||
      RollState.invalid => (w.rollError ?? '', AppColors.error),
      RollState.empty => ('', AppColors.success),
    };
    return AnimatedSwitcher(
      duration: AppMotion.fast,
      child: text.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              key: ValueKey(text),
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                text,
                style: AppTextStyles.caption.copyWith(color: color),
              ),
            ),
    );
  }

  Widget _nameField(WalkInProvider w) {
    if (w.rollState == RollState.linked) {
      return AppTextField(
        key: ValueKey('locked-${w.name}'),
        initialValue: w.name,
        locked: true,
      );
    }
    final open = w.rollState == RollState.unregistered;
    final error = open && _name.text.trim().isNotEmpty
        ? InventoryLogic.holderName(_name.text)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          controller: _name,
          enabled: open,
          hint: open ? 'Student full name' : 'Enter the roll number first',
          maxLength: InventoryLogic.nameMax,
          showCounter: false,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: w.setName,
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              error,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ),
      ],
    );
  }

  Widget? _department(WalkInProvider w) {
    final h = w.preview;
    if (h == null) return null;
    final name = h.departmentName;
    final ok = name != null;
    final color = ok ? AppColors.success : AppColors.warning;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: AppRadius.brPill,
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                name ?? 'Department not detected',
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            AppSpacing.h8,
            Icon(
              ok ? Icons.check_rounded : Icons.help_outline_rounded,
              size: 16,
              color: color,
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: AppMotion.normal);
  }

  List<Widget> _student(WalkInProvider w) {
    final dept = _department(w);
    return [
      _label('Student Roll Number', required: true),
      AppTextField(
        controller: _roll,
        hint: 'e.g. S23BINFT1M01017',
        prefixIcon: Icons.badge_outlined,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        suffix: _rollSuffix(w),
        onChanged: w.setRoll,
      ),
      _rollHint(w),
      AppSpacing.v16,
      _label(
        w.rollState == RollState.linked ? 'Name (from app account)' : 'Name',
        required: w.rollState != RollState.linked,
      ),
      _nameField(w),
      if (dept != null) ...[AppSpacing.v16, _label('Department'), dept],
    ];
  }

  List<Widget> _ticket(WalkInProvider w, EventModel e) {
    final p = context.palette;
    final tiers = e.sortedTiers;
    return [
      _label('Tier', required: true),
      AppDropdown<String>(
        items: [for (final t in tiers) t.id],
        value: w.tierId,
        itemLabel: (id) {
          final t = e.tiers[id];
          final left = w.inventoryOf(id)?.available ?? 0;
          return '${t?.name ?? id} '
              '(${left == 0 ? 'sold out' : '$left available'})';
        },
        onChanged: (id) {
          if (id != null) w.setTier(id);
        },
      ),
      AppSpacing.v16,
      Row(
        children: [
          Expanded(
            child: Text(
              'Quantity',
              style: AppTextStyles.label.copyWith(color: p.textPrimary),
            ),
          ),
          QuantitySelector(
            value: w.quantity,
            max: w.maxQuantity < 1 ? 1 : w.maxQuantity,
            onChanged: w.maxQuantity < 1 ? null : w.setQuantity,
          ),
        ],
      ),
    ];
  }

  Widget _price(WalkInProvider w) {
    final p = context.palette;
    final rate = w.free
        ? 'Complimentary ticket'
        : switch (w.pricingType) {
            PricingType.outsider => 'Outsider rate applicable',
            _ => 'Student rate applicable',
          };
    return AnimatedContainer(
      duration: AppMotion.normal,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.sell_outlined, color: AppColors.success, size: 20),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rate,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${w.quantity} × '
                  '${Formatters.currency(w.unitPrice, freeLabel: true)}',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Total',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              AnimatedCount(
                value: w.total,
                formatter: Formatters.currency,
                style: AppTextStyles.h3.copyWith(color: AppColors.success),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _choice({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    final color = selected ? AppColors.primary : p.textSecondary;
    return Semantics(
      selected: selected,
      button: true,
      child: AppPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary.withValues(alpha: 0.08) : null,
            borderRadius: AppRadius.brMd,
            border: Border.all(
              color: selected ? AppColors.primary : p.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: color,
              ),
              AppSpacing.h8,
              Icon(icon, size: 18, color: color),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _payment(WalkInProvider w) {
    final p = context.palette;
    final choices = [
      for (final m in WalkInPay.values)
        _choice(
          label: m.label,
          icon: switch (m) {
            WalkInPay.cash => Icons.payments_outlined,
            WalkInPay.account => Icons.account_balance_outlined,
            WalkInPay.free => Icons.card_giftcard_rounded,
          },
          selected: w.pay == m,
          onTap: () => w.setPay(m),
        ),
    ];
    return [
      _label('Payment Method', required: true),
      if (w.priceIsZero)
        Text(
          'Free ticket — no payment needed.',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        )
      else
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 560 ? 3 : (c.maxWidth >= 340 ? 2 : 1);
            const gap = AppSpacing.sm;
            final width = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final x in choices) SizedBox(width: width, child: x),
              ],
            );
          },
        ),
      if (w.total > 0) ...[
        AppSpacing.v8,
        InkWell(
          borderRadius: AppRadius.brSm,
          onTap: () => w.setCashConfirmed(!w.cashConfirmed),
          child: Row(
            children: [
              Checkbox(
                value: w.cashConfirmed,
                onChanged: (v) => w.setCashConfirmed(v ?? false),
              ),
              Expanded(
                child: Text(
                  w.pay == WalkInPay.account
                      ? 'I confirm ${Formatters.currency(w.total)} was '
                            'received in my account'
                      : 'I confirm ${Formatters.currency(w.total)} cash '
                            'was received',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _issueButton(WalkInProvider w, bool wide) => AppButton(
    label: 'Issue Ticket',
    icon: Icons.confirmation_number_outlined,
    isLoading: w.issuing,
    onPressed: w.canIssue ? () => _issue(wide) : null,
  );

  List<Widget> _checks(WalkInProvider w) {
    final (open, why) = w.open;
    final (attend, reason) = w.attend;
    return [
      if (!open) CheckLine(ok: false, label: why ?? 'Walk-in sales closed'),
      CheckLine(
        ok: w.inventoryOk,
        label: w.inventoryOk
            ? 'Inventory available'
            : 'Not enough seats left in this tier',
      ),
      if (w.preview != null) ...[
        AppSpacing.v8,
        CheckLine(
          ok: attend,
          label: attend ? 'Student can attend' : reason ?? '',
        ),
      ],
    ];
  }

  Widget? _state(WalkInProvider w) {
    if (context.read<InventoryRepository?>() == null) {
      return const EmptyState(
        icon: Icons.point_of_sale_outlined,
        title: 'Walk-in unavailable',
        message: 'Connect Firebase to issue tickets at the counter.',
      );
    }
    if (w.loading) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (w.event == null) {
      if (w.error case final err?) {
        return ErrorState(message: err.message, onRetry: w.start);
      }
      return EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'Event not found',
        message: 'It may have been deleted or the link is wrong.',
        actionLabel: 'Back to bookings',
        onAction: () => context.go(RouteNames.organizerBookings),
      );
    }
    return null;
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(WalkInProvider w, EventModel e) => ListView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.page,
      AppSpacing.sm,
      AppSpacing.page,
      AppSpacing.huge,
    ),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      InventoryEventTile(event: e, now: w.now).staggered(0),
      AppSpacing.v20,
      ..._student(w),
      AppSpacing.v20,
      ..._ticket(w, e),
      AppSpacing.v16,
      _price(w).fadeInUp(),
      AppSpacing.v16,
      ..._payment(w),
      AppSpacing.v16,
      _issueButton(w, false),
      AppSpacing.v12,
      ..._checks(w),
      AppSpacing.v24,
      Text(
        'Issued Walk-in Tickets',
        style: AppTextStyles.h3.copyWith(color: context.palette.textPrimary),
      ),
      AppSpacing.v12,
      ..._history(w, false),
    ],
  );

  List<Widget> _history(WalkInProvider w, bool wide) {
    final p = context.palette;
    if (w.history.isEmpty) {
      return [
        if (w.historyLoading)
          const ShimmerList(
            itemCount: 2,
            layout: ShimmerLayout.card,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
          )
        else
          Text(
            'Tickets you issue at the counter appear here.',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
      ];
    }
    return [
      for (final (i, b) in w.history.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _HistoryTile(
            booking: b,
            onOpen: w.canReopen && b.status == BookingStatus.confirmed
                ? () => _reopen(b, wide)
                : null,
          ).staggered(i),
        ),
      if (w.historyMore)
        Center(
          child: TextButton.icon(
            onPressed: w.historyLoading
                ? null
                : () => w.loadHistory(more: true),
            icon: const Icon(Icons.expand_more_rounded),
            label: const Text('Show more'),
          ),
        ),
      if (!w.canReopen)
        Text(
          'The event is over — issued tickets can no longer be reopened.',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
    ];
  }

  Widget _section(String title, List<Widget> children) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTextStyles.h3.copyWith(color: p.textPrimary)),
          AppSpacing.v16,
          ...children,
        ],
      ),
    );
  }

  Widget _web(WalkInProvider w, EventModel e) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.xxl),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _section('Student', _student(w)).staggered(0),
                  AppSpacing.v20,
                  _section('Ticket', [
                    ..._ticket(w, e),
                    AppSpacing.v20,
                    ..._payment(w),
                  ]).staggered(1),
                ],
              ),
            ),
            AppSpacing.h24,
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InventoryEventTile(event: e, now: w.now).staggered(1),
                  AppSpacing.v16,
                  _price(w).staggered(2),
                  AppSpacing.v16,
                  _issueButton(w, true),
                  AppSpacing.v12,
                  ..._checks(w),
                  AppSpacing.v20,
                  _section('Issued Walk-in Tickets', _history(w, true)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WalkInProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final state = _state(w);
        final e = w.event;
        final Widget body = state != null || e == null
            ? SingleChildScrollView(
                padding: AppSpacing.pageAll,
                child: state ?? const SizedBox.shrink(),
              )
            : (wide ? _web(w, e) : _phone(w, e));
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
                        child: CleanHeader(main: 'Walk-in', soft: 'Ticket'),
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

/// Success: the QR of every seat, PDF and "Issue another".
class _IssuedView extends StatefulWidget {
  const _IssuedView({
    required this.booking,
    required this.tickets,
    required this.endAt,
    this.onAnother,
    required this.onDone,
  });

  final BookingModel booking;
  final List<TicketModel> tickets;
  final DateTime? endAt;

  /// Null when an issued ticket is reopened from the history.
  final VoidCallback? onAnother;
  final VoidCallback onDone;

  @override
  State<_IssuedView> createState() => _IssuedViewState();
}

class _IssuedViewState extends State<_IssuedView> {
  final _qr = QrCryptoService.fromConfig();
  late final List<String?> _codes = [
    for (final t in widget.tickets) _qr?.encode(t.ticketId, t.eventId),
  ];
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = widget.booking;
    final n = widget.tickets.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          widget.onAnother == null
              ? Icons.confirmation_number_rounded
              : Icons.check_circle_rounded,
          color: widget.onAnother == null
              ? AppColors.primary
              : AppColors.success,
          size: 56,
        ).animate().scale(duration: AppMotion.slow, curve: AppMotion.bounce),
        AppSpacing.v8,
        Text(
          b.holderName,
          textAlign: TextAlign.center,
          style: AppTextStyles.h3.copyWith(color: p.textPrimary),
        ),
        Text(
          '${b.quantity} × ${b.tierName} · '
          '${Formatters.currency(b.total, freeLabel: true)} · ${b.bookingCode}',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v16,
        if (_qr == null)
          const InfoBanner(
            type: BannerType.warning,
            message:
                'QR keys are missing — the ticket is saved, show the '
                'booking code at the gate.',
          )
        else ...[
          SizedBox(
            height: 220,
            child: PageView.builder(
              itemCount: n,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) =>
                  Center(child: QrDisplay(data: _codes[i] ?? '', maxSize: 200)),
            ),
          ),
          if (n > 1)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'Ticket ${_page + 1} of $n · swipe',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ),
        ],
        AppSpacing.v12,
        Text(
          b.userId != null
              ? 'Also added to the student\'s My Tickets.'
              : 'No app account — share the PDF or show this QR.',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v16,
        PillButton(
          label: 'Save / Share PDF',
          icon: Icons.picture_as_pdf_outlined,
          style: PillButtonStyle.soft,
          expand: true,
          height: 48,
          onPressed: _qr == null
              ? null
              : () => saveTicketPdf(
                  context,
                  booking: b,
                  tickets: widget.tickets,
                  qr: _codes,
                  endAt: widget.endAt,
                ),
        ),
        if (widget.onAnother case final another?) ...[
          AppSpacing.v12,
          PillButton(
            label: 'Issue Another',
            icon: Icons.add_rounded,
            expand: true,
            height: 48,
            onPressed: another,
          ),
        ],
        AppSpacing.v8,
        TextButton(onPressed: widget.onDone, child: const Text('Done')),
      ],
    );
  }
}

/// One issued walk-in: holder, seats, money, time; tap to reopen.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.booking, required this.onOpen});

  final BookingModel booking;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = booking;
    final (icon, how) = channelOf(b);
    return CleanCard(
      onTap: onOpen,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: AppRadius.brMd,
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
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
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${b.holderRoll ?? 'Guest'} · ${b.quantity} × ${b.tierName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                Text(
                  '$how · ${Formatters.currency(b.total, freeLabel: true)} · '
                  '${Formatters.dateTime(b.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          if (b.status == BookingStatus.confirmed && onOpen != null)
            Tooltip(
              message: 'Open ticket',
              child: Icon(
                Icons.qr_code_2_rounded,
                color: AppColors.primary,
                size: 22,
              ),
            )
          else
            bookingStatusPill(b),
        ],
      ),
    );
  }
}
