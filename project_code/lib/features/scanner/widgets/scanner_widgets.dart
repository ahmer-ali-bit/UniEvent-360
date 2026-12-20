import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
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
import '../../../data/models/volunteer_models.dart';
import '../../inventory/widgets/inventory_widgets.dart';
import '../logic/scan_logic.dart';

/// Colour + icon of a scan result (cards, chips, rows).
abstract final class ScanLook {
  static Color color(ScanResult r) => switch (r) {
    ScanResult.valid => AppColors.success,
    ScanResult.alreadyScanned || ScanResult.wrongEvent => AppColors.warning,
    ScanResult.fake ||
    ScanResult.tampered ||
    ScanResult.cancelled => AppColors.error,
  };

  static IconData icon(ScanResult r) => switch (r) {
    ScanResult.valid => Icons.check_circle_rounded,
    ScanResult.alreadyScanned => Icons.warning_rounded,
    ScanResult.wrongEvent => Icons.event_busy_rounded,
    ScanResult.tampered => Icons.gpp_bad_rounded,
    ScanResult.cancelled => Icons.block_rounded,
    ScanResult.fake => Icons.cancel_rounded,
  };

  static Color outcomeColor(ScanOutcome o) =>
      o.result == null ? AppColors.error : color(o.result!);

  static IconData outcomeIcon(ScanOutcome o) =>
      o.result == null ? Icons.lock_rounded : icon(o.result!);
}

/// Haptic + system sound per result (no audio package needed).
abstract final class ScanFeedback {
  static Future<void> play(ScanOutcome o) async {
    if (o.isValid) {
      await HapticFeedback.mediumImpact();
      await SystemSound.play(SystemSoundType.click);
    } else {
      await HapticFeedback.heavyImpact();
      await SystemSound.play(SystemSoundType.alert);
    }
  }
}

/// "● Online" / "● Offline" pill (light or on the dark camera bar).
class ConnectionPill extends StatelessWidget {
  const ConnectionPill({super.key, required this.online, this.dark = false});

