import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/upcoming_trip.dart';
import '../../../providers/leave_now_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../event_details/logic/event_details_logic.dart';

/// After a booking is confirmed: 24 h / 1 h reminders + Leave Now cache.
/// Safe to call again (reminders are keyed per event).
void onBookingConfirmed(BuildContext context, BookingModel b, EventModel? e) {
  context.read<NotificationProvider?>()?.scheduleEventReminders(
    eventId: b.eventId,
    eventTitle: b.eventTitle,
    start: b.eventStartAt,
  );
  final leave = context.read<LeaveNowProvider?>();
  if (leave == null || e == null || (e.venueLat == 0 && e.venueLng == 0)) {
    return;
  }
  leave.cacheUpcomingTickets([
    ...leave.trips.where((t) => t.eventId != e.id),
    UpcomingTrip(
      eventId: e.id,
      title: e.title,
      startAt: e.startAt,
      venueLat: e.venueLat,
      venueLng: e.venueLng,
      venueName: e.venueName,
    ),
  ]);
}

/// Copies [text] and shows a small toast.
Future<void> copyText(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    context.showToast('$what copied', type: ToastType.success);
  }
}

/// Wide (web / tablet) layout switch used by every M07 screen.
bool bookingWide(BuildContext context, BoxConstraints c) =>
    c.maxWidth >= 900 || WebFrameScope.active(context);

// ───────────────────────── Event header ─────────────────────────

/// Event thumbnail + title + "by organizer" + date • time.
class BookingEventCard extends StatelessWidget {
  const BookingEventCard({
    super.key,
    required this.title,
    required this.startAt,
    this.subtitle,
    this.imageUrl = '',
    this.trailing,
    this.thumb = 84,
  });

