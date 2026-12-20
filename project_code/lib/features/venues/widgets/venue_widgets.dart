import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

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
import '../logic/venue_logic.dart';

IconData facilityIcon(String f) => switch (f) {
  'Wi-Fi' => Icons.wifi_rounded,
  'AC' => Icons.ac_unit_rounded,
  'Projector' => Icons.cast_for_education_outlined,
  'Sound System' => Icons.volume_up_outlined,
  'Parking' => Icons.local_parking_rounded,
  'Catering' => Icons.restaurant_outlined,
  'Stage' => Icons.theater_comedy_outlined,
  'Lift' => Icons.elevator_outlined,
  'Green Room' => Icons.meeting_room_outlined,
  'Power Backup' => Icons.bolt_rounded,
  _ => Icons.check_circle_outline_rounded,
};

IconData venueTypeIcon(String t) => switch (t) {
  'Auditorium' => Icons.theaters_outlined,
  'Seminar Hall' => Icons.co_present_outlined,
  'Lab' => Icons.computer_outlined,
  'Classroom' => Icons.class_outlined,
  'Sports Ground' => Icons.sports_cricket_outlined,
  'Open Air' => Icons.park_outlined,
  'Multipurpose Hall' => Icons.domain_outlined,
  _ => Icons.location_city_rounded,
};

Color venueStatusColor(VenueStatus s) => switch (s) {
  VenueStatus.active => AppColors.success,
  VenueStatus.maintenance => AppColors.accent,
  VenueStatus.inactive => AppColors.lightTextSecondary,
};

IconData venueStatusIcon(VenueStatus s) => switch (s) {
  VenueStatus.active => Icons.check_box_rounded,
  VenueStatus.maintenance => Icons.construction_rounded,
  VenueStatus.inactive => Icons.do_not_disturb_on_outlined,
};

/// Small outlined facility pill ("📶 Wi-Fi").
class FacilityChip extends StatelessWidget {
  const FacilityChip({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brSm,
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(facilityIcon(label), size: 13, color: AppColors.primary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.micro.copyWith(color: p.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Green "Active" / orange "Maintenance" / grey "Inactive".
class VenueStatusChip extends StatelessWidget {
  const VenueStatusChip({super.key, required this.status});
  final VenueStatus status;

  @override
  Widget build(BuildContext context) {
    final c = venueStatusColor(status);
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => ScaleTransition(
        scale: a,
        child: FadeTransition(opacity: a, child: child),
      ),
      child: Container(
        key: ValueKey(status),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: c.withValues(alpha: context.isDark ? 0.2 : 0.1),
          borderRadius: AppRadius.brSm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(venueStatusIcon(status), size: 16, color: c),
            const SizedBox(width: 6),
            Text(status.label, style: AppTextStyles.label.copyWith(color: c)),
          ],
        ),
      ),
    );
  }
}

/// Cover photo, or a soft gradient with the venue-type icon.
class VenueCover extends StatelessWidget {
  const VenueCover({super.key, required this.venue, this.cacheWidth = 400});
  final VenueModel venue;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final url = venue.coverUrl;
    if (url != null) {
      return AppNetworkImage(url: url, memCacheWidth: cacheWidth);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: 0.85),
            AppColors.primaryDark,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          venueTypeIcon(venue.type),
          color: Colors.white.withValues(alpha: 0.9),
          size: 36,
        ),
      ),
    );
  }
}

/// "32 venues · ● 28 active · ● 4 under maintenance (· N inactive)".
/// Each status is a filter (tap again to clear).
class VenueSummaryBar extends StatelessWidget {
  const VenueSummaryBar({
    super.key,
    required this.summary,
    required this.status,
    required this.onStatus,
  });