  final bool online;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final c = online ? AppColors.success : AppColors.error;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? Colors.transparent : c.withValues(alpha: 0.10),
        borderRadius: AppRadius.brPill,
        border: dark ? null : Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            online ? Icons.check_circle_rounded : Icons.wifi_off_rounded,
            size: 15,
            color: c,
          ),
          AppSpacing.h4,
          Text(
            online ? 'Online' : 'Offline',
            style: AppTextStyles.caption.copyWith(
              color: c,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small coloured result chip ("Valid Entry", "Fake").
class ScanChip extends StatelessWidget {
  const ScanChip({super.key, required this.result});

  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    final c = ScanLook.color(result);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: AppRadius.brSm,
        border: Border.all(color: c.withValues(alpha: 0.30)),
      ),
      child: Text(
        ScanLogic.chip(result),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.micro.copyWith(
          color: c,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// One scan line: icon, name, tier / code, time and the result chip.
/// [detailed] = history row (code + tier/time column + chevron).
class ScanTile extends StatelessWidget {
  const ScanTile({
    super.key,
    required this.scan,
    this.detailed = false,
    this.onTap,
  });

  final ScanModel scan;
  final bool detailed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = scan.result;
    final name = scan.holderName ?? ScanLogic.chip(r);
    final sub = detailed
        ? (scan.ticketCode ?? scan.note ?? scan.gate)
        : (scan.tierName == null ? scan.gate : '${scan.tierName} Tier');
    final time = Formatters.time(scan.at);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.brMd,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          child: Row(
            children: [
              Icon(ScanLook.icon(r), color: ScanLook.color(r), size: 26),
              AppSpacing.h12,
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (detailed) ...[
                AppSpacing.h8,
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        scan.tierName == null
                            ? scan.gate
                            : '${scan.tierName} Tier',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.micro.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      Text(
                        time,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.micro.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              AppSpacing.h8,
              if (detailed)
                // Fixed width → chips and chevrons line up row to row.
                SizedBox(
                  width: 112,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ScanChip(result: r),
                    ),
                  ),
                )
              else
                Flexible(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        time,
                        style: AppTextStyles.micro.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      AppSpacing.v4,
                      ScanChip(result: r),
                    ],
                  ),
                ),
              if (detailed) ...[
                AppSpacing.h4,
                Icon(Icons.chevron_right_rounded, color: p.textHint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashboard figure card: tinted icon tile + label + animated number.
class ScanCountCard extends StatelessWidget {
  const ScanCountCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: AppRadius.brMd,
            ),
            child: Icon(icon, color: color),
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
                  style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                ),
                AnimatedCount(
                  value: value,
                  style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Your Assigned Event": banner, title, date, time, venue, gate and
/// duty status. [onChange] shows a chooser link (several duties).
class AssignedEventCard extends StatelessWidget {
  const AssignedEventCard({
    super.key,
    required this.assignment,
    required this.event,
    required this.duty,
    this.onChange,
  });

  final VolunteerAssignment assignment;
  final EventModel? event;
  final DutyLog? duty;
  final VoidCallback? onChange;

  Widget _line(BuildContext context, IconData icon, String text) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 16, color: p.textSecondary),
        AppSpacing.h8,
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _banner(BuildContext context) {
    final url = event?.coverUrl ?? '';
    return ClipRRect(
      borderRadius: AppRadius.brMd,
      child: AspectRatio(
        aspectRatio: 16 / 5,
        child: url.isEmpty
            ? DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: AppColors.primaryGradient,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.confirmation_number_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Text(
                          assignment.eventTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.h3.copyWith(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : AppNetworkImage(url: url, memCacheWidth: 900),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assignment;
    final start = event?.startAt ?? a.eventStartAt;
    final end = event?.endAt ?? a.eventEndAt;
    final venue = event?.venueName ?? a.venueName;
    final d = duty;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Your Assigned Event',
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
              ),
              if (onChange != null)
                TextButton.icon(
                  onPressed: onChange,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Change'),
                ),
            ],
          ),
          AppSpacing.v8,
          _banner(context),
          AppSpacing.v12,
          Text(
            event?.title ?? a.eventTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.h3.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _inline(
                context,
                Icons.calendar_today_outlined,
                Formatters.dateWithDay(start),
              ),
              _inline(
                context,
                Icons.schedule_rounded,
                Formatters.timeRange(start, end),
              ),
            ],
          ),
          if (venue.isNotEmpty) ...[
            AppSpacing.v4,
            _line(context, Icons.location_on_outlined, venue),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Divider(height: 1, color: p.border),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: AppRadius.brPill,
                        ),
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Your Gate',
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                            Text(
                              a.gate,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.title.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                VerticalDivider(width: AppSpacing.xxl, color: p.border),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Duty Status',
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: d == null ? p.textHint : AppColors.success,
                          ),
                          AppSpacing.h4,
                          Expanded(
                            child: Text(
                              d == null ? 'Not checked in' : 'On Duty Since',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (d != null)
                        Text(
                          Formatters.time(d.checkInAt),
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _inline(BuildContext context, IconData icon, String text) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: p.textSecondary),
        AppSpacing.h8,
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// Big glowing result card over the camera (tap = next ticket).
class ScanResultCard extends StatelessWidget {
  const ScanResultCard({super.key, required this.verdict, this.onTap});

  final ScanVerdict verdict;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final o = verdict.outcome;
    final c = ScanLook.outcomeColor(o);
    final icon = ScanLook.outcomeIcon(o);
    return Semantics(
          liveRegion: true,
          label: '${o.headline}. ${verdict.message}',
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  c.withValues(alpha: 0.22),
                  const Color(0xF0101418),
                ),
                borderRadius: AppRadius.brLg,
                border: Border.all(color: c, width: 1.5),
                boxShadow: [
                  BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: 24),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.withValues(alpha: 0.18),
                      border: Border.all(color: c, width: 2.5),
                    ),
                    child: Icon(icon, color: Colors.white, size: 34),
                  ).animate().scale(
                    begin: const Offset(0.6, 0.6),
                    duration: AppMotion.of(context, AppMotion.normal),
                    curve: Curves.easeOutBack,
                  ),
                  AppSpacing.h16,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          o.headline,
                          style: AppTextStyles.title.copyWith(
                            color: c,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        AppSpacing.v4,
                        Text(
                          verdict.message,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.title.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        )
        .animate()
        .fadeIn(duration: AppMotion.of(context, AppMotion.fast))
        .slideY(
          begin: 0.25,
          end: 0,
          duration: AppMotion.of(context, AppMotion.normal),
          curve: Curves.easeOutCubic,
        );
  }
}

/// Orange corner frame + moving scan line over the camera.
class ScanFrame extends StatefulWidget {
  const ScanFrame({super.key, required this.active});

  /// False → the line stops (locked / processing).
  final bool active;

  @override
  State<ScanFrame> createState() => _ScanFrameState();
}

class _ScanFrameState extends State<ScanFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _line = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ScanFrame old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !AppMotion.reduced(context);
    if (run && !_line.isAnimating) {
      _line.repeat(reverse: true);
    } else if (!run && _line.isAnimating) {
      _line.stop();
    }
  }

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = (c.biggest.shortestSide * 0.72).clamp(160.0, 340.0);
        return Center(
          child: SizedBox.square(
            dimension: side,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _CornerPainter()),
                ),
                if (widget.active)
                  AnimatedBuilder(
                    animation: _line,
                    builder: (context, _) => Positioned(
                      left: side * 0.06,
                      right: side * 0.06,
                      top: side * (0.08 + 0.84 * _line.value),
                      child: Container(
                        height: 2.5,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accent.withValues(alpha: 0.7),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final l = size.shortestSide * 0.16;
    const r = 18.0;
    final w = size.width, h = size.height;
    // Line → rounded corner (radius r) → line.
    Path corner(Offset a, Offset b, Offset c, Offset d) => Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..arcToPoint(c, radius: const Radius.circular(r))
      ..lineTo(d.dx, d.dy);
    for (final p in [
      corner(
        Offset(0, l),
        const Offset(0, r),
        const Offset(r, 0),
        Offset(l, 0),
      ),
      corner(Offset(w - l, 0), Offset(w - r, 0), Offset(w, r), Offset(w, l)),
      corner(
        Offset(w, h - l),
        Offset(w, h - r),
        Offset(w - r, h),
        Offset(w - l, h),
      ),
      corner(Offset(l, h), Offset(r, h), Offset(0, h - r), Offset(0, h - l)),
    ]) {
      canvas.drawPath(p, paint);
    }
  }

  @override
  bool shouldRepaint(_CornerPainter oldDelegate) => false;
}

/// Lock card over the camera (offline / outside the event window).
class ScanLockCard extends StatelessWidget {
  const ScanLockCard({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.lock_rounded,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: const Color(0xE6101418),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.error, size: 40),
          AppSpacing.v12,
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.title.copyWith(color: Colors.white),
          ),
          AppSpacing.v8,
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: Colors.white70),
          ),
          if (actionLabel != null) ...[
            AppSpacing.v16,
            PillButton(
              label: actionLabel!,
              icon: Icons.refresh_rounded,
              onPressed: onAction,
              color: AppColors.accent,
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: AppMotion.of(context, AppMotion.normal));
  }
}

/// Manual Entry: phone = bottom sheet, web = dialog. Pops the text.
Future<String?> showManualEntry(BuildContext context, {required bool wide}) =>
    showInventoryPanel<String>(
      context,
      wide: wide,
      title: 'Manual Entry',
      builder: (_) => const ManualEntryForm(),
    );

/// Booking ID / Ticket ID box. Inside a sheet it pops the text; with
/// [onSubmit] (web side panel) it calls back and clears itself.
class ManualEntryForm extends StatefulWidget {
  const ManualEntryForm({super.key, this.onSubmit, this.busy = false});

  final ValueChanged<String>? onSubmit;
  final bool busy;

  @override
  State<ManualEntryForm> createState() => _ManualEntryFormState();
}

class _ManualEntryFormState extends State<ManualEntryForm> {
  final _text = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _verify() {
    if (!(_form.currentState?.validate() ?? false)) return;
    final value = _text.text.trim();
    final cb = widget.onSubmit;
    if (cb == null) {
      Navigator.of(context).pop(value);
    } else {
      cb(value);
      _text.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Booking ID or Ticket ID',
            hint: 'e.g. UE2510254789-1',
            controller: _text,
            autofocus: widget.onSubmit == null,
            prefixIcon: Icons.confirmation_number_outlined,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _verify(),
            validator: (v) => ScanLogic.parseManual(v ?? '') == null
                ? 'Enter a Booking ID like UE2510254789'
                : null,
          ),
          AppSpacing.v8,
          Text(
            'Printed under the QR on the ticket. Add -2, -3 … for one seat '
            'of a group booking.',
            style: AppTextStyles.caption.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
          AppSpacing.v16,
          AppButton(
            label: 'Verify Ticket',
            icon: Icons.verified_outlined,
            isLoading: widget.busy,
            onPressed: widget.busy ? null : _verify,
          ),
        ],
      ),
    );
  }
}

/// Several tickets behind one booking code → pick the seat at the gate.
Future<TicketModel?> showTicketPicker(
  BuildContext context, {
  required bool wide,
  required List<TicketModel> tickets,
}) => showInventoryPanel<TicketModel>(
  context,
  wide: wide,
  title: 'Choose a seat',
  builder: (ctx) {
    final p = ctx.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, t) in tickets.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: p.primarySoft,
              child: Text(
                '${t.seat}',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            title: Text(
              t.holderName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${t.tierName} · ${ScanLogic.ticketCode(t)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: SoftPill(
              label: t.status.label,
              color: t.isActive ? AppColors.success : AppColors.warning,
            ),
            onTap: () => Navigator.of(ctx).pop(t),
          ).staggered(i),
      ],
    );
  },
);

/// History row → all details of that scan.
Future<void> showScanDetails(
  BuildContext context, {
  required bool wide,
  required ScanModel scan,
}) => showInventoryPanel<void>(
  context,
  wide: wide,
  title: 'Scan Details',
  builder: (ctx) {
    final r = scan.result;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(ScanLook.icon(r), color: ScanLook.color(r), size: 32),
            AppSpacing.h12,
            Expanded(
              child: Text(
                r.label,
                style: AppTextStyles.h3.copyWith(color: ScanLook.color(r)),
              ),
            ),
          ],
        ),
        AppSpacing.v12,
        if (scan.holderName != null)
          KeyValueRow(label: 'Ticket holder', value: scan.holderName!),
        if (scan.tierName != null)
          KeyValueRow(label: 'Tier', value: scan.tierName!),
        if (scan.ticketCode != null)
          KeyValueRow(label: 'Ticket', value: scan.ticketCode!),
        KeyValueRow(label: 'Gate', value: scan.gate),
        KeyValueRow(label: 'Scanned', value: Formatters.dateTime(scan.at)),
        if (scan.note != null) KeyValueRow(label: 'Note', value: scan.note!),
      ],
    );
  },
);
