import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/event_categories.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/venue_model.dart';
import '../../../data/models/venue_slot.dart';
import '../../../providers/event_form_provider.dart' show ClashStatus;
import '../../../providers/event_lifecycle_provider.dart';
import '../../events/logic/event_form_logic.dart';
import '../../inventory/widgets/inventory_widgets.dart';
import '../logic/lifecycle_logic.dart';

/// Bordered white box used by every M22 field (design: soft cards).
BoxDecoration _box(BuildContext context, {Color? border, Color? color}) {
  final p = context.palette;
  return BoxDecoration(
    color: color ?? p.surface,
    borderRadius: AppRadius.brMd,
    border: Border.all(color: border ?? p.border),
  );
}

/// Amber "Schedule Change Notice" / red "Event Refund Policy".
class LifecycleNotice extends StatelessWidget {
  const LifecycleNotice({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      label: '$title. $message',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: context.isDark ? 0.16 : 0.09),
          borderRadius: AppRadius.brMd,
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, size: 18, color: Colors.white),
            ),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ),
                  AppSpacing.v4,
                  Text(
                    message,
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
    );
  }
}

/// Cover | title, date, venue.
class LifecycleEventCard extends StatelessWidget {
  const LifecycleEventCard({super.key, required this.event});

  final EventModel event;

  Widget _meta(BuildContext context, IconData icon, String text) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 15, color: p.textSecondary),
          AppSpacing.h8,
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cat = EventCategories.byId(e.category);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: _box(context),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 68,
            child: e.coverUrl.isEmpty
                ? DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: AppRadius.brSm,
                    ),
                    child: Icon(cat.icon, color: Colors.white, size: 28),
                  )
                : AppNetworkImage(
                    url: e.coverUrl,
                    borderRadius: AppRadius.brSm,
                    memCacheWidth: 204,
                  ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
                _meta(
                  context,
                  Icons.calendar_today_outlined,
                  Formatters.dateWithDay(e.startAt),
                ),
                _meta(context, Icons.location_on_outlined, e.venueName),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "New Event Date" / "New Time Slot" / "Venue" tile.
class LifecycleFieldTile extends StatelessWidget {
  const LifecycleFieldTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.trailing = Icons.expand_more_rounded,
    this.error,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final IconData trailing;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final err = error;
    final enabled = onTap != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          enabled: enabled,
          label: '$label, $value',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: AppRadius.brMd,
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.fast),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: _box(
                  context,
                  border: err != null ? AppColors.error : null,
                  color: enabled ? null : p.surfaceVariant,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: p.surfaceVariant,
                        borderRadius: AppRadius.brSm,
                      ),
                      child: Icon(icon, size: 19, color: p.textSecondary),
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: AppTextStyles.micro.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                          AppSpacing.v4,
                          AnimatedSwitcher(
                            duration: AppMotion.of(context, AppMotion.normal),
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(
                                position: Tween(
                                  begin: const Offset(0, 0.3),
                                  end: Offset.zero,
                                ).animate(a),
                                child: child,
                              ),
                            ),
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.centerLeft,
                              children: [...previous, ?current],
                            ),
                            child: Text(
                              value,
                              key: ValueKey(value),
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
                    AppSpacing.h8,
                    Icon(
                      enabled ? trailing : Icons.lock_outline_rounded,
                      size: 20,
                      color: p.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (err != null) _FieldError(err),
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs, left: AppSpacing.xs),
    child: Text(
      text,
      style: AppTextStyles.caption.copyWith(color: AppColors.error),
    ),
  ).animate().fadeIn(duration: AppMotion.of(context, AppMotion.fast));
}

/// "Anti-Clash Status" row with a live pill.
class AntiClashRow extends StatelessWidget {
  const AntiClashRow({
    super.key,
    required this.status,
    required this.slot,
    required this.start,
    required this.customPlace,
    required this.changed,
    required this.valid,
  });

  final ClashStatus status;
  final VenueSlot? slot;
  final DateTime start;

  /// The event uses its own place (no venue schedule to check).
  final bool customPlace;

  /// Date, time or venue differs from the current schedule.
  final bool changed;

