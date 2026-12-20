import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../providers/my_waitlist_provider.dart';
import '../../event_details/logic/event_details_logic.dart';
import '../logic/waitlist_logic.dart';

/// Phone → bottom sheet, wide → centered dialog.
Future<T?> showWaitlistPanel<T>(
  BuildContext context, {
  required String title,
  required bool wide,
  required WidgetBuilder builder,
}) {
  if (!wide) {
    return AppBottomSheet.show<T>(
      context,
      title: title,
      child: Builder(builder: builder),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: AppTextStyles.h3.copyWith(
                        color: ctx.palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              AppSpacing.v12,
              builder(ctx),
            ],
          ),
        ),
      ),
    ),
  );
}

// ───────────────────────── Small pieces ─────────────────────────

/// Rounded event cover (gradient + icon without an image).
class WaitlistThumb extends StatelessWidget {
  const WaitlistThumb({
    super.key,
    required this.url,
    required this.size,
    this.faded = false,
  });

  final String url;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final image = url.isEmpty
        ? const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.primaryGradient),
            child: Center(
              child: Icon(Icons.event_rounded, color: Colors.white70, size: 32),
            ),
          )
        : AppNetworkImage(url: url, memCacheWidth: 300);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox.square(
        dimension: size,
        child: faded
            ? Opacity(
                opacity: 0.55,
                child: ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    0.33, 0.59, 0.11, 0, 0, //
                    0.33, 0.59, 0.11, 0, 0, //
                    0.33, 0.59, 0.11, 0, 0, //
                    0, 0, 0, 1, 0,
                  ]),
                  child: image,
                ),
              )
            : image,
      ),
    );
  }
}

/// "You're #4 in queue" (soft Indigo tile).
class QueueBox extends StatelessWidget {
  const QueueBox({super.key, required this.position});
  final int? position;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ink = context.isDark ? const Color(0xFFA5B4FC) : AppColors.primary;
    final small = AppTextStyles.caption.copyWith(color: ink);
    final pos = position;
    return Semantics(
      label: pos == null ? 'In queue' : 'You are number $pos in queue',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: p.primarySoft,
          borderRadius: AppRadius.brMd,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("You're", style: small),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: pos == null
                  ? Text('#…', style: AppTextStyles.h1.copyWith(color: ink))
                  : AnimatedCount(
                      value: pos,
                      prefix: '#',
                      style: AppTextStyles.h1.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            Text('in queue', style: small),
          ],
        ),
      ),
    );
  }
}

/// "Capacity 180/180" + Sold Out / "3 left" (grey tile).
class CapacityBox extends StatelessWidget {
  const CapacityBox({super.key, required this.inventory});
  final InventoryModel? inventory;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inv = inventory;
    final soldOut = inv == null || inv.isSoldOut;
    final color = soldOut ? AppColors.error : AppColors.success;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Capacity',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              inv == null
                  ? '—'
                  : '${Formatters.number(inv.sold + inv.heldForWaitlist)}'
                        '/${Formatters.number(inv.capacity)}',
              style: AppTextStyles.h3.copyWith(color: p.textPrimary),
            ),
          ),
          const SizedBox(height: 2),
          SoftPill(
            label: soldOut ? 'Sold Out' : '${inv.available} left',
            color: color,
          ),
        ],
      ),
    );
  }
}

/// Calendar icon + "Sun, 25 May 2025 • 7:00 PM".
class _DateLine extends StatelessWidget {
  const _DateLine({required this.start, this.color});
  final DateTime start;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.textSecondary;
    return Row(
      children: [
        Icon(Icons.calendar_today_outlined, size: 14, color: c),
        AppSpacing.h4,
        Expanded(
          child: Text(
            '${Formatters.dateWithDay(start)} • ${Formatters.time(start)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: c),
          ),
        ),
      ],
    );
  }
}

/// Two buttons side by side (stacked when very narrow).
class _ButtonPair extends StatelessWidget {
  const _ButtonPair({required this.first, required this.second});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 280
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [first, AppSpacing.v8, second],
            )
          : Row(
              children: [
                Expanded(child: first),
                AppSpacing.h12,
                Expanded(child: second),
              ],
            ),
    );
  }
}

// ───────────────────────── Cards ─────────────────────────

/// Waiting place: cover, tier, title, date, queue + capacity tiles,
/// joined, View Event + Leave Waitlist.
class WaitlistCard extends StatelessWidget {
  const WaitlistCard({
    super.key,
    required this.item,
    required this.now,
    required this.busy,
    required this.onView,
    required this.onLeave,
  });

