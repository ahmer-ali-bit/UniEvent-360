import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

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
import '../../../providers/leave_now_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../booking/logic/booking_logic.dart';
import '../logic/ticket_logic.dart';

/// No active seat left for [eventId] → drop its reminders + Leave-now trip.
void onTicketsReleased(BuildContext context, String eventId) {
  context.read<NotificationProvider?>()?.cancelEventReminders(eventId);
  final leave = context.read<LeaveNowProvider?>();
  if (leave == null) return;
  leave.cacheUpcomingTickets([
    ...leave.trips.where((t) => t.eventId != eventId),
  ]);
}

// ───────────────────────── Chips ─────────────────────────

class TicketBadgeChip extends StatelessWidget {
  const TicketBadgeChip({super.key, required this.badge, this.dense = true});

  final TicketBadge badge;
  final bool dense;

  static Color colorOf(TicketBadge b) => switch (b) {
    TicketBadge.confirmed => AppColors.success,
    TicketBadge.live || TicketBadge.eventCancelled => AppColors.error,
    TicketBadge.cancelled => AppColors.error,
    TicketBadge.postponed => AppColors.accent,
    TicketBadge.refunded => AppColors.info,
    TicketBadge.used || TicketBadge.missed => const Color(0xFF64748B),
  };

  @override
  Widget build(BuildContext context) => StatusBadge.custom(
    label: badge.label,
    color: colorOf(badge),
    dense: dense,
    showDot: badge == TicketBadge.live,
  );
}

/// General = indigo, VIP / premium tiers = orange.
class TierChip extends StatelessWidget {
  const TierChip({super.key, required this.name});

  final String name;

  static Color colorOf(String name) {
    final n = name.toLowerCase();
    return ['vip', 'premium', 'gold', 'front', 'platinum'].any(n.contains)
        ? AppColors.accent
        : AppColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final c = colorOf(name);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: context.isDark ? 0.22 : 0.10),
        borderRadius: AppRadius.brPill,
      ),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.label.copyWith(color: c),
      ),
    );
  }
}

// ───────────────────────── Wallet card ─────────────────────────

/// Wallet card: cover, title, date · time, venue, tier and a perforated
/// QR stub with the status. M11: "Rate" chip on attended events.
class TicketGroupCard extends StatefulWidget {
  const TicketGroupCard({
    super.key,
    required this.group,
    required this.badge,
    required this.onTap,
    this.event,
    this.onRate,
  });

  final TicketGroup group;
  final TicketBadge badge;
  final EventModel? event;
  final VoidCallback onTap;
  final VoidCallback? onRate;

  @override
  State<TicketGroupCard> createState() => _TicketGroupCardState();
}

