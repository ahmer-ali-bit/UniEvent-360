import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/animations/animated_count.dart';
import '../../../core/widgets/animations/staggered_item.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/clean_widgets.dart';
import '../../../core/widgets/key_value_row.dart';
import '../../../data/models/venue_model.dart';
import '../../../data/services/location_service.dart';
import '../logic/map_logic.dart';
import 'route_widgets.dart';

/// Icon for a venue facility name ("Wi-Fi", "AC", "Parking", ...).
IconData facilityIcon(String facility) {
  final f = facility.toLowerCase();
  bool has(List<String> keys) => keys.any(f.contains);
  if (has(['wi-fi', 'wifi', 'internet'])) return Icons.wifi_rounded;
  if (f == 'ac' || has(['air', 'cool'])) return Icons.ac_unit_rounded;
  if (has(['parking'])) return Icons.local_parking_rounded;
  if (has(['projector', 'screen', 'multimedia'])) {
    return Icons.present_to_all_rounded;
  }
  if (has(['sound', 'mic', 'audio', 'speaker'])) return Icons.mic_rounded;
  if (has(['stage'])) return Icons.theater_comedy_rounded;
  if (has(['wheelchair', 'accessib'])) return Icons.accessible_rounded;
  if (has(['generator', 'power', 'backup', 'ups'])) return Icons.bolt_rounded;
  if (has(['computer', 'lab', 'pc'])) return Icons.computer_rounded;
  if (has(['cafe', 'food', 'canteen'])) return Icons.local_cafe_rounded;
  if (has(['prayer', 'masjid', 'mosque'])) return Icons.mosque_rounded;
  return Icons.check_circle_outline_rounded;
}

/// Venue card of the map: name, travel modes, distance, ETA,
/// facilities, Start / Call Venue. Phone = bottom sheet, web = side card.
class VenueInfoPanel extends StatelessWidget {
  const VenueInfoPanel({
    super.key,
    required this.venue,
    required this.onDirections,
    required this.onLocationAction,
    this.estimate,
    this.access,
    this.locating = false,
    this.onCall,
    this.mode = TravelMode.car,
    this.modeSelector,
    this.onStart,
    this.onSteps,
    this.showDetails = true,
  });

  final VenueModel venue;
  final TravelEstimate? estimate;
  final LocationAccess? access;
  final bool locating;

  /// Opens Google / Apple Maps. Null = venue has no coordinates.
  final VoidCallback? onDirections;

  /// In-app navigation. Null = no route yet → "Get Directions" instead.
  final VoidCallback? onStart;

  /// Phone: opens the steps sheet.
  final VoidCallback? onSteps;

  final TravelMode mode;

  /// Car / Cycle / Walk pills (shown once the location is known).
  final Widget? modeSelector;

  /// Null = no phone number (button hidden).
  final VoidCallback? onCall;

  /// "Enable location" prompt tapped.
  final VoidCallback onLocationAction;

  /// About + details section ([VenueAbout]).
  final bool showDetails;