  final WaitlistItem item;
  final DateTime now;
  final bool busy;
  final VoidCallback onView;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = item.event;
    final w = item.entry;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: e.title,
      child: LayoutBuilder(
        builder: (context, c) {
          final thumb = c.maxWidth < 330 ? 64.0 : 84.0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  WaitlistThumb(url: e.coverUrl, size: thumb),
                  AppSpacing.h12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SoftPill(
                          label: '${w.tierName} × ${w.quantity}',
                          color: AppColors.primary,
                          icon: Icons.confirmation_number_outlined,
                        ),
                        AppSpacing.v8,
                        Text(
                          e.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.title.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        AppSpacing.v4,
                        _DateLine(start: e.startAt),
                      ],
                    ),
                  ),
                ],
              ),
              AppSpacing.v12,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: QueueBox(position: item.position)),
                  AppSpacing.h8,
                  Expanded(child: CapacityBox(inventory: item.inventory)),
                ],
              ),
              AppSpacing.v12,
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 15, color: p.textHint),
                  AppSpacing.h4,
                  Expanded(
                    child: Text(
                      'Joined ${Formatters.relative(w.joinedAt, now: now)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.v12,
              _ButtonPair(
                first: PillButton(
                  label: 'View Event',
                  icon: Icons.visibility_outlined,
                  style: PillButtonStyle.soft,
                  height: 44,
                  expand: true,
                  onPressed: onView,
                ),
                second: PillButton(
                  label: busy ? 'Leaving…' : 'Leave Waitlist',
                  icon: Icons.logout_rounded,
                  style: PillButtonStyle.soft,
                  color: AppColors.error,
                  height: 44,
                  expand: true,
                  onPressed: busy ? null : onLeave,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Seat offered: Indigo gradient card, live MIN : SEC countdown, Book Now.
class OfferCard extends StatelessWidget {
  const OfferCard({
    super.key,
    required this.item,
    required this.now,
    required this.busy,
    required this.onBook,
    required this.onTimeout,
  });

  final WaitlistItem item;
  final DateTime now;
  final bool busy;
  final VoidCallback onBook;
  final VoidCallback onTimeout;

  @override
  Widget build(BuildContext context) {
    final w = item.entry;
    const soft = Color(0xD9FFFFFF);
    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: CleanCard.radius,
            gradient: AppColors.primaryGradient,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              final thumb = c.maxWidth < 330 ? 64.0 : 84.0;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WaitlistThumb(url: item.event.coverUrl, size: thumb),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(right: 24),
                              child: SoftPill(
                                label: 'Slot Available!',
                                color: Colors.white,
                                icon: Icons.bolt_rounded,
                                background: Color(0x33FFFFFF),
                              ),
                            ),
                            AppSpacing.v8,
                            Text(
                              item.event.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.title.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            AppSpacing.v4,
                            _DateLine(start: item.event.startAt, color: soft),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.v12,
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'A ticket is held for you.\n'),
                            const TextSpan(text: 'Book within '),
                            TextSpan(
                              text: WaitlistLogic.windowText(w, now),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        style: AppTextStyles.body.copyWith(color: soft),
                      ),
                      OfferCountdown(
                        target: w.offerExpiresAt ?? now,
                        onDone: onTimeout,
                      ),
                    ],
                  ),
                  AppSpacing.v16,
                  _WhitePillButton(
                    label: 'Book Now',
                    icon: Icons.bolt_rounded,
                    busy: busy,
                    onPressed: onBook,
                  ),
                ],
              );
            },
          ),
        ),
        const Positioned(top: 8, right: 8, child: PulseDot()),
      ],
    );
  }
}