  /// The date / time is valid (otherwise nothing to check yet).
  final bool valid;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = slot;
    final (IconData? icon, String label, Color color) = switch (status) {
      _ when customPlace => (
        Icons.info_outline_rounded,
        'Own place · no check',
        p.textSecondary,
      ),
      _ when !changed => (
        Icons.event_repeat_rounded,
        'No change yet',
        p.textSecondary,
      ),
      _ when !valid => (
        Icons.edit_calendar_outlined,
        'Pick a valid time',
        p.textSecondary,
      ),
      ClashStatus.checking => (null, 'Checking…', p.textSecondary),
      ClashStatus.free => (
        Icons.check_rounded,
        'Venue Available',
        AppColors.success,
      ),
      ClashStatus.clash => (Icons.close_rounded, 'Clash', AppColors.error),
      ClashStatus.failed => (
        Icons.wifi_off_rounded,
        'Checked on approval',
        AppColors.warning,
      ),
      ClashStatus.idle => (null, '—', p.textSecondary),
    };
    final clash = status == ClashStatus.clash && s != null && !customPlace;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: _box(
        context,
        border: clash ? AppColors.error.withValues(alpha: 0.5) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Anti-Clash Status',
                  style: AppTextStyles.caption.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Flexible(
                child: AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  layoutBuilder: (current, previous) => Align(
                    alignment: Alignment.centerRight,
                    child: Stack(
                      alignment: Alignment.centerRight,
                      children: [...previous, ?current],
                    ),
                  ),
                  transitionBuilder: (child, a) => ScaleTransition(
                    scale: Tween(begin: 0.85, end: 1.0).animate(a),
                    child: FadeTransition(opacity: a, child: child),
                  ),
                  child: Container(
                    key: ValueKey(label),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: AppRadius.brPill,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null)
                          Icon(icon, size: 14, color: color)
                        else
                          SizedBox.square(
                            dimension: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: color,
                            ),
                          ),
                        AppSpacing.h4,
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.micro.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (clash) ...[
            AppSpacing.v8,
            Text(
              EventFormLogic.clashMessage(s, start),
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ).animate().fadeIn().slideY(begin: -0.2, end: 0),
          ],
        ],
      ),
    );
  }
}

/// Label + borderless text area + "86/250" (design text cards).
class LifecycleTextCard extends StatelessWidget {
  const LifecycleTextCard({
    super.key,
    required this.label,
    required this.controller,
    required this.maxLength,
    required this.onChanged,
    this.hint,
    this.error,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final int maxLength;
  final ValueChanged<String> onChanged;
  final String? hint;
  final String? error;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final err = error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          decoration: _box(
            context,
            border: err != null ? AppColors.error : null,
            color: enabled ? null : p.surfaceVariant,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label,
                style: AppTextStyles.micro.copyWith(color: p.textSecondary),
              ),
              TextField(
                controller: controller,
                enabled: enabled,
                onChanged: onChanged,
                minLines: 3,
                maxLines: 6,
                maxLength: maxLength,
                textCapitalization: TextCapitalization.sentences,
                style: AppTextStyles.body.copyWith(color: p.textPrimary),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: AppTextStyles.body.copyWith(color: p.textHint),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.sm,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, v, _) => Text(
                    '${v.text.length}/$maxLength',
                    style: AppTextStyles.micro.copyWith(color: p.textHint),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (err != null) _FieldError(err),
      ],
    );
  }
}

/// Dashed red "Request Cancellation ›" row.
class DashedActionRow extends StatelessWidget {
  const DashedActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AppColors.error,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: AppPressable(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBorder(color: color.withValues(alpha: 0.7)),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                AppSpacing.h12,
                Expanded(
                  child: Text(
                    label,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: color,
                      decoration: TextDecoration.underline,
                      decorationColor: color,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.md),
        ),
      );
    for (final PathMetric m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// "Reason for Cancellation" dropdown card.
class CancelReasonCard extends StatelessWidget {
  const CancelReasonCard({
    super.key,
    required this.value,
    required this.onChanged,
    this.error,
  });

  final String? value;
  final ValueChanged<String?>? onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: _box(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reason for Cancellation',
            style: AppTextStyles.micro.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v8,
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: _box(context),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: value,
                isExpanded: true,
                borderRadius: AppRadius.brMd,
                dropdownColor: p.surface,
                icon: Icon(Icons.expand_more_rounded, color: p.textSecondary),
                hint: Text(
                  'Select a reason',
                  style: AppTextStyles.body.copyWith(color: p.textHint),
                ),
                style: AppTextStyles.body.copyWith(color: p.textPrimary),
                onChanged: onChanged,
                items: [
                  for (final r in LifecycleLogic.cancelReasons)
                    DropdownMenuItem(
                      value: r,
                      child: Text(r, overflow: TextOverflow.ellipsis),
                    ),
                ],
              ),
            ),
          ),
          if (error case final e?) _FieldError(e),
        ],
      ),
    );
  }
}

