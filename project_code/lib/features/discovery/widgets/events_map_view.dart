import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/animations/staggered_item.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../maps/logic/map_logic.dart';
import '../../maps/widgets/app_map.dart';
import 'discovery_widgets.dart';

/// Explore → Map: one pin per venue (with an event count). Tap a pin →
/// that venue's events slide up. Free OSM tiles, no API key.
class EventsMapView extends StatefulWidget {
  const EventsMapView({
    super.key,
    required this.events,
    required this.user,
    this.bottomPadding = 0,
  });

  final List<EventModel> events;
  final UserModel? user;

  /// Space kept free at the bottom (e.g. a floating nav bar).
  final double bottomPadding;

  @override
  State<EventsMapView> createState() => _EventsMapViewState();
}

class _EventsMapViewState extends State<EventsMapView>
    with TickerProviderStateMixin {
  final _map = MapController();
  late final _mover = AnimatedMapMover(controller: _map, vsync: this);
  String? _selected;
  bool _ready = false;

  /// Events grouped by venue point (events without a location skipped).
  Map<String, List<EventModel>> get _groups {
    final out = <String, List<EventModel>>{};
    for (final e in widget.events) {
      if (e.venueLat == 0 && e.venueLng == 0) continue;
      final key =
          '${e.venueLat.toStringAsFixed(4)},${e.venueLng.toStringAsFixed(4)}';
      (out[key] ??= []).add(e);
    }
    return out;
  }

  LatLng _point(EventModel e) => LatLng(e.venueLat, e.venueLng);

  void _fitAll({bool instant = false}) {
    final points = [for (final g in _groups.values) _point(g.first)];
    if (points.isEmpty || !_ready) return;
    _mover.fit(
      points,
      padding: EdgeInsets.fromLTRB(56, 96, 56, 56 + widget.bottomPadding),
      instant: instant,
    );
  }

  void _select(String key, LatLng at) {
    setState(() => _selected = key);
    _mover.fit([
      at,
    ], padding: EdgeInsets.fromLTRB(48, 48, 48, 260 + widget.bottomPadding));
  }

  @override
  void didUpdateWidget(EventsMapView old) {
    super.didUpdateWidget(old);
    if (_selected != null && !_groups.containsKey(_selected)) {
      _selected = null;
    }
  }

  @override
  void dispose() {
    _mover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groups = _groups;
    final placed = groups.values.fold<int>(0, (n, g) => n + g.length);
    final missing = widget.events.length - placed;
    final picked = groups[_selected];
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: MapDefaults.iubCampus,
            initialZoom: 14,
            minZoom: MapDefaults.minZoom,
            maxZoom: MapDefaults.maxZoom,
            backgroundColor: p.surfaceVariant,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              _ready = true;
              _fitAll(instant: true);
            },
            onTap: (_, _) => setState(() => _selected = null),
          ),
          children: [
            const AppMapTiles(style: MapStyle.street),
            MarkerLayer(
              markers: [
                for (final g in groups.entries)
                  Marker(
                    point: _point(g.value.first),
                    width: _EventPin.size,
                    height: _EventPin.size + 10,
                    alignment: Alignment.topCenter,
                    child: _EventPin(
                      count: g.value.length,
                      icon: EventCategories.byId(g.value.first.category).icon,
                      selected: g.key == _selected,
                      label: g.value.first.venueName,
                      onTap: () => _select(g.key, _point(g.value.first)),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          left: AppSpacing.page,
          top: AppSpacing.md,
          right: 72,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: AppRadius.brPill,
                boxShadow: AppShadows.card(Theme.of(context).brightness),
              ),
              child: Text(
                missing > 0
                    ? '$placed on map · $missing without location'
                    : '$placed ${placed == 1 ? 'event' : 'events'} on map',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: AppSpacing.page,
          top: AppSpacing.md,
          child: MapRoundButton(
            icon: Icons.fit_screen_rounded,
            tooltip: 'Show all events',
            size: 44,
            onPressed: groups.isEmpty ? null : _fitAll,
          ),
        ),
        Positioned(
          right: AppSpacing.sm,
          bottom: AppSpacing.sm + widget.bottomPadding,
          child: const MapAttributionPill(style: MapStyle.street),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: AppSpacing.xl + widget.bottomPadding,
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            transitionBuilder: (child, a) => SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.4),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: a, curve: AppMotion.enter)),
              child: FadeTransition(opacity: a, child: child),
            ),
            child: picked == null
                ? const SizedBox(key: ValueKey('none'), width: double.infinity)
                : _VenueEvents(
                    key: ValueKey(_selected),
                    events: picked,
                    user: widget.user,
                  ),
          ),
        ),
      ],
    );
  }
}

/// Round pin with the venue's event count (pops in, grows when picked).
class _EventPin extends StatelessWidget {
  const _EventPin({
    required this.count,
    required this.icon,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  static const double size = 52;

  final int count;
  final IconData icon;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? const Color(0xFF1E1B4B) : AppColors.primary;
    return Semantics(
      button: true,
      label: '$label, $count events',
      child: GestureDetector(
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.of(context, AppMotion.slow),
          curve: Curves.elasticOut,
          builder: (_, t, child) => Transform.scale(
            scale: t * (selected ? 1.15 : 1),
            alignment: Alignment.bottomCenter,
            child: child,
          ),
          child: Column(
            children: [
              AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.fast),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(icon, color: Colors.white, size: 22),
                    if (count > 1)
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: AppRadius.brPill,
                          ),
                          child: Text(
                            '$count',
                            style: AppTextStyles.micro.copyWith(
                              color: color,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              CustomPaint(size: const Size(12, 8), painter: _TipPainter(color)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TipPainter extends CustomPainter {
  const _TipPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TipPainter old) => old.color != color;
}

/// Events at the picked venue (horizontal cards).
class _VenueEvents extends StatelessWidget {
  const _VenueEvents({super.key, required this.events, required this.user});

  final List<EventModel> events;
  final UserModel? user;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cardWidth = (w - AppSpacing.page * 2).clamp(240.0, 360.0);
    return SizedBox(
      height: 132 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        itemCount: events.length,
        separatorBuilder: (_, _) => AppSpacing.h12,
        itemBuilder: (_, i) => SizedBox(
          width: cardWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: AppRadius.brMd,
              boxShadow: AppShadows.elevated(Theme.of(context).brightness),
            ),
            child: DiscoveryMiniCard(event: events[i], user: user),
          ),
        ).staggered(i, axis: Axis.horizontal),
      ),
    );
  }
}