/// White pill CTA for the gradient offer card.
class _WhitePillButton extends StatelessWidget {
  const _WhitePillButton({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !busy,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: busy ? null : onPressed,
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppColors.primary,
                    ),
                  )
                else
                  Icon(icon, size: 18, color: AppColors.primary),
                AppSpacing.h8,
                Text(
                  label,
                  style: AppTextStyles.label.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Offer timed out (faded): Remove or Join Again.
class ExpiredOfferCard extends StatelessWidget {
  const ExpiredOfferCard({
    super.key,
    required this.item,
    required this.busy,
    required this.onRemove,
    required this.onRejoin,
  });

  final WaitlistItem item;
  final bool busy;
  final VoidCallback onRemove;
  final VoidCallback onRejoin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: item.event.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WaitlistThumb(url: item.event.coverUrl, size: 64, faded: true),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SoftPill(
                      label: 'Offer expired',
                      color: p.textSecondary,
                      icon: Icons.timer_off_outlined,
                      background: p.surfaceVariant,
                    ),
                    AppSpacing.v8,
                    Text(
                      item.event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    AppSpacing.v4,
                    Text(
                      'The booking time ran out, so the ticket went to the '
                      'next person.',
                      style: AppTextStyles.caption.copyWith(color: p.textHint),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.v12,
          _ButtonPair(
            first: PillButton(
              label: 'Remove',
              icon: Icons.delete_outline_rounded,
              style: PillButtonStyle.soft,
              color: p.textSecondary,
              height: 44,
              expand: true,
              onPressed: busy ? null : onRemove,
            ),
            second: PillButton(
              label: busy ? 'Joining…' : 'Join Again',
              icon: Icons.replay_rounded,
              height: 44,
              expand: true,
              onPressed: busy ? null : onRejoin,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Countdown + pulse ─────────────────────────

/// MIN : SEC glass boxes (on the gradient card) that tick every second;
/// [onDone] fires once at 0.
class OfferCountdown extends StatefulWidget {
  const OfferCountdown({super.key, required this.target, required this.onDone});
  final DateTime target;
  final VoidCallback onDone;

  @override
  State<OfferCountdown> createState() => _OfferCountdownState();
}

class _OfferCountdownState extends State<OfferCountdown> {
  Timer? _timer;
  bool _done = false;

  Duration get _left {
    final d = widget.target.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didUpdateWidget(covariant OfferCountdown old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) _done = false;
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    if (_left == Duration.zero && !_done) {
      _done = true;
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (m, s) = WaitlistLogic.minSec(_left);
    Widget box(String label, String value) => Container(
      width: 56,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.fast),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, -0.3),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: Text(
              value,
              key: ValueKey(value),
              style: AppTextStyles.h2.copyWith(
                color: Colors.white,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            label,
            style: AppTextStyles.micro.copyWith(
              color: Colors.white.withValues(alpha: 0.7),
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      label: '$m minutes $s seconds left',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            box('MIN', m),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                ':',
                style: AppTextStyles.h2.copyWith(color: Colors.white),
              ),
            ),
            box('SEC', s),
          ],
        ),
      ),
    );
  }
}

/// White dot with expanding rings ("live" offer).
class PulseDot extends StatefulWidget {
  const PulseDot({super.key});

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox.square(
        dimension: 36,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => CustomPaint(painter: _RingsPainter(_c.value)),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final max = size.shortestSide / 2;
    for (var i = 0; i < 3; i++) {
      final v = (t + i / 3) % 1;
      canvas.drawCircle(
        c,
        5 + (max - 5) * v,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: (1 - v) * 0.6),
      );
    }
    canvas.drawCircle(c, 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t;
}

// ───────────────────────── Empty ─────────────────────────

/// Dashed box: "You're not on any waitlist".
class WaitlistEmpty extends StatelessWidget {
  const WaitlistEmpty({super.key, this.onBrowse});
  final VoidCallback? onBrowse;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DashedBox(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xxxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: p.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.hourglass_empty_rounded,
              size: 40,
              color: AppColors.primary,
            ),
          ).animate().scale(
            begin: const Offset(0.8, 0.8),
            duration: AppMotion.of(context, AppMotion.normal),
            curve: AppMotion.bounce,
          ),
          AppSpacing.v16,
          Text(
            "You're not on any waitlist",
            textAlign: TextAlign.center,
            style: AppTextStyles.h3.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          Text(
            'Join a waitlist for sold out events\nand get a chance to book.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          if (onBrowse != null) ...[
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
    );
  }
}

// ───────────────────────── Join / status panels ─────────────────────────

/// Join Waitlist: sold-out tier, one seat, how it works, Join.
/// Pops itself after a successful join.
class JoinWaitlistForm extends StatefulWidget {
  const JoinWaitlistForm({
    super.key,
    required this.eventTitle,
    required this.tiers,
    required this.offerMinutes,
    required this.onJoin,
  });

  final String eventTitle;
  final List<TierStock> tiers;
  final int offerMinutes;
  final Future<void> Function(String tierId, int quantity) onJoin;

  @override
  State<JoinWaitlistForm> createState() => _JoinWaitlistFormState();
}

class _JoinWaitlistFormState extends State<JoinWaitlistForm> {
  late String _tierId = widget.tiers.first.tier.id;
  bool _busy = false;

  Future<void> _join() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onJoin(_tierId, WaitlistLogic.maxQuantity);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      context.showToast(e.message, type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = AppTextStyles.label.copyWith(color: p.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: p.primarySoft,
                borderRadius: AppRadius.brMd,
              ),
              child: const Icon(
                Icons.hourglass_top_rounded,
                color: AppColors.primary,
              ),
            ),
            AppSpacing.h12,
            Expanded(
              child: Text(
                widget.eventTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
              ),
            ),
          ],
        ),
        if (widget.tiers.length > 1) ...[
          AppSpacing.v16,
          Text('Ticket type', style: label),
          AppSpacing.v8,
          RadioGroup<String>(
            groupValue: _tierId,
            onChanged: (v) {
              if (v == null || _busy) return;
              setState(() => _tierId = v);
            },
            child: Column(
              children: [
                for (final s in widget.tiers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _TierOption(
                      stock: s,
                      selected: s.tier.id == _tierId,
                      onTap: _busy
                          ? null
                          : () => setState(() => _tierId = s.tier.id),
                    ),
                  ),
              ],
            ),
          ),
        ] else ...[
          AppSpacing.v12,
          _TierOption(stock: widget.tiers.first, selected: true),
        ],
        AppSpacing.v16,
        InfoBanner(
          icon: Icons.notifications_active_outlined,
          message:
              "One ticket per student. You'll be notified when it becomes "
              'available. Then you have ${widget.offerMinutes} min to book it.',
        ),
        AppSpacing.v16,
        PillButton(
          label: _busy ? 'Joining…' : 'Join Waitlist',
          icon: Icons.hourglass_top_rounded,
          height: 52,
          expand: true,
          onPressed: _busy ? null : _join,
        ),
      ],
    );
  }
}

