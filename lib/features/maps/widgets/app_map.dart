import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/animations/app_pressable.dart';
import '../../../data/services/map_launcher.dart';
import '../logic/map_logic.dart';

/// Base tiles for a [MapStyle]: OSM streets (dimmed in dark mode) or
/// Esri satellite imagery + roads + place labels. Free, no API key.
class AppMapTiles extends StatelessWidget {
  const AppMapTiles({super.key, required this.style, this.onError, this.reset});

  final MapStyle style;

  /// Called for every tile that fails (offline) → show a retry chip.
  final VoidCallback? onError;

  /// Add an event to reload failed tiles.
  final Stream<void>? reset;

  TileLayer _layer(String url) => TileLayer(
    urlTemplate: url,
    userAgentPackageName: MapDefaults.userAgent,
    maxNativeZoom: 19,
    reset: reset,
    errorTileCallback: onError == null ? null : (_, _, _) => onError!(),
    evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
  );

  @override
  Widget build(BuildContext context) {
    if (style == MapStyle.satellite) {
      return Stack(
        children: [
          _layer(MapDefaults.satelliteTiles),
          _layer(MapDefaults.satelliteRoads),
          _layer(MapDefaults.satelliteLabels),
        ],
      );
    }
    final tiles = _layer(MapDefaults.streetTiles);
    return context.isDark
        ? darkModeTilesContainerBuilder(context, tiles)
        : tiles;
  }
}

/// ✨ Indigo venue pin that drops in with a bounce, with its name below.
/// Use as a [Marker] child with [VenuePin.width] × [VenuePin.height]
/// (the pin tip sits exactly on the point).
class VenuePin extends StatelessWidget {
  const VenuePin({super.key, required this.label, this.compact = false});

  static const double width = 150;
  static const double height = 132;
  static const double compactSize = 64;

  final String label;

  /// Small pin without label (mini map / picker).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pin = MapPinHead(size: compact ? 38 : 52);
    final reduced = AppMotion.reduced(context);
    final dropped = reduced
        ? pin
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.bounceOut,
            builder: (_, t, child) => Transform.translate(
              offset: Offset(0, -48 * (1 - t)),
              child: Opacity(opacity: t.clamp(0, 1), child: child),
            ),
            child: pin,
          );
    if (compact) {
      return Column(
        children: [
          Expanded(
            child: Align(alignment: Alignment.bottomCenter, child: dropped),
          ),
          const Expanded(child: SizedBox()),
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: Align(alignment: Alignment.bottomCenter, child: dropped),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(999),
                boxShadow: AppShadows.elevated(Theme.of(context).brightness),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTextStyles.label.copyWith(
                  color: context.palette.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Indigo pin head (venue pin, map picker pin).
class MapPinHead extends StatelessWidget {
  const MapPinHead({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 1.25,
      child: CustomPaint(
        painter: _PinPainter(),
        child: Align(
          alignment: const Alignment(0, -0.38),
          child: Icon(
            Icons.account_balance_rounded,
            color: Colors.white,
            size: size * 0.46,
          ),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..quadraticBezierTo(size.width * 0.18, r * 1.55, 0, r)
      ..arcTo(
        Rect.fromCircle(center: Offset(r, r), radius: r),
        math.pi,
        math.pi,
        false,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        r * 1.55,
        size.width / 2,
        size.height,
      )
      ..close();
    canvas.drawShadow(path, Colors.black, 4, false);
    canvas.drawPath(path, Paint()..color = AppColors.primary);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ✨ Blue "you are here" dot with a soft pulsing halo.
class MyLocationDot extends StatefulWidget {
  const MyLocationDot({super.key});

  static const double size = 80;

  @override
  State<MyLocationDot> createState() => _MyLocationDotState();
}

class _MyLocationDotState extends State<MyLocationDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.value = 0.4;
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
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = Curves.easeOut.transform(_c.value);
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 22 + 58 * t,
              height: 22 + 58 * t,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.info.withValues(alpha: 0.30 * (1 - t)),
              ),
            ),
            child!,
          ],
        );
      },
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: AppColors.info,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
        ),
      ),
    );
  }
}

