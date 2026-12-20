import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/animations/app_pressable.dart';
import '../logic/map_logic.dart';
import 'app_map.dart';

/// Small non-interactive map with a venue pin (Event Details M06,
/// Add Venue M27, picked-location previews). Tap → [onTap].
class MiniMapPreview extends StatelessWidget {
  const MiniMapPreview({
    super.key,
    required this.point,
    this.height = 160,
    this.zoom = 15.5,
    this.onTap,
  });

  final LatLng point;
  final double height;
  final double zoom;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final map = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: p.surfaceVariant,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Stack(
          children: [
            IgnorePointer(
              child: FlutterMap(
                key: ValueKey(point),
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: zoom,
                  backgroundColor: p.surfaceVariant,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: [
                  const AppMapTiles(style: MapStyle.street),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: VenuePin.compactSize,
                        height: VenuePin.compactSize,
                        child: const VenuePin(label: '', compact: true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Positioned(
              left: 6,
              bottom: 6,
              child: MapAttributionPill(style: MapStyle.street),
            ),
            if (onTap != null)
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.open_in_full_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Open map',
                        style: AppTextStyles.micro.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (onTap == null) return map;
    return AppPressable(
      onTap: onTap,
      scale: 0.98,
      semanticLabel: 'Open map',
      child: map,
    );
  }
}