  final String title;
  final String? subtitle;
  final DateTime startAt;
  final String imageUrl;
  final Widget? trailing;
  final double thumb;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        ClipRRect(
          borderRadius: AppRadius.brMd,
          child: SizedBox(
            width: thumb,
            height: thumb * 0.82,
            child: AppNetworkImage(url: imageUrl, fit: BoxFit.cover),
          ),
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
              ),
              if (subtitle case final s? when s.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  s,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
              AppSpacing.v4,
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: p.textSecondary,
                  ),
                  AppSpacing.h4,
                  Flexible(
                    child: Text(
                      Formatters.dateTime(startAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

// ───────────────────────── Tier card ─────────────────────────

/// "Choose Your Tier" radio card. The selected card grows to show
/// [expanded] (quantity + price breakdown), like the design.
class TierOptionCard extends StatelessWidget {
  const TierOptionCard({
    super.key,
    required this.stock,
    required this.selected,
    required this.priceText,
    required this.onTap,
    this.expanded,
  });

  final TierStock stock;
  final bool selected;
  final String priceText;
  final VoidCallback onTap;
  final Widget? expanded;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = stock.tier;
    final off = stock.soldOut;
    return AppPressable(
      onTap: off ? null : onTap,
      enabled: !off,
      scale: 0.98,
      semanticLabel: '${t.name}, $priceText, ${stock.label}',
      child: AnimatedContainer(
        duration: AppMotion.normal,
        curve: AppMotion.enter,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected
              ? Color.alphaBlend(
                  AppColors.primary.withValues(alpha: 0.05),
                  p.surface,
                )
              : p.surface,
          borderRadius: AppRadius.brLg,
          border: Border.all(
            color: selected ? AppColors.primary : p.border,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : AppShadows.card(Theme.of(context).brightness),
        ),
        child: Opacity(
          opacity: off ? 0.55 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Radio(selected: selected),
                  AppSpacing.h12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.title.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          priceText,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.h8,
                  off
                      ? StatusBadge.custom(
                          label: 'Sold out',
                          color: AppColors.error,
                          dense: true,
                        )
                      : Text(
                          stock.label,
                          style: AppTextStyles.caption.copyWith(
                            color: stock.fewLeft
                                ? AppColors.error
                                : AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ],
              ),
              if (t.perks.isNotEmpty) ...[
                AppSpacing.v8,
                Padding(
                  padding: const EdgeInsets.only(left: 34),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final perk in t.perks.take(5))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  width: 4,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: p.textSecondary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              AppSpacing.h8,
                              Expanded(
                                child: Text(
                                  perk,
                                  style: AppTextStyles.caption.copyWith(
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              AnimatedSize(
                duration: AppMotion.normal,
                curve: AppMotion.enter,
                alignment: Alignment.topCenter,
                child: selected && expanded != null
                    ? Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: expanded,
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppMotion.fast,
      width: 22,
      height: 22,
      margin: const EdgeInsets.only(top: 2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.primary : p.textHint,
          width: selected ? 6.5 : 1.6,
        ),
      ),
    );
  }
}

// ───────────────────────── Small pieces ─────────────────────────

/// "Base Price (Student) ........ Rs. 500".
class PriceRow extends StatelessWidget {
  const PriceRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool strong;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = strong
        ? AppTextStyles.title.copyWith(color: p.textPrimary)
        : AppTextStyles.body.copyWith(color: p.textSecondary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          AppSpacing.h8,
          Text(
            value,
            style: style.copyWith(
              color: valueColor ?? p.textPrimary,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Yellow "SANDBOX MODE" strip (test payments).
class SandboxStrip extends StatelessWidget {
  const SandboxStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final fg = context.isDark ? AppColors.warning : const Color(0xFF92400E);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: context.isDark ? 0.18 : 0.3),
        borderRadius: AppRadius.brSm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.science_outlined, size: 16, color: fg),
          AppSpacing.h8,
          Text(
            'SANDBOX MODE',
            style: AppTextStyles.label.copyWith(
              color: fg,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          AppSpacing.h8,
          Icon(Icons.science_outlined, size: 16, color: fg),
        ],
      ),
    );
  }
}

/// Green lock "Secure" (app bar).
class SecureChip extends StatelessWidget {
  const SecureChip({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Seats are locked for you and every step is verified',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_rounded, size: 16, color: AppColors.success),
            AppSpacing.h4,
            Text(
              'Secure',
              style: AppTextStyles.label.copyWith(color: AppColors.success),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Seats held for 09:59" — pulses red in the last minute.
class HoldTimer extends StatelessWidget {
  const HoldTimer({super.key, required this.until, required this.onFinished});

  final DateTime until;
  final VoidCallback onFinished;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: AppRadius.brPill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.timer_outlined, size: 18, color: AppColors.primary),
          AppSpacing.h8,
          Flexible(
            child: Text(
              'Seats held for ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            ),
          ),
          CountdownTimer(
            target: until,
            onFinished: onFinished,
            finishedText: '00:00',
            style: AppTextStyles.title.copyWith(
              color: AppColors.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Text logo of a payment method (no image assets needed).
class PaymentBrand extends StatelessWidget {
  const PaymentBrand({super.key, required this.method});
  final PaymentMethod method;

  // Official brand colours (logos only).
  static const _jazzRed = Color(0xFFED1C24);
  static const _jazzYellow = Color(0xFFFDB913);
  static const _easyGreen = Color(0xFF3BB54A);
  static const _visa = Color(0xFF1A1F71);
  static const _mcRed = Color(0xFFEB001B);
  static const _mcYellow = Color(0xFFF79E1B);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const bold = TextStyle(fontWeight: FontWeight.w900, fontSize: 15);
    return switch (method) {
      PaymentMethod.jazzcash => Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Jazz',
              style: bold.copyWith(color: _jazzRed),
            ),
            TextSpan(
              text: 'Cash',
              style: bold.copyWith(color: _jazzYellow),
            ),
          ],
        ),
      ),
      PaymentMethod.easypaisa => Text(
        'easypaisa',
        style: bold.copyWith(color: _easyGreen, letterSpacing: -0.3),
      ),
      PaymentMethod.card => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'VISA',
            style: bold.copyWith(
              color: context.isDark ? Colors.white : _visa,
              fontStyle: FontStyle.italic,
            ),
          ),
          AppSpacing.h8,
          SizedBox(
            width: 26,
            height: 16,
            child: Stack(
              children: [
                const Positioned(left: 0, child: _Dot(_mcRed)),
                Positioned(
                  left: 10,
                  child: _Dot(_mcYellow.withValues(alpha: 0.9)),
                ),
              ],
            ),
          ),
        ],
      ),
      PaymentMethod.bank => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.account_balance_rounded,
            size: 18,
            color: AppColors.primary,
          ),
          AppSpacing.h4,
          Text(
            'Bank',
            style: bold.copyWith(color: p.textPrimary, fontSize: 14),
          ),
        ],
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// One payment method: radio row that opens its form when selected.
class MethodCard extends StatelessWidget {
  const MethodCard({
    super.key,
    required this.method,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.child,
  });

  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;
  final String? subtitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppMotion.normal,
      curve: AppMotion.enter,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(
          color: selected ? AppColors.primary : p.border,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: AppRadius.brLg,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    _Radio(selected: selected),
                    AppSpacing.h12,
                    PaymentBrand(method: method),
                    AppSpacing.h12,
                    Expanded(
                      child: Text(
                        subtitle ?? method.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: selected ? 0.5 : 0,
                      duration: AppMotion.normal,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.normal,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: selected && child != null
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: child,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Big animated status circle with a soft breathing halo.
class ResultBadge extends StatefulWidget {
  const ResultBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 104,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  State<ResultBadge> createState() => _ResultBadgeState();
}

class _ResultBadgeState extends State<ResultBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 1.5,
      height: s * 1.5,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final pop = Curves.easeOutBack.transform(_c.value.clamp(0, 1));
          final icon = Curves.easeOut.transform(
            ((_c.value - 0.4) / 0.6).clamp(0, 1),
          );
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: s * 1.5 * pop,
                height: s * 1.5 * pop,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.08),
                ),
              ),
              Container(
                width: s * pop,
                height: s * pop,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Transform.rotate(
                  angle: (1 - icon) * -math.pi / 4,
                  child: Opacity(
                    opacity: icon,
                    child: Icon(
                      widget.icon,
                      color: Colors.white,
                      size: s * 0.5,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ───────────────────────── Ticket shape ─────────────────────────

/// Card with two half-circle notches at [notchY] (ticket stub look).
class TicketShape extends StatelessWidget {
  const TicketShape({super.key, required this.child, required this.notchY});

  final Widget child;
  final double notchY;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PhysicalShape(
      clipper: _TicketClipper(notchY),
      color: p.surface,
      elevation: context.isDark ? 0 : 6,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      child: child,
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper(this.y);
  final double y;

  @override
  Path getClip(Size size) {
    const r = 12.0;
    final card = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)),
      );
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, y), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(size.width, y), radius: r));
    return Path.combine(PathOperation.difference, card, holes);
  }

  @override
  bool shouldReclip(_TicketClipper old) => old.y != y;
}

/// Dashed line across the ticket.
class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final color = context.palette.border;
    return LayoutBuilder(
      builder: (_, c) {
        final n = (c.maxWidth / 10).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < n; i++)
              SizedBox(
                width: 5,
                height: 1.5,
                child: DecoratedBox(decoration: BoxDecoration(color: color)),
              ),
          ],
        );
      },
    );
  }
}

/// Sticky phone bottom bar: rounded top, soft upward shadow.
class BookingBottomBar extends StatelessWidget {
  const BookingBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = context.isDark;
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        AppSpacing.md + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: dark ? Border(top: BorderSide(color: p.border)) : null,
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x141E1B4B),
                  blurRadius: 30,
                  offset: Offset(0, -8),
                ),
              ],
      ),
      child: child,
    );
  }
}

