import 'package:material_ui/material_ui.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../logic/inventory_logic.dart';

/// Row actions of All Bookings.
enum BookingAction { details, refund, resend, cancel }

/// Phone → bottom sheet, web → centred dialog.
Future<T?> showInventoryPanel<T>(
  BuildContext context, {
  required bool wide,
  required String title,
  required Widget Function(BuildContext ctx) builder,
  bool dismissible = true,
}) {
  if (!wide) {
    return AppBottomSheet.show<T>(
      context,
      title: title,
      isDismissible: dismissible,
      child: Builder(builder: builder),
    );
  }
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    builder: (ctx) {
      final p = ctx.palette;
      return Dialog(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                      ),
                    ),
                    if (dismissible)
                      CleanIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                  ],
                ),
                AppSpacing.v16,
                builder(ctx),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Event cover + title, date, venue and the live status.
class InventoryEventTile extends StatelessWidget {
  const InventoryEventTile({
    super.key,
    required this.event,
    required this.now,
    this.onTap,
  });

  final EventModel event;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cat = EventCategories.byId(e.category);
    final status = e.effectiveStatusAt(now);
    final label = status == EventStatus.approved ? 'Active' : status.label;
    return CleanCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 56,
            child: e.coverUrl.isEmpty
                ? DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: AppRadius.brMd,
                    ),
                    child: Icon(cat.icon, color: Colors.white, size: 26),
                  )
                : AppNetworkImage(
                    url: e.coverUrl,
                    borderRadius: AppRadius.brMd,
                    memCacheWidth: 168,
                  ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
                AppSpacing.v4,
                Text(
                  Formatters.dateTime(e.startAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                Text(
                  e.venueName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          SoftPill(label: label, color: StatusBadge.colorFor(status.value)),
        ],
      ),
    );
  }
}

/// Animated "% sold" ring.
class SoldRing extends StatelessWidget {
  const SoldRing({super.key, required this.ratio, this.size = 128});

  final double ratio;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = ratio >= 1 ? AppColors.error : AppColors.success;
    return Semantics(
      label: '${(ratio * 100).round()} percent sold',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ratio),
        duration: AppMotion.slow * 2,
        curve: AppMotion.enter,
        builder: (context, v, _) => SizedBox.square(
          dimension: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: v,
                strokeWidth: size / 11,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: p.surfaceVariant,
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(v * 100).round()}%',
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      'Sold',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Icon + label + big number (Total Capacity / Sold / Available).
class InventoryFigure extends StatelessWidget {
  const InventoryFigure({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.suffix = '',
  });