  String get _subtitle => venue.address.trim().isNotEmpty
      ? venue.address
      : venue.campus.trim().isNotEmpty
      ? venue.campus
      : 'IUB Bahawalpur';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final primary = onStart ?? onDirections;
    final maps = onStart != null ? onDirections : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: p.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.account_balance_rounded,
                color: AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    venue.name,
                    style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle,
                    style: AppTextStyles.body.copyWith(color: p.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (modeSelector != null) ...[
          const SizedBox(height: AppSpacing.lg),
          modeSelector!,
        ],
        const SizedBox(height: AppSpacing.lg),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          alignment: Alignment.topCenter,
          child: _travel(context),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (primary != null)
          LayoutBuilder(
            // Small phones: a slightly smaller button.
            builder: (context, c) => AppButton(
              label: onStart != null ? 'Start' : 'Get Directions',
              icon: onStart != null
                  ? Icons.navigation_rounded
                  : Icons.near_me_rounded,
              size: c.maxWidth < 340 ? AppButtonSize.md : AppButtonSize.lg,
              onPressed: primary,
            ),
          ),
        if (onCall != null || onSteps != null || maps != null) ...[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (onCall != null)
                PillButton(
                  label: 'Call Venue',
                  icon: Icons.call_rounded,
                  style: PillButtonStyle.soft,
                  onPressed: onCall,
                ),
              if (onSteps != null)
                PillButton(
                  label: 'Steps',
                  icon: Icons.format_list_bulleted_rounded,
                  style: PillButtonStyle.soft,
                  onPressed: onSteps,
                ),
              if (maps != null)
                PillButton(
                  label: 'Open in Maps app',
                  icon: Icons.open_in_new_rounded,
                  style: PillButtonStyle.soft,
                  onPressed: maps,
                ),
            ],
          ),
        ],
        if (venue.facilities.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (i, f) in venue.facilities.indexed)
                SoftPill(
                  label: f,
                  icon: facilityIcon(f),
                  color: p.textSecondary,
                  background: p.surfaceVariant,
                ).staggered(i, axis: Axis.horizontal),
            ],
          ),
        ],
        if (showDetails) ...[
          const SizedBox(height: AppSpacing.xxl),
          VenueAbout(venue: venue),
        ],
      ],
    );
  }

  Widget _travel(BuildContext context) {
    final p = context.palette;
    final est = estimate;
    if (est != null) {
      final style = AppTextStyles.bodyMedium.copyWith(
        color: p.textPrimary,
        fontWeight: FontWeight.w700,
      );
      return Row(
        key: const ValueKey('eta'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _StatTile(
              stacked: true,
              icon: Icons.location_on_rounded,
              child: AnimatedCount(
                value: est.distanceKm,
                style: style,
                formatter: (v) => MapFormat.distance(v.toDouble()),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _StatTile(
              stacked: true,
              icon: travelModeIcon(mode),
              child: AnimatedCount(
                value: est.minutes,
                style: style,
                formatter: (v) => MapFormat.travel(
                  TravelEstimate(
                    distanceKm: est.distanceKm,
                    duration: Duration(minutes: v.round()),
                    approximate: est.approximate,
                  ),
                  mode: mode,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (locating) {
      return _StatTile(
        icon: Icons.my_location_rounded,
        child: Text(
          'Finding your location…',
          style: AppTextStyles.body.copyWith(color: p.textSecondary),
        ),
      );
    }
    final (String label, IconData icon) = switch (access) {
      LocationAccess.serviceOff => (
        'Turn on location for distance & ETA',
        Icons.location_disabled_rounded,
      ),
      LocationAccess.deniedForever => (
        'Allow location in Settings for distance & ETA',
        Icons.settings_rounded,
      ),
      LocationAccess.denied => (
        'Enable location for distance & ETA',
        Icons.my_location_rounded,
      ),
      _ => ('', Icons.my_location_rounded),
    };
    if (label.isEmpty) return const SizedBox(width: double.infinity);
    return _StatTile(
      icon: icon,
      onTap: onLocationAction,
      child: Text(
        label,
        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.primary),
      ),
    );
  }
}

/// Grey rounded tile: indigo icon dot + text (optionally tappable).
/// [stacked] = icon above the text (distance / ETA pair).
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.child,
    this.onTap,
    this.stacked = false,
  });

  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tap = onTap;
    final dot = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: p.surface, shape: BoxShape.circle),
      child: Icon(icon, size: 18, color: AppColors.primary),
    );
    return Material(
      color: p.surfaceVariant,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    dot,
                    const SizedBox(height: AppSpacing.sm),
                    DefaultTextStyle.merge(maxLines: 2, child: child),
                  ],
                )
              : Row(
                  children: [
                    dot,
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: DefaultTextStyle.merge(maxLines: 2, child: child),
                    ),
                    if (tap != null)
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.primary,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// "About this venue" text + type, capacity, campus, maintenance.
class VenueAbout extends StatelessWidget {
  const VenueAbout({super.key, required this.venue});

  final VenueModel venue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'About this venue',
          style: AppTextStyles.title.copyWith(color: p.textPrimary),
        ),
        if (venue.description.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            venue.description,
            style: AppTextStyles.body.copyWith(
              color: p.textSecondary,
              height: 1.5,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (venue.type.isNotEmpty)
          KeyValueRow(
            label: 'Type',
            value: venue.type,
            icon: Icons.category_outlined,
          ),
        if (venue.capacity > 0)
          KeyValueRow(
            label: 'Capacity',
            value: '${venue.capacity} seats',
            icon: Icons.event_seat_outlined,
          ),
        if (venue.campus.isNotEmpty)
          KeyValueRow(
            label: 'Campus',
            value: venue.campus,
            icon: Icons.school_outlined,
          ),
        if (venue.isUnderMaintenance) ...[
          const SizedBox(height: AppSpacing.sm),
          const SoftPill(
            label: 'Under maintenance',
            icon: Icons.construction_rounded,
            color: AppColors.warning,
          ),
        ],
      ],
    );
  }
}