/// Choose → Pay → Done progress for the booking flow.
class BookingSteps extends StatelessWidget {
  const BookingSteps({super.key, required this.current});

  /// 0 = choose tickets, 1 = pay, 2 = done.
  final int current;

  static const _labels = ['Choose', 'Pay', 'Done'];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final duration = AppMotion.of(context, AppMotion.normal);
    Widget dot(int i) {
      final done = i < current;
      final on = i <= current;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: duration,
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? AppColors.primary : p.surfaceVariant,
              boxShadow: i == current
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                : Text(
                    '${i + 1}',
                    style: AppTextStyles.label.copyWith(
                      color: on ? Colors.white : p.textHint,
                    ),
                  ),
          ),
          AppSpacing.v4,
          Text(
            _labels[i],
            style: AppTextStyles.caption.copyWith(
              color: on ? p.textPrimary : p.textHint,
              fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < _labels.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 15, 6, 0),
                    child: AnimatedContainer(
                      duration: duration,
                      height: 2,
                      decoration: BoxDecoration(
                        color: i <= current ? AppColors.primary : p.border,
                        borderRadius: AppRadius.brPill,
                      ),
                    ),
                  ),
                ),
              dot(i),
            ],
          ],
        ),
      ),
    ).fadeInUp();
  }
}

/// Icon + label + value row (result / ticket details).
class DetailLine extends StatelessWidget {
  const DetailLine({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: p.textSecondary),
          AppSpacing.h12,
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: AppTextStyles.bodyMedium.copyWith(
                color: valueColor ?? p.textPrimary,
                fontWeight: valueColor == null
                    ? FontWeight.w500
                    : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