/// "Confirmation Text — Type "CANCEL" to confirm" + a small field with a
/// green check once it matches.
class ConfirmWordCard extends StatelessWidget {
  const ConfirmWordCard({
    super.key,
    required this.controller,
    required this.matched,
    required this.onChanged,
    this.enabled = true,
  });

  final TextEditingController controller;
  final bool matched;
  final ValueChanged<String> onChanged;
  final bool enabled;

  Widget _field(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.fast),
      padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.sm),
      decoration: _box(
        context,
        border: matched ? AppColors.success.withValues(alpha: 0.6) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              onChanged: onChanged,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              style: AppTextStyles.bodyMedium.copyWith(
                color: p.textPrimary,
                letterSpacing: 1,
              ),
              decoration: InputDecoration(
                hintText: LifecycleLogic.confirmWord,
                hintStyle: AppTextStyles.body.copyWith(color: p.textHint),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.md,
                ),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: Icon(
              matched
                  ? Icons.check_circle_outline_rounded
                  : Icons.radio_button_unchecked_rounded,
              key: ValueKey(matched),
              size: 20,
              color: matched ? AppColors.success : p.textHint,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Confirmation Text',
          style: AppTextStyles.micro.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v4,
        Text(
          'Type "${LifecycleLogic.confirmWord}" to confirm',
          style: AppTextStyles.caption.copyWith(color: p.textPrimary),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: _box(context),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < 300
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [text, AppSpacing.v8, _field(context)],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  AppSpacing.h12,
                  SizedBox(width: 136, child: _field(context)),
                ],
              ),
      ),
    );
  }
}

/// Web aside: current schedule → requested schedule.
class ScheduleCompareCard extends StatelessWidget {
  const ScheduleCompareCard({
    super.key,
    required this.event,
    required this.start,
    required this.end,
    required this.venueName,
  });

  final EventModel event;
  final DateTime start;
  final DateTime end;
  final String venueName;