  final IconData icon;
  final String label;
  final int value;
  final Color color;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              AnimatedCount(
                value: value,
                suffix: suffix,
                style: AppTextStyles.title.copyWith(
                  color: color == AppColors.primary ? p.textPrimary : color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One tier: sold / capacity, bar, online vs walk-in, SOLD OUT.
class TierInventoryCard extends StatelessWidget {
  const TierInventoryCard({
    super.key,
    required this.inventory,
    required this.index,
  });

  final InventoryModel inventory;
  final int index;

  static const _colors = [
    AppColors.error,
    AppColors.accent,
    AppColors.success,
    AppColors.primary,
    AppColors.info,
  ];
  static const _icons = [
    Icons.star_rounded,
    Icons.event_seat_rounded,
    Icons.confirmation_number_rounded,
    Icons.local_activity_rounded,
    Icons.style_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final i = inventory;
    final color = _colors[index % _colors.length];
    final pct = InventoryLogic.percent(i.sold, i.capacity);
    Widget split(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: p.textSecondary),
        AppSpacing.h4,
        Text(
          text,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      ],
    );
    return Semantics(
      label: '${i.name}: ${i.sold} of ${i.capacity} sold',
      child: CleanCard(
        padding: EdgeInsets.zero,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(AppRadius.lg),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _icons[index % _icons.length],
                          color: color,
                          size: 22,
                        ),
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    i.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.title.copyWith(
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                                if (i.isSoldOut)
                                  const SoftPill(
                                    label: 'SOLD OUT',
                                    color: AppColors.error,
                                  ),
                              ],
                            ),
                            AppSpacing.v4,
                            Text(
                              '${i.sold} / ${i.capacity}'
                              '${i.isSoldOut ? '' : ' ($pct%)'}',
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            AppSpacing.v8,
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: i.soldRatio),
                              duration: AppMotion.slow,
                              curve: AppMotion.enter,
                              builder: (_, v, _) => ClipRRect(
                                borderRadius: AppRadius.brPill,
                                child: LinearProgressIndicator(
                                  value: v,
                                  minHeight: 6,
                                  color: color,
                                  backgroundColor: p.surfaceVariant,
                                ),
                              ),
                            ),
                            AppSpacing.v8,
                            Wrap(
                              spacing: AppSpacing.md,
                              runSpacing: AppSpacing.xs,
                              children: [
                                split(
                                  Icons.smartphone_rounded,
                                  'Online: ${i.onlineSold}',
                                ),
                                split(
                                  Icons.person_outline_rounded,
                                  'Walk-in: ${i.walkInSold}',
                                ),
                                if (i.heldForWaitlist > 0)
                                  split(
                                    Icons.hourglass_top_rounded,
                                    'Held: ${i.heldForWaitlist}',
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Green tick / red cross line (walk-in checks).
class CheckLine extends StatelessWidget {
  const CheckLine({super.key, required this.ok, required this.label});

  final bool ok;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.success : AppColors.error;
    return AnimatedContainer(
      duration: AppMotion.normal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: AppRadius.brMd,
      ),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_rounded : Icons.close_rounded,
            size: 18,
            color: color,
          ),
          AppSpacing.h8,
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

(IconData, String) channelOf(BookingModel b) => switch (b.channel) {
  BookingChannel.online => (Icons.smartphone_rounded, 'Online'),
  BookingChannel.walkIn => switch (b.paymentMethod) {
    PaymentMethod.cash => (Icons.payments_outlined, 'Cash'),
    PaymentMethod.bank => (Icons.account_balance_outlined, 'Account'),
    _ => (Icons.person_outline_rounded, 'Walk-in'),
  },
};

SoftPill bookingStatusPill(BookingModel b) => SoftPill(
  label: b.status.label,
  color: StatusBadge.colorFor(b.status.value),
);

/// ⋮ menu of one booking.
class BookingMenu extends StatelessWidget {
  const BookingMenu({
    super.key,
    required this.booking,
    required this.canRefund,
    required this.busy,
    required this.onSelected,
  });

  final BookingModel booking;
  final bool canRefund;
  final bool busy;
  final ValueChanged<BookingAction> onSelected;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox.square(
        dimension: 40,
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final confirmed = booking.status == BookingStatus.confirmed;
    PopupMenuItem<BookingAction> item(
      BookingAction a,
      IconData icon,
      String label, {
      Color? color,
    }) => PopupMenuItem(
      value: a,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          AppSpacing.h12,
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
    return PopupMenuButton<BookingAction>(
      tooltip: 'Booking actions',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: onSelected,
      itemBuilder: (_) => [
        item(BookingAction.details, Icons.visibility_outlined, 'View Details'),
        if (canRefund)
          item(
            BookingAction.refund,
            Icons.currency_exchange_rounded,
            'Refund',
            color: AppColors.error,
          ),
        if (confirmed)
          item(BookingAction.resend, Icons.send_outlined, 'Resend Ticket'),
        if (confirmed)
          item(
            BookingAction.cancel,
            Icons.close_rounded,
            'Cancel Booking',
            color: AppColors.error,
          ),
      ],
    );
  }
}

/// Phone row: student, tier, qty × price, status, channel and ⋮.
class BookingTile extends StatelessWidget {
  const BookingTile({
    super.key,
    required this.booking,
    required this.menu,
    required this.onTap,
  });

  final BookingModel booking;
  final Widget menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = booking;
    final (icon, channel) = channelOf(b);
    return CleanCard(
      onTap: onTap,
      semanticLabel: '${b.holderName}, ${b.status.label}',
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: b.holderName, size: 42),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        b.holderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    AppSpacing.h8,
                    Flexible(
                      child: SoftPill(
                        label: b.tierName,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                AppSpacing.v4,
                Text(
                  b.holderRoll ?? b.bookingCode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v8,
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    bookingStatusPill(b),
                    Text(
                      '${b.quantity} × ${Formatters.currency(b.unitPrice, freeLabel: true)}',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 14, color: p.textSecondary),
                        AppSpacing.h4,
                        Text(
                          channel,
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          menu,
        ],
      ),
    );
  }
}

/// Booking facts + every ticket with its scan status.
class BookingDetailsView extends StatelessWidget {
  const BookingDetailsView({
    super.key,
    required this.booking,
    required this.tickets,
  });

  final BookingModel booking;
  final List<TicketModel>? tickets;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = booking;
    final list = tickets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ),
                  Text(
                    b.holderRoll ?? 'No roll number',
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
        KeyValueRow(
          label: 'Booking code',
          value: b.bookingCode,
          copyable: true,
        ),
        KeyValueRow(label: 'Tier', value: '${b.quantity} × ${b.tierName}'),
        KeyValueRow(label: 'Channel', value: channelOf(b).$2),
        KeyValueRow(label: 'Payment', value: b.paymentMethod.label),
        KeyValueRow(label: 'Total', value: Formatters.currency(b.total)),
        if (b.refundedAmount > 0)
          KeyValueRow(
            label: 'Refunded',
            value: Formatters.currency(b.refundedAmount),
          ),
        if (b.refund?.reason case final r?)
          KeyValueRow(label: 'Reason', value: r),
        KeyValueRow(label: 'Booked', value: Formatters.dateTime(b.createdAt)),
        AppSpacing.v12,
        Text(
          'Tickets',
          style: AppTextStyles.title.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v8,
        if (list == null)
          const ShimmerList(itemCount: 2, shrinkWrap: true)
        else if (list.isEmpty)
          Text(
            'No tickets issued for this booking.',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          )
        else
          for (final t in list)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  Icon(
                    t.isUsed
                        ? Icons.qr_code_scanner_rounded
                        : Icons.confirmation_number_outlined,
                    size: 20,
                    color: p.textSecondary,
                  ),
                  AppSpacing.h8,
                  Expanded(
                    child: Text(
                      t.usedAt == null
                          ? 'Seat ${t.seat}'
                          : 'Seat ${t.seat} · scanned '
                                '${Formatters.dateTime(t.usedAt!)}',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  SoftPill(
                    label: t.status.label,
                    color: StatusBadge.colorFor(t.status.value),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