class _TierOption extends StatelessWidget {
  const _TierOption({required this.stock, required this.selected, this.onTap});
  final TierStock stock;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.fast),
      decoration: BoxDecoration(
        color: selected ? p.primarySoft : p.surfaceVariant,
        borderRadius: AppRadius.brMd,
        border: Border.all(
          color: selected ? AppColors.primary : Colors.transparent,
          width: 1.4,
        ),
      ),
      child: InkWell(
        borderRadius: AppRadius.brMd,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              if (onTap != null) Radio<String>(value: stock.tier.id),
              Expanded(
                child: Text(
                  stock.tier.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
              AppSpacing.h8,
              Text(
                Formatters.currency(stock.price, freeLabel: true),
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.primary,
                ),
              ),
              AppSpacing.h8,
              const SoftPill(label: 'Sold Out', color: AppColors.error),
            ],
          ),
        ),
      ),
    );
  }
}

/// Already waiting: queue number, seats, joined + My Waitlist / Leave.
class WaitlistStatusPanel extends StatelessWidget {
  const WaitlistStatusPanel({
    super.key,
    required this.entry,
    required this.position,
    required this.onOpenList,
    required this.onLeave,
  });

  final WaitlistEntry entry;
  final int? position;
  final VoidCallback onOpenList;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox(width: 160, child: QueueBox(position: position)),
        ).animate().scale(
          begin: const Offset(0.9, 0.9),
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.bounce,
        ),
        AppSpacing.v16,
        KeyValueRow(
          label: 'Ticket',
          value: '${entry.tierName} × ${entry.quantity}',
        ),
        KeyValueRow(
          label: 'Joined',
          value: Formatters.relative(entry.joinedAt),
        ),
        AppSpacing.v12,
        Text(
          'Keep notifications on — when a ticket opens up you get a few '
          'minutes to book it before it goes to the next person.',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v16,
        _ButtonPair(
          first: PillButton(
            label: 'My Waitlist',
            icon: Icons.format_list_numbered_rounded,
            style: PillButtonStyle.soft,
            height: 44,
            expand: true,
            onPressed: onOpenList,
          ),
          second: PillButton(
            label: 'Leave',
            icon: Icons.logout_rounded,
            style: PillButtonStyle.soft,
            color: AppColors.error,
            height: 44,
            expand: true,
            onPressed: onLeave,
          ),
        ),
      ],
    );
  }
}