/// Round floating map button (recenter, layers, zoom) with a tooltip.
class MapRoundButton extends StatelessWidget {
  const MapRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 52,
    this.busy = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: AppPressable(
        onTap: busy ? null : onPressed,
        semanticLabel: tooltip,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: p.surface,
            shape: BoxShape.circle,
            boxShadow: AppShadows.elevated(Theme.of(context).brightness),
          ),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: AppMotion.fast,
            child: busy
                ? SizedBox(
                    key: const ValueKey('busy'),
                    width: size * 0.38,
                    height: size * 0.38,
                    child: const CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : Icon(
                    icon,
                    key: ValueKey(icon),
                    color: context.isDark
                        ? const Color(0xFFA5B4FC)
                        : AppColors.primary,
                    size: size * 0.46,
                  ),
          ),
        ),
      ),
    );
  }
}

/// One button of a [MapControlGroup].
class MapControl {
  const MapControl({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
}

/// White rounded column of map buttons (zoom, layers, …) with thin
/// dividers — like real web maps.
class MapControlGroup extends StatelessWidget {
  const MapControlGroup({super.key, required this.controls});

  final List<MapControl> controls;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = context.isDark ? const Color(0xFFA5B4FC) : AppColors.primary;
    return Container(
      width: 44,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: AppShadows.elevated(Theme.of(context).brightness),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, c) in controls.indexed) ...[
              if (i > 0)
                Divider(height: 1, indent: 10, endIndent: 10, color: p.border),
              Tooltip(
                message: c.tooltip,
                child: InkWell(
                  onTap: c.onPressed,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: AnimatedSwitcher(
                      duration: AppMotion.fast,
                      child: Icon(
                        c.icon,
                        key: ValueKey(c.icon),
                        size: 20,
                        color: color,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Required map credit ("© OpenStreetMap contributors"), tap → licence.
class MapAttributionPill extends StatelessWidget {
  const MapAttributionPill({super.key, required this.style});

  final MapStyle style;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = style == MapStyle.satellite
        ? 'Imagery © Esri · © OpenStreetMap'
        : '© OpenStreetMap contributors';
    return Tooltip(
      message: 'Map data licence',
      child: GestureDetector(
        onTap: () => const MapLauncher().openUrl(MapLinks.osmCopyright),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            text,
            style: AppTextStyles.micro.copyWith(color: p.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// "Map couldn't load" chip with Retry (offline tiles).
class MapOfflineChip extends StatelessWidget {
  const MapOfflineChip({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onRetry,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 16, color: p.textSecondary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  "Map couldn't load",
                  style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Retry',
                style: AppTextStyles.label.copyWith(color: AppColors.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ✨ Smooth fly-to for a [MapController] (fit with padding = keeps the
/// target clear of sheets/panels). Instant when reduce-motion is on.
class AnimatedMapMover {
  AnimatedMapMover({required this.controller, required TickerProvider vsync})
    : _anim = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 800),
      );

  final MapController controller;
  final AnimationController _anim;
  VoidCallback? _tick;

  /// Fits [points] inside the map minus [padding].
  void fit(
    List<LatLng> points, {
    EdgeInsets padding = const EdgeInsets.all(48),
    double maxZoom = MapDefaults.venueZoom,
    bool instant = false,
  }) {
    final MapCamera from;
    try {
      from = controller.camera; // throws before the map is ready
    } catch (_) {
      return;
    }
    final to = CameraFit.coordinates(
      coordinates: points,
      padding: padding,
      maxZoom: maxZoom,
    ).fit(from);
    _flyTo(from.center, from.zoom, to.center, to.zoom, instant);
  }

  void _flyTo(LatLng a, double za, LatLng b, double zb, bool instant) {
    if (_tick != null) _anim.removeListener(_tick!);
    if (instant) {
      controller.move(b, zb);
      return;
    }
    // Zoom out a little mid-flight for long jumps (feels like flying).
    final dip = math.min(1.5, GeoMath.haversineKm(a, b) / 2);
    _tick = () {
      final t = AppMotion.emphasized.transform(_anim.value);
      final z = za + (zb - za) * t - dip * math.sin(math.pi * t);
      controller.move(
        LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        ),
        z,
      );
    };
    _anim.addListener(_tick!);
    unawaited(_anim.forward(from: 0));
  }

  /// Zoom in/out by [delta] around the current center.
  void zoomBy(double delta) {
    final c = controller.camera;
    final z = (c.zoom + delta).clamp(MapDefaults.minZoom, MapDefaults.maxZoom);
    _flyTo(c.center, c.zoom, c.center, z, false);
  }

  void dispose() => _anim.dispose();
}