  final VenueSummary summary;
  final VenueStatus? status;
  final ValueChanged<VenueStatus> onStatus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget pill(Widget child, {VenueStatus? s}) {
      final selected = s != null && status == s;
      final box = AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : p.surfaceVariant,
          borderRadius: AppRadius.brMd,
          border: Border.all(
            color: selected ? AppColors.primary : p.border.withValues(alpha: 0),
          ),
        ),
        child: child,
      );
      if (s == null) return box;
      return Semantics(
        button: true,
        selected: selected,
        child: AppPressable(
          onTap: () {
            HapticFeedback.selectionClick();
            onStatus(s);
          },
          child: box,
        ),
      );
    }

    Widget dot(VenueStatus s, int n, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: venueStatusColor(s),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        AnimatedCount(
          value: n,
          style: AppTextStyles.bodyMedium.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          ' $label',
          style: AppTextStyles.body.copyWith(color: p.textSecondary),
        ),
      ],
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          pill(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.account_tree_outlined,
                  size: 18,
                  color: p.textSecondary,
                ),
                AppSpacing.h8,
                AnimatedCount(
                  value: summary.total,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  summary.total == 1 ? ' venue' : ' venues',
                  style: AppTextStyles.body.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          pill(
            dot(VenueStatus.active, summary.active, 'active'),
            s: VenueStatus.active,
          ),
          AppSpacing.h8,
          pill(
            dot(VenueStatus.maintenance, summary.maintenance, 'maintenance'),
            s: VenueStatus.maintenance,
          ),
          if (summary.inactive > 0 || status == VenueStatus.inactive) ...[
            AppSpacing.h8,
            pill(
              dot(VenueStatus.inactive, summary.inactive, 'inactive'),
              s: VenueStatus.inactive,
            ),
          ],
        ],
      ),
    );
  }
}

/// One venue. Phone: photo left + details (design). [grid] (web): photo
/// on top with the status over it, hover lift.
class VenueCard extends StatefulWidget {
  const VenueCard({
    super.key,
    required this.venue,
    required this.busy,
    required this.onEdit,
    required this.onToggleActive,
    this.grid = false,
  });

  final VenueModel venue;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final bool grid;

  @override
  State<VenueCard> createState() => _VenueCardState();
}

class _VenueCardState extends State<VenueCard> {
  bool _hover = false;

  static const int _maxChips = 4;

