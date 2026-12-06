import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/map_logic.dart';

extension PlaceKindStyle on PlaceKind {
  IconData get icon => switch (this) {
    PlaceKind.campus => Icons.account_balance_rounded,
    PlaceKind.education => Icons.school_rounded,
    PlaceKind.worship => Icons.mosque_rounded,
    PlaceKind.food => Icons.restaurant_rounded,
    PlaceKind.health => Icons.local_hospital_rounded,
    PlaceKind.shop => Icons.storefront_rounded,
    PlaceKind.stay => Icons.hotel_rounded,
    PlaceKind.park => Icons.park_rounded,
    PlaceKind.bank => Icons.account_balance_wallet_rounded,
    PlaceKind.transport => Icons.directions_bus_rounded,
    PlaceKind.office => Icons.business_rounded,
    PlaceKind.coordinates => Icons.pin_drop_rounded,
    PlaceKind.other => Icons.place_rounded,
  };

  Color get color => switch (this) {
    PlaceKind.campus => AppColors.primary,
    PlaceKind.education => AppColors.roleSuperAdmin,
    PlaceKind.worship => AppColors.success,
    PlaceKind.food => AppColors.accent,
    PlaceKind.health => AppColors.error,
    PlaceKind.shop => AppColors.roleOrganizer,
    PlaceKind.stay => AppColors.info,
    PlaceKind.park => const Color(0xFF059669),
    PlaceKind.bank => AppColors.gold,
    PlaceKind.transport => const Color(0xFF475569),
    PlaceKind.office => AppColors.primaryDark,
    PlaceKind.coordinates => AppColors.accent,
    PlaceKind.other => AppColors.accent,
  };
}

/// Round tinted icon for a place.
class PlaceAvatar extends StatelessWidget {
  const PlaceAvatar({super.key, required this.kind, this.size = 36});

  final PlaceKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: kind.color.withValues(alpha: context.isDark ? 0.22 : 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(kind.icon, size: size * 0.55, color: kind.color),
    );
  }
}

/// ✨ Small labelled place dot on the map. Use as a [Marker] child with
/// [PoiMarker.width] × [PoiMarker.height] (the dot sits on the point).
class PoiMarker extends StatelessWidget {
  const PoiMarker({
    super.key,
    required this.place,
    required this.index,
    required this.onTap,
    this.selected = false,
  });

  static const double width = 120;
  static const double height = 80;
  static const double _dot = 26;

  final PlaceResult place;
  final int index;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = place.kind.color;
    final dot = AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.fast),
      width: selected ? _dot + 6 : _dot,
      height: selected ? _dot + 6 : _dot,
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Icon(place.kind.icon, size: 14, color: Colors.white),
    );
    final body = Tooltip(
      message: place.name,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot,
            const SizedBox(height: 2),
            Text(
              place.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.micro.copyWith(
                color: const Color(0xFF1E293B),
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
                shadows: const [
                  Shadow(color: Colors.white, blurRadius: 3),
                  Shadow(color: Colors.white, blurRadius: 6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final placed = Stack(
      children: [
        Positioned(
          top: height / 2 - _dot / 2 - (selected ? 3 : 0),
          left: 0,
          right: 0,
          child: body,
        ),
      ],
    );
    if (AppMotion.reduced(context)) return placed;
    return placed
        .animate(delay: Duration(milliseconds: 40 * index))
        .scaleXY(begin: 0.3, curve: Curves.easeOutBack, duration: 380.ms)
        .fadeIn(duration: 200.ms);
  }
}

/// ✨ "Nearby places" chips under the address — tap = use that place.
class NearbyStrip extends StatelessWidget {
  const NearbyStrip({
    super.key,
    required this.places,
    required this.loading,
    required this.selectedName,
    required this.onTap,
  });

  static const double height = 38;

  final List<PlaceResult> places;
  final bool loading;
  final String selectedName;
  final ValueChanged<PlaceResult> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final Widget child;
    if (loading && places.isEmpty) {
      // Clipped on small phones instead of overflowing.
      child = SingleChildScrollView(
        key: const ValueKey('loading'),
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        child: Row(
          children: [
            for (final w in const [110.0, 86.0, 124.0]) ...[
              SkeletonBox(width: w, height: 34, radius: 17),
              const SizedBox(width: AppSpacing.sm),
            ],
          ],
        ),
      );
    } else if (places.isEmpty) {
      child = Align(
        key: const ValueKey('empty'),
        alignment: Alignment.centerLeft,
        child: Text(
          'No named places here. Drag the pin to the exact spot.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(color: palette.textSecondary),
        ),
      );
    } else {
      child = ListView.separated(
        key: ValueKey(places.first.point),
        scrollDirection: Axis.horizontal,
        itemCount: places.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (_, i) => _NearbyChip(
          place: places[i],
          selected: places[i].name == selectedName,
          onTap: () => onTap(places[i]),
        ).staggered(i, axis: Axis.horizontal),
      );
    }
    return SizedBox(
      height: height,
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.normal),
        child: child,
      ),
    );
  }
}