  Widget _column(
    BuildContext context, {
    required String title,
    required DateTime s,
    required DateTime e,
    required String venue,
    required Color color,
  }) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: AppRadius.brMd,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: AppTextStyles.micro.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          AppSpacing.v8,
          Text(
            Formatters.dateWithDay(s),
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v4,
          Text(
            LifecycleLogic.slotLabel(s, e),
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v4,
          Text(
            venue,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Schedule change',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v12,
          _column(
            context,
            title: 'Current',
            s: event.startAt,
            e: event.endAt,
            venue: event.venueName,
            color: p.textSecondary,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Icon(Icons.south_rounded, color: p.textHint)
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .moveY(begin: -2, end: 2, duration: 900.ms),
          ),
          AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            layoutBuilder: (current, previous) => Stack(
              children: [
                ...previous,
                if (current != null)
                  SizedBox(width: double.infinity, child: current),
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey('$start$end$venueName'),
              child: _column(
                context,
                title: 'Requested',
                s: start,
                e: end,
                venue: venueName,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "What happens next" numbered list.
class LifecycleStepsCard extends StatelessWidget {
  const LifecycleStepsCard({
    super.key,
    required this.title,
    required this.steps,
    this.color = AppColors.primary,
  });

  final String title;
  final List<String> steps;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v12,
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: AppTextStyles.micro.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: Text(
                      s,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ).staggered(i),
        ],
      ),
    );
  }
}

/// Bookings / money affected by the cancellation.
class CancelImpactCard extends StatelessWidget {
  const CancelImpactCard({
    super.key,
    required this.impact,
    required this.event,
  });

  /// Null while loading.
  final CancelImpact? impact;
  final EventModel event;

  Widget _stat(BuildContext context, String label, int value) {
    final p = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: p.surfaceVariant,
          borderRadius: AppRadius.brMd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedCount(
              value: value,
              style: AppTextStyles.h2.copyWith(color: p.textPrimary),
            ),
            AppSpacing.v4,
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.micro.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final i = impact;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Cancellation impact',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v12,
          if (i == null)
            const ShimmerList(
              itemCount: 1,
              layout: ShimmerLayout.card,
              padding: EdgeInsets.zero,
              shrinkWrap: true,
            )
          else ...[
            Row(
              children: [
                _stat(context, 'Bookings', i.bookings),
                AppSpacing.h12,
                _stat(context, 'Tickets sold', event.counters.bookings),
              ],
            ),
            AppSpacing.v12,
            KeyValueRow(
              label: 'Refunds (up to)',
              value: Formatters.currency(i.amount),
            ),
            if (i.pending > 0)
              KeyValueRow(
                label: 'Payments verifying',
                value: Formatters.number(i.pending),
              ),
            AppSpacing.v8,
            Text(
              LifecycleLogic.impactText(i),
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Event Status → "Manage event": Postpone / Cancel before the start,
/// Mark as Completed after the end.
class ManageEventCard extends StatelessWidget {
  const ManageEventCard({
    super.key,
    required this.event,
    required this.now,
    required this.onPostpone,
    required this.onCancel,
    required this.onComplete,
    required this.completing,
  });

  final EventModel event;
  final DateTime now;
  final VoidCallback onPostpone;
  final VoidCallback onCancel;
  final VoidCallback onComplete;
  final bool completing;

  static bool visible(EventModel e, DateTime now) =>
      LifecycleLogic.canRequest(e, now) || LifecycleLogic.canComplete(e, now);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final request = LifecycleLogic.canRequest(event, now);
    final complete = LifecycleLogic.canComplete(event, now);
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Manage event',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v4,
          Text(
            request
                ? 'Date, time or venue changes need admin re-approval.'
                : 'The event has ended — finish it to thank attendees.',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v16,
          if (request) ...[
            AppButton.outline(
              label: 'Postpone event',
              icon: Icons.update_rounded,
              size: AppButtonSize.md,
              onPressed: onPostpone,
            ),
            AppSpacing.v8,
            AppButton.outline(
              label: 'Cancel event',
              icon: Icons.event_busy_rounded,
              color: AppColors.error,
              size: AppButtonSize.md,
              onPressed: onCancel,
            ),
          ],
          if (complete)
            AppButton(
              label: 'Mark as completed',
              icon: Icons.task_alt_rounded,
              color: AppColors.success,
              size: AppButtonSize.md,
              isLoading: completing,
              onPressed: completing ? null : onComplete,
            ),
        ],
      ),
    );
  }
}

/// Refund progress of a cancelled event (admin review + organizer
/// status). Counts what is left by itself; hidden when nothing is open.
class RefundStatusCard extends StatefulWidget {
  const RefundStatusCard({super.key, required this.event});

  final EventModel event;

  @override
  State<RefundStatusCard> createState() => _RefundStatusCardState();
}

class _RefundStatusCardState extends State<RefundStatusCard> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(RefundStatusCard old) {
    super.didUpdateWidget(old);
    if (old.event.status != widget.event.status) _check();
  }

  void _check() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) context.read<EventLifecycleProvider>().check(widget.event);
  });