class _TicketGroupCardState extends State<TicketGroupCard> {
  static const _stub = 92.0;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final badge = widget.badge;
    final group = widget.group;
    final t = group.first;
    final start = widget.event?.startAt ?? t.eventStartAt;
    final faded = const {
      TicketBadge.used,
      TicketBadge.missed,
      TicketBadge.cancelled,
      TicketBadge.refunded,
      TicketBadge.eventCancelled,
    }.contains(badge);
    final thumb = MediaQuery.sizeOf(context).width < 360 ? 60.0 : 76.0;
    final dark = context.isDark;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedSlide(
        duration: AppMotion.of(context, AppMotion.fast),
        offset: Offset(0, _hover ? -0.02 : 0),
        child: AppPressable(
          onTap: widget.onTap,
          semanticLabel: '${t.eventTitle} ticket',
          child: PhysicalShape(
            clipper: const _StubClipper(_stub),
            color: p.surface,
            elevation: dark ? 0 : (_hover ? 10 : 5),
            shadowColor: const Color(0x401E1B4B),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Center(
                      child: _Thumb(
                        url: widget.event?.coverUrl ?? '',
                        size: thumb,
                        faded: faded,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        0,
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.eventTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.title.copyWith(
                              color: faded ? p.textSecondary : p.textPrimary,
                            ),
                          ),
                          AppSpacing.v4,
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: Formatters.date(start),
                                  style: TextStyle(
                                    color: faded
                                        ? p.textSecondary
                                        : AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                TextSpan(text: ' · ${Formatters.time(start)}'),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                          if (t.venueName.isNotEmpty) ...[
                            AppSpacing.v4,
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 14,
                                  color: p.textHint,
                                ),
                                const SizedBox(width: 2),
                                Expanded(
                                  child: Text(
                                    t.venueName,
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
                          AppSpacing.v8,
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              TierChip(name: t.tierName),
                              if (group.count > 1)
                                SoftPill(
                                  label: '× ${group.count}',
                                  color: p.textSecondary,
                                  background: p.surfaceVariant,
                                ),
                              if (widget.onRate case final rate?)
                                _RateChip(onTap: rate),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                    ),
                    child: SizedBox(
                      width: 1.5,
                      child: CustomPaint(painter: _VDashPainter(p.border)),
                    ),
                  ),
                  SizedBox(
                    width: _stub,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: AppMotion.of(context, AppMotion.fast),
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: faded
                                ? p.surfaceVariant
                                : (_hover ? AppColors.primary : p.primarySoft),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.qr_code_2_rounded,
                            size: 28,
                            color: faded
                                ? p.textHint
                                : (_hover ? Colors.white : AppColors.primary),
                          ),
                        ),
                        AppSpacing.v8,
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: TicketBadgeChip(badge: badge),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Orange "★ Rate" chip (opens Rate Event).
class _RateChip extends StatelessWidget {
  const _RateChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: 'Rate this event',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: AppRadius.brPill,
          boxShadow: [
            BoxShadow(
              color: AppColors.accent.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 14, color: Colors.white),
            const SizedBox(width: 3),
            Text(
              'Rate',
              style: AppTextStyles.label.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    ).animate().scale(
      begin: const Offset(0.6, 0.6),
      delay: AppMotion.of(context, AppMotion.normal),
      duration: AppMotion.of(context, AppMotion.slow),
      curve: Curves.elasticOut,
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, required this.size, required this.faded});

  final String url;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final Widget img = url.isEmpty
        ? const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.primaryGradient),
            child: Icon(
              Icons.confirmation_number_rounded,
              color: Colors.white70,
            ),
          )
        : AppNetworkImage(url: url, memCacheWidth: 240);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox.square(
        dimension: size,
        child: faded ? ColorFiltered(colorFilter: greyscale, child: img) : img,
      ),
    );
  }
}

/// Greyscale filter for used / cancelled tickets.
const greyscale = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Rounded card with half-circle bites at the top and bottom of the stub.
class _StubClipper extends CustomClipper<Path> {
  const _StubClipper(this.stub);
  final double stub;

  @override
  Path getClip(Size size) {
    const r = 10.0;
    final x = size.width - stub;
    final card = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24)),
      );
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(x, size.height), radius: r));
    return Path.combine(PathOperation.difference, card, holes);
  }

  @override
  bool shouldReclip(_StubClipper old) => old.stub != stub;
}

class _VDashPainter extends CustomPainter {
  const _VDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width;
    for (var y = 0.0; y < size.height; y += 9) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, (y + 5).clamp(0, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_VDashPainter old) => old.color != color;
}

// ───────────────────────── States ─────────────────────────

/// Dashed box with a floating ticket (per tab / search).
class TicketsEmpty extends StatelessWidget {
  const TicketsEmpty({
    super.key,
    required this.tab,
    this.searching = false,
    this.onBrowse,
  });

  final TicketTab tab;
  final bool searching;
  final VoidCallback? onBrowse;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (title, message) = searching
        ? ('No matches', 'Try another event name, venue or booking ID.')
        : switch (tab) {
            TicketTab.upcoming => (
              'No tickets yet',
              "Looks like you haven't booked any tickets.",
            ),
            TicketTab.past => (
              'No past tickets',
              'Tickets of events you attended show up here.',
            ),
            TicketTab.cancelled => (
              'No cancelled tickets',
              'Cancelled and refunded tickets show up here.',
            ),
          };
    return DashedBox(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxxl,
      ),
      child: Column(
        children: [
          Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  searching
                      ? Icons.search_off_rounded
                      : Icons.confirmation_number_outlined,
                  size: 42,
                  color: AppColors.primary,
                ),
              )
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .moveY(
                begin: 0,
                end: -6,
                duration: 1600.ms,
                curve: Curves.easeInOut,
              ),
          AppSpacing.v16,
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.h3.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          if (onBrowse != null && !searching) ...[
            AppSpacing.v20,
            PillButton(
              label: 'Browse Events',
              icon: Icons.explore_outlined,
              height: 46,
              onPressed: onBrowse,
            ),
          ],
        ],
      ),
    ).fadeInUp();
  }
}

/// "Complete your payment 04:59" / "Payment under review" above the cards.
class OpenOrderCard extends StatelessWidget {
  const OpenOrderCard({
    super.key,
    required this.booking,
    required this.onTap,
    required this.onExpired,
  });