class _NearbyChip extends StatelessWidget {
  const _NearbyChip({
    required this.place,
    required this.selected,
    required this.onTap,
  });

  final PlaceResult place;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final c = place.kind.color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.brPill,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          constraints: const BoxConstraints(maxWidth: 200),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: selected ? c : palette.surfaceVariant,
            borderRadius: AppRadius.brPill,
            border: Border.all(color: selected ? c : palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                place.kind.icon,
                size: 16,
                color: selected ? Colors.white : c,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  place.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(
                    color: selected ? Colors.white : palette.textPrimary,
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

/// One place row (search results, recent, campus picks).
class PlaceTile extends StatelessWidget {
  const PlaceTile({
    super.key,
    required this.place,
    required this.onTap,
    this.query = '',
    this.distanceKm,
  });

  final PlaceResult place;
  final VoidCallback onTap;

  /// Typed text, shown bold inside the name.
  final String query;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final base = AppTextStyles.bodyMedium.copyWith(color: palette.textPrimary);
    final km = distanceKm;
    return ListTile(
      onTap: onTap,
      leading: PlaceAvatar(kind: place.kind),
      title: Text.rich(
        TextSpan(children: _spans(place.name, query.trim(), base)),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: place.address.isEmpty
          ? null
          : Text(
              place.address,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                color: palette.textSecondary,
              ),
            ),
      trailing: km == null
          ? null
          : Text(
              MapFormat.compact(km),
              style: AppTextStyles.caption.copyWith(color: palette.textHint),
            ),
    );
  }

  static List<TextSpan> _spans(String text, String q, TextStyle base) {
    final i = q.isEmpty ? -1 : text.toLowerCase().indexOf(q.toLowerCase());
    if (i < 0) return [TextSpan(text: text, style: base)];
    final bold = base.copyWith(
      fontWeight: FontWeight.w800,
      color: AppColors.primary,
    );
    return [
      TextSpan(text: text.substring(0, i), style: base),
      TextSpan(text: text.substring(i, i + q.length), style: bold),
      TextSpan(text: text.substring(i + q.length), style: base),
    ];
  }
}

/// Shown when the search box is focused and empty: IUB picks + recent.
class PlaceSuggestions extends StatelessWidget {
  const PlaceSuggestions({
    super.key,
    required this.recent,
    required this.onTap,
    required this.onClearRecent,
  });

  final List<PlaceResult> recent;
  final ValueChanged<PlaceResult> onTap;
  final VoidCallback onClearRecent;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget header(String text, {Widget? action}) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.micro.copyWith(color: palette.textHint),
            ),
          ),
          ?action,
        ],
      ),
    );
    var i = 0;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      children: [
        if (recent.isNotEmpty) ...[
          header(
            'RECENT',
            action: TextButton(
              onPressed: onClearRecent,
              child: const Text('Clear'),
            ),
          ),
          for (final r in recent)
            PlaceTile(place: r, onTap: () => onTap(r)).staggered(i++),
        ],
        header('IUB CAMPUSES'),
        for (final r in CampusPlaces.all)
          PlaceTile(place: r, onTap: () => onTap(r)).staggered(i++),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            0,
          ),
          child: Row(
            children: [
              Icon(Icons.lightbulb_rounded, size: 16, color: AppColors.gold),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Tip: paste coordinates or a map link, e.g. 29.379, 71.765',
                  style: AppTextStyles.caption.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