  Future<void> _run() async {
    final life = context.read<EventLifecycleProvider>();
    try {
      final run = await life.refundAll(widget.event);
      if (run == null || !mounted) return;
      context.showToast(
        run.failed == 0
            ? 'All ${run.done} bookings handled'
            : '${run.done} handled · ${run.failed} failed — try again',
        type: run.failed == 0 ? ToastType.success : ToastType.warning,
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final life = context.watch<EventLifecycleProvider>();
    final p = context.palette;
    final run = life.run;
    final left = life.remaining;
    final Widget child;
    if (life.running) {
      final r = run ?? const RefundRun(total: 0);
      child = Column(
        key: const ValueKey('running'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  'Refunding ${r.handled} of ${r.total}…',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.v12,
          ClipRRect(
            borderRadius: AppRadius.brPill,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: r.progress),
              duration: AppMotion.of(context, AppMotion.normal),
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: p.surfaceVariant,
              ),
            ),
          ),
          AppSpacing.v8,
          Text(
            'Keep this page open. Each booking is refunded on its own, so '
            'nothing is lost if it stops.',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      );
    } else if (left != null && left > 0) {
      child = Column(
        key: const ValueKey('left'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoBanner(
            type: BannerType.warning,
            icon: Icons.currency_exchange_rounded,
            title: 'Refunds pending',
            message:
                '$left booking${left == 1 ? '' : 's'} of this cancelled event '
                'still need${left == 1 ? 's' : ''} a refund.',
          ),
          AppSpacing.v12,
          AppButton.danger(
            label: run == null ? 'Refund all now' : 'Continue refunds',
            icon: Icons.currency_exchange_rounded,
            size: AppButtonSize.md,
            onPressed: life.isAvailable ? _run : null,
          ),
        ],
      );
    } else if (run != null && left == 0) {
      child = InfoBanner(
        key: const ValueKey('done'),
        type: BannerType.success,
        icon: Icons.task_alt_rounded,
        title: 'Refunds complete',
        message:
            '${run.done} booking${run.done == 1 ? '' : 's'} refunded. '
            'Students were notified and their QR codes no longer work.',
      );
    } else {
      child = const SizedBox.shrink(key: ValueKey('none'));
    }
    final body = AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.normal),
        child: child,
      ),
    );
    if (child is SizedBox) return body;
    return CleanCard(padding: const EdgeInsets.all(AppSpacing.lg), child: body);
  }
}

/// Bottom sheet (phone) / dialog (web): pick the venue. [customName] =
/// the event's own place (id '').
Future<String?> showVenueChoice(
  BuildContext context, {
  required bool wide,
  required List<VenueModel> venues,
  required String current,
  required int seats,
  String? customName,
}) {
  return showInventoryPanel<String>(
    context,
    wide: wide,
    title: 'Choose venue',
    builder: (ctx) {
      final p = ctx.palette;
      final options = [
        if (customName != null) ('', customName, 'Current place', 0),
        for (final v in venues)
          (
            v.id,
            v.name,
            v.campus.isEmpty
                ? '${Formatters.number(v.capacity)} seats'
                : '${v.campus} · ${Formatters.number(v.capacity)} seats',
            v.capacity,
          ),
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (id, name, sub, cap)) in options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Material(
                color: id == current ? p.primarySoft : p.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.brMd,
                  side: BorderSide(
                    color: id == current ? AppColors.primary : p.border,
                  ),
                ),
                child: ListTile(
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadius.brMd,
                  ),
                  leading: Icon(
                    id.isEmpty
                        ? Icons.place_outlined
                        : Icons.meeting_room_outlined,
                    color: id == current ? AppColors.primary : p.textSecondary,
                  ),
                  title: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    cap > 0 && cap < seats ? '$sub · too small' : sub,
                    style: AppTextStyles.caption.copyWith(
                      color: cap > 0 && cap < seats
                          ? AppColors.error
                          : p.textSecondary,
                    ),
                  ),
                  trailing: id == current
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(ctx).pop(id),
                ),
              ),
            ).staggered(i),
        ],
      );
    },
  );
}

/// Start time, then end time (PKT minutes after midnight).
Future<(int, int)?> pickTimeSlot(
  BuildContext context, {
  required int startMinutes,
  required int endMinutes,
}) async {
  final s = await showTimePicker(
    context: context,
    helpText: 'START TIME',
    initialTime: TimeOfDay(hour: startMinutes ~/ 60, minute: startMinutes % 60),
  );
  if (s == null || !context.mounted) return null;
  final start = s.hour * 60 + s.minute;
  final length = (endMinutes - startMinutes) % (24 * 60);
  final suggested = (start + (length == 0 ? 60 : length)) % (24 * 60);
  final e = await showTimePicker(
    context: context,
    helpText: 'END TIME',
    initialTime: TimeOfDay(hour: suggested ~/ 60, minute: suggested % 60),
  );
  return (start, e == null ? suggested : e.hour * 60 + e.minute);
}