  Widget _info(BuildContext context) {
    final p = context.palette;
    final v = widget.venue;
    final meta = AppTextStyles.caption.copyWith(color: p.textSecondary);
    Widget line(IconData icon, String text) => Row(
      children: [
        Icon(icon, size: 15, color: p.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    final extra = v.facilities.length - _maxChips;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          v.name,
          style: AppTextStyles.title.copyWith(color: p.textPrimary),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        AppSpacing.v8,
        line(Icons.account_balance_outlined, VenueLogic.campusLabel(v.campus)),
        AppSpacing.v4,
        line(Icons.groups_outlined, VenueLogic.seatsLabel(v.capacity)),
        if (v.facilities.isNotEmpty) ...[
          AppSpacing.v8,
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in v.facilities.take(_maxChips))
                FacilityChip(label: f),
              if (extra > 0)
                Tooltip(
                  message: v.facilities.skip(_maxChips).join(', '),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: AppRadius.brSm,
                    ),
                    child: Text(
                      '+$extra',
                      style: AppTextStyles.micro.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _actions(BuildContext context, {required bool showStatus}) {
    final p = context.palette;
    final v = widget.venue;
    final active = v.isActive;
    final toggleColor = active ? AppColors.error : AppColors.success;
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          onPressed: widget.onEdit,
          style: TextButton.styleFrom(
            foregroundColor: p.textPrimary,
            textStyle: AppTextStyles.label,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            visualDensity: VisualDensity.compact,
          ),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Edit'),
        ),
        Container(
          width: 1,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          color: p.border,
        ),
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.fast),
          child: widget.busy
              ? const Padding(
                  key: ValueKey('busy'),
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : TextButton.icon(
                  key: ValueKey(active),
                  onPressed: widget.onToggleActive,
                  style: TextButton.styleFrom(
                    foregroundColor: toggleColor,
                    textStyle: AppTextStyles.label,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: Icon(
                    active
                        ? Icons.power_settings_new_rounded
                        : Icons.play_circle_outline_rounded,
                    size: 18,
                  ),
                  label: Text(active ? 'Deactivate' : 'Activate'),
                ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => Row(
        children: [
          Expanded(
            child: showStatus
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: VenueStatusChip(status: VenueLogic.statusOf(v)),
                    ),
                  )
                : Text(
                    v.type,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth * 0.68),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: buttons,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = widget.venue;
    final inactive = !v.isActive;
    final photo = ClipRRect(
      borderRadius: AppRadius.brMd,
      child: AnimatedOpacity(
        duration: AppMotion.of(context, AppMotion.normal),
        opacity: inactive ? 0.55 : 1,
        child: VenueCover(venue: v),
      ),
    );

    final Widget body;
    if (widget.grid) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 2.2,
            child: Stack(
              fit: StackFit.expand,
              children: [
                photo,
                Positioned(
                  left: AppSpacing.sm,
                  top: AppSpacing.sm,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: AppRadius.brSm,
                    ),
                    child: VenueStatusChip(status: VenueLogic.statusOf(v)),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.v12,
          _info(context),
          AppSpacing.v8,
          Divider(height: 1, color: p.border),
          AppSpacing.v4,
          _actions(context, showStatus: false),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final w = (c.maxWidth * 0.38).clamp(96.0, 180.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: w, height: w * 0.75, child: photo),
                  AppSpacing.h16,
                  Expanded(child: _info(context)),
                ],
              );
            },
          ),
          AppSpacing.v12,
          Divider(height: 1, color: p.border),
          AppSpacing.v8,
          _actions(context, showStatus: true),
        ],
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        curve: AppMotion.enter,
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brLg,
          border: Border.all(
            color: _hover
                ? AppColors.primary.withValues(alpha: 0.35)
                : p.border.withValues(alpha: 0.8),
          ),
          boxShadow: [
            BoxShadow(
              color: (_hover ? AppColors.primary : Colors.black).withValues(
                alpha: _hover ? 0.12 : 0.03,
              ),
              blurRadius: _hover ? 20 : 8,
              offset: Offset(0, _hover ? 8 : 2),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: AppRadius.brLg,
            onTap: widget.onEdit,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

/// Warning list: events that still use the venue.
class VenueHoldingNote extends StatelessWidget {
  const VenueHoldingNote({super.key, required this.events});
  final List<EventModel> events;

  static const int _shown = 4;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = events.length;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.warningSoft,
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            VenueLogic.holdingTitle(n),
            style: AppTextStyles.bodyMedium.copyWith(
              color: p.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          AppSpacing.v8,
          for (final e in events.take(_shown))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '• ${e.title} — ${Formatters.date(e.startAt)}',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  AppSpacing.h8,
                  StatusBadge(status: e.status.value, dense: true),
                ],
              ),
            ),
          if (n > _shown)
            Text(
              '+ ${n - _shown} more',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          AppSpacing.v4,
          Text(
            'These events keep their booking. New events can no longer '
            'pick this venue.',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Confirm before hiding a venue (deactivate / maintenance). Lists the
/// events that still use it. True = go ahead.
Future<bool> showVenueHideDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  List<EventModel> events = const [],
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final p = context.palette;
      return Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xl),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: p.warningSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.warning,
                      ),
                    ).animate().scale(
                      curve: Curves.elasticOut,
                      duration: 700.ms,
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Text(
                        title,
                        style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                      ),
                    ),
                  ],
                ),
                AppSpacing.v12,
                Text(
                  message,
                  style: AppTextStyles.body.copyWith(color: p.textSecondary),
                ),
                if (events.isNotEmpty) ...[
                  AppSpacing.v12,
                  VenueHoldingNote(events: events),
                ],
                AppSpacing.v20,
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: 'Cancel',
                        variant: AppButtonVariant.outline,
                        onPressed: () => Navigator.pop(context, false),
                      ),
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: AppButton(
                        label: confirmLabel,
                        variant: AppButtonVariant.danger,
                        onPressed: () => Navigator.pop(context, true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return ok ?? false;
}