  final BookingModel booking;
  final VoidCallback onTap;
  final VoidCallback onExpired;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = booking;
    final c = b.isPending ? AppColors.warning : AppColors.primary;
    return CleanCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: b.isPending ? 'Payment under review' : 'Complete payment',
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              b.isPending
                  ? Icons.hourglass_top_rounded
                  : Icons.payments_outlined,
              color: c,
              size: 20,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.isPending
                      ? 'Payment under review'
                      : 'Complete your payment',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
                Text(
                  '${b.eventTitle} · ${b.quantity} × ${b.tierName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          if (!b.isPending && b.reservedUntil != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: AppRadius.brPill,
              ),
              child: CountdownTimer(
                target: b.reservedUntil!,
                onFinished: onExpired,
                finishedText: '00:00',
                style: AppTextStyles.title.copyWith(
                  color: AppColors.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            )
          else
            Icon(Icons.chevron_right_rounded, color: p.textHint),
        ],
      ),
    );
  }
}

// ───────────────────────── Ticket Details ─────────────────────────

/// Rubber stamp over the QR: USED AT GATE 2 / CANCELLED / REFUNDED.
class TicketStamp extends StatelessWidget {
  const TicketStamp({
    super.key,
    required this.label,
    required this.color,
    this.sub,
  });

  final String label;
  final String? sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
          angle: -0.2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              border: Border.all(color: color, width: 2.5),
              borderRadius: AppRadius.brSm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: 1.5,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub!,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        )
        .animate()
        .scale(
          begin: const Offset(1.8, 1.8),
          end: const Offset(1, 1),
          duration: 380.ms,
          curve: Curves.easeOutBack,
        )
        .fadeIn(duration: 200.ms);
  }
}

// ───────────────────────── Ticket pieces ─────────────────────────

/// "UniEvent 360 · E-TICKET" strip on top of the ticket banner.
class TicketBrandBar extends StatelessWidget {
  const TicketBrandBar({super.key, this.trailing});

  /// Status chip on the right.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: AppRadius.brMd,
          ),
          child: const Icon(
            Icons.confirmation_number_rounded,
            size: 14,
            color: Colors.white,
          ),
        ),
        AppSpacing.h8,
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Flexible(
                  child: Text(
                    'UniEvent 360',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (box.maxWidth >= 160) ...[
                  AppSpacing.h8,
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.brPill,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      'E-TICKET',
                      style: AppTextStyles.micro.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (trailing case final t?) ...[AppSpacing.h8, t],
      ],
    );
  }
}

/// Attendee block: initials, name, roll + department / batch / email.
class TicketHolderBlock extends StatelessWidget {
  const TicketHolderBlock({super.key, required this.booking, this.tierName});

  final BookingModel booking;

  /// Shown as one more fact (ticket detail has its own tier cell).
  final String? tierName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = BookingLogic.holder(booking);
    final words = h.name.trim().split(RegExp(r'\s+'));
    final initials = [
      for (final w in words.take(2))
        if (w.isNotEmpty) w[0].toUpperCase(),
    ].join();
    final facts = <(IconData, String, String)>[
      if (h.department case final d?)
        (Icons.account_balance_outlined, 'Department', d),
      if (h.batch case final b?) (Icons.event_outlined, 'Batch', b),
      if (h.email case final e?) (Icons.alternate_email_rounded, 'Email', e),
      if (tierName case final t?) (Icons.style_outlined, 'Ticket type', t),
    ];
    Widget fact((IconData, String, String) f) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(f.$1, size: 15, color: AppColors.primary),
        AppSpacing.h8,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                f.$2.toUpperCase(),
                style: AppTextStyles.micro.copyWith(
                  color: p.textHint,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                f.$3,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.primaryGradient,
                ),
                child: Text(
                  initials.isEmpty ? '?' : initials,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ATTENDEE',
                      style: AppTextStyles.micro.copyWith(
                        color: p.textHint,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      h.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      h.roll ?? 'Guest (walk-in)',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (facts.isNotEmpty) ...[
            AppSpacing.v12,
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 300 ? 2 : 1;
                final w = (c.maxWidth - AppSpacing.md * (cols - 1)) / cols;
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final f in facts) SizedBox(width: w, child: fact(f)),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Soft action tile (Save PDF, Calendar, Share, Cancel). [danger] = red;
/// [enabled] false still taps (to explain why) but looks greyed out.
class TicketActionTile extends StatelessWidget {
  const TicketActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.danger = false,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;
  final bool danger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = !enabled
        ? p.textHint
        : danger
        ? AppColors.error
        : AppColors.primary;
    return AppPressable(
      onTap: busy ? null : onTap,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.md,
          horizontal: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: danger && enabled ? p.errorSoft : p.surfaceVariant,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: p.surface,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: busy
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c,
                        ),
                      )
                    : Icon(icon, size: 20, color: c),
              ),
            ),
            AppSpacing.v8,
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: enabled ? p.textPrimary : p.textHint,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
