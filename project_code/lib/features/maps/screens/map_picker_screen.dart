import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/services/geocoding_service.dart';
import '../../../data/services/location_service.dart';
import '../../../providers/map_picker_provider.dart';
import '../logic/map_logic.dart';
import '../widgets/app_map.dart';
import '../widgets/place_widgets.dart';

/// Pick a point on the map (M27 Add/Edit Venue, M18 Other place). Drag
/// the map under the fixed pin, tap the map or a nearby place dot, or
/// search (Photon + Nominatim, free). Confirm → pops a [PickedLocation].
class MapPickerScreen extends StatelessWidget {
  const MapPickerScreen({super.key, this.initial});

  final PickedLocation? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => MapPickerProvider(
        geocoding: c.read<GeocodingService>(),
        prefs: c.read<SharedPreferences>(),
        initial: initial,
      )..start(),
      child: _MapPickerView(start: initial?.point ?? MapDefaults.iubCampus),
    );
  }
}

class _MapPickerView extends StatefulWidget {
  const _MapPickerView({required this.start});
  final LatLng start;

  @override
  State<_MapPickerView> createState() => _MapPickerViewState();
}

class _MapPickerViewState extends State<_MapPickerView>
    with SingleTickerProviderStateMixin {
  final MapController _map = MapController();
  late final AnimatedMapMover _mover;
  final TextEditingController _search = TextEditingController();
  final StreamController<void> _reset = StreamController<void>.broadcast();
  bool _tilesFailed = false;
  bool _locating = false;
  bool _focused = false;
  bool _showPois = true;

  /// Place dots show from this zoom level.
  static const double _poiZoom = 15;

  MapPickerProvider get _p => context.read<MapPickerProvider>();

  @override
  void initState() {
    super.initState();
    _mover = AnimatedMapMover(controller: _map, vsync: this);
  }

  @override
  void dispose() {
    _mover.dispose();
    _map.dispose();
    _search.dispose();
    _reset.close();
    super.dispose();
  }

  bool get _reduced => AppMotion.reduced(context);

  double get _zoom {
    try {
      return _map.camera.zoom;
    } catch (_) {
      return MapDefaults.pickerZoom;
    }
  }

  void _flyTo(LatLng p, {double? zoom}) => _mover.fit(
    [p],
    padding: EdgeInsets.zero,
    maxZoom: zoom ?? _zoom,
    instant: _reduced,
  );

  void _select(PlaceResult r) {
    context.unfocus();
    _search.clear();
    _p.select(r);
    _flyTo(r.point, zoom: 17);
  }

  Future<void> _myLocation() async {
    setState(() => _locating = true);
    final (point, access) = await _p.myLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    if (point != null) {
      _flyTo(point, zoom: 17);
      return;
    }
    if (access == LocationAccess.denied) {
      context.showToast(
        'Location permission is needed',
        type: ToastType.warning,
      );
      return;
    }
    if (access == LocationAccess.granted) {
      context.showToast('Could not get your location', type: ToastType.error);
      return;
    }
    final open = await AppDialog.confirm(
      context,
      title: access == LocationAccess.serviceOff
          ? 'Turn on location'
          : 'Allow location',
      message: access == LocationAccess.serviceOff
          ? 'Location is off on this device.'
          : 'Location is blocked for UniEvent 360. Allow it in Settings.',
      confirmLabel: 'Open Settings',
      cancelLabel: 'Not now',
      icon: Icons.location_disabled_rounded,
    );
    if (open) await _p.openSettingsFor(access);
  }

  void _confirm() {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(_p.confirm());
  }

  void _onTileError() {
    if (!_tilesFailed && mounted) setState(() => _tilesFailed = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<MapPickerProvider>();
    final mq = MediaQuery.of(context);
    final inFrame = WebFrameScope.active(context);
    if (mq.size.width >= 900 || inFrame) return _wide(p, inFrame, mq);
    final keyboard = mq.viewInsets.bottom > 0;
    final top = mq.padding.top + AppSpacing.sm;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(child: _mapView(p)),
          IgnorePointer(
            child: Center(child: _CenterPin(lifted: p.moving)),
          ),
          Positioned(
            top: top,
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            child: _searchArea(p, inFrame, mq),
          ),
          if (_tilesFailed && !keyboard)
            Positioned(
              top: top + 64,
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              child: Center(child: _offlineChip()),
            ),
          if (!keyboard) ...[
            Positioned(
              right: AppSpacing.lg,
              bottom: _cardSpace(mq),
              child: _sideButtons(p, false),
            ),
            Positioned(
              left: AppSpacing.sm,
              bottom: _cardSpace(mq) + AppSpacing.xs,
              child: MapAttributionPill(style: p.style),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _bottomCard(p, false, mq),
            ),
          ],
        ],
      ),
    );
  }

  /// Web / wide: search + selected place on the left, map card right.
  Widget _wide(MapPickerProvider p, bool inFrame, MediaQueryData mq) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 400,
              child: ListView(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                children: [
                  _searchArea(p, inFrame, mq),
                  const SizedBox(height: AppSpacing.lg),
                  _bottomCard(p, true, mq),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xxl),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  boxShadow: cleanShadow(context),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  child: Stack(
                    children: [
                      Positioned.fill(child: _mapView(p)),
                      IgnorePointer(
                        child: Center(child: _CenterPin(lifted: p.moving)),
                      ),
                      if (_tilesFailed)
                        Positioned(
                          top: AppSpacing.lg,
                          left: AppSpacing.lg,
                          right: AppSpacing.lg,
                          child: Center(child: _offlineChip()),
                        ),
                      Positioned(
                        right: AppSpacing.lg,
                        bottom: AppSpacing.lg,
                        child: _sideButtons(p, true),
                      ),
                      Positioned(
                        left: AppSpacing.md,
                        bottom: AppSpacing.md,
                        child: MapAttributionPill(style: p.style),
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
  }

  Widget _offlineChip() => MapOfflineChip(
    onRetry: () {
      setState(() => _tilesFailed = false);
      _reset.add(null);
    },
  );

  /// Height kept free above the phone bottom card.
  double _cardSpace(MediaQueryData mq) => 284 + mq.padding.bottom;

  Widget _mapView(MapPickerProvider p) => FlutterMap(
    mapController: _map,
    options: MapOptions(
      initialCenter: widget.start,
      initialZoom: MapDefaults.pickerZoom,
      minZoom: MapDefaults.minZoom,
      maxZoom: MapDefaults.maxZoom,
      backgroundColor: context.palette.surfaceVariant,
      interactionOptions: const InteractionOptions(
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
      onPositionChanged: (camera, _) {
        _p.onMove(camera.center);
        final show = camera.zoom >= _poiZoom;
        if (show != _showPois) setState(() => _showPois = show);
      },
      onTap: (_, point) {
        context.unfocus();
        _flyTo(point);
      },
    ),
    children: [
      AppMapTiles(style: p.style, onError: _onTileError, reset: _reset.stream),
      if (_showPois)
        MarkerLayer(
          markers: [
            for (final (i, place) in p.nearby.indexed)
              Marker(
                key: ValueKey('${place.name}${place.point}'),
                point: place.point,
                width: PoiMarker.width,
                height: PoiMarker.height,
                child: PoiMarker(
                  place: place,
                  index: i,
                  selected: place.name == p.name,
                  onTap: () => _select(place),
                ),
              ),
          ],
        ),
    ],
  );

  Widget _searchArea(MapPickerProvider p, bool inFrame, MediaQueryData mq) {
    final palette = context.palette;
    final showResults =
        p.query.trim().length >= GeocodingService.minQueryLength;
    final showSuggestions = !showResults && _focused && p.query.isEmpty;
    // Room for results above the keyboard.
    final maxList = (mq.size.height - mq.viewInsets.bottom - 200).clamp(
      120.0,
      320.0,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (!inFrame) ...[
              MapRoundButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                size: 48,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: AppRadius.brPill,
                  boxShadow: AppShadows.elevated(Theme.of(context).brightness),
                ),
                child: Focus(
                  onFocusChange: (f) => setState(() => _focused = f),
                  child: AppSearchBar(
                    controller: _search,
                    hint: 'Search a place, shop or coordinates',
                    debounce: const Duration(milliseconds: 500),
                    onChanged: p.search,
                  ),
                ),
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          alignment: Alignment.topCenter,
          child: !showResults && !showSuggestions
              ? const SizedBox(width: double.infinity)
              // Taps inside the list don't close the keyboard first.
              : TextFieldTapRegion(
                  child: Container(
                    margin: const EdgeInsets.only(top: AppSpacing.sm),
                    constraints: BoxConstraints(maxHeight: maxList),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      boxShadow: AppShadows.elevated(
                        Theme.of(context).brightness,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      type: MaterialType.transparency,
                      child: showResults
                          ? _results(p)
                          : PlaceSuggestions(
                              recent: p.recent,
                              onTap: _select,
                              onClearRecent: p.clearRecent,
                            ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _results(MapPickerProvider p) {
    final palette = context.palette;
    Widget note(IconData icon, String text) => Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Icon(icon, size: 20, color: palette.textSecondary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.body.copyWith(color: palette.textSecondary),
            ),
          ),
        ],
      ),
    );
    if (p.searching && p.results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: LinearProgressIndicator(),
      );
    }
    final error = p.searchError;
    if (error != null) return note(Icons.cloud_off_rounded, error);
    if (p.results.isEmpty) {
      return note(
        Icons.search_off_rounded,
        'Not on the map yet. Move the map and drop the pin on the exact '
        'spot, then type the venue name yourself.',
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      itemCount: p.results.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, indent: 68, color: palette.border),
      itemBuilder: (context, i) {
        final r = p.results[i];
        return PlaceTile(
          place: r,
          query: p.query,
          distanceKm: GeoMath.haversineKm(p.center, r.point),
          onTap: () => _select(r),
        ).staggered(i);
      },
    );
  }

  Widget _sideButtons(MapPickerProvider p, bool wide) {
    final street = p.style == MapStyle.street;
    final layers = street ? Icons.satellite_alt_rounded : Icons.map_rounded;
    final layersTip = street ? 'Satellite view' : 'Map view';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (wide)
          MapControlGroup(
            controls: [
              MapControl(
                icon: Icons.add_rounded,
                tooltip: 'Zoom in',
                onPressed: () => _mover.zoomBy(1),
              ),
              MapControl(
                icon: Icons.remove_rounded,
                tooltip: 'Zoom out',
                onPressed: () => _mover.zoomBy(-1),
              ),
              MapControl(
                icon: layers,
                tooltip: layersTip,
                onPressed: p.toggleStyle,
              ),
            ],
          )
        else
          MapRoundButton(
            icon: layers,
            tooltip: layersTip,
            size: 44,
            onPressed: p.toggleStyle,
          ),
        const SizedBox(height: AppSpacing.md),
        MapRoundButton(
          icon: Icons.my_location_rounded,
          tooltip: 'My location',
          busy: _locating,
          onPressed: _myLocation,
        ),
      ],
    );
  }

  /// Place name (bold) + address, or the address alone.
  Widget _placeText(MapPickerProvider p, bool busy, String? address) {
    final palette = context.palette;
    final name = p.name;
    final key = ValueKey('$busy$name$address');
    if (busy) {
      return Text(
        'Finding address…',
        key: key,
        style: AppTextStyles.bodyMedium.copyWith(color: palette.textSecondary),
      );
    }
    final line = Text(
      address ?? 'Unnamed place',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: name.isEmpty
          ? AppTextStyles.bodyMedium.copyWith(color: palette.textPrimary)
          : AppTextStyles.caption.copyWith(color: palette.textSecondary),
    );
    if (name.isEmpty || name == address) {
      return KeyedSubtree(key: key, child: line);
    }
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.title.copyWith(color: palette.textPrimary),
        ),
        line,
      ],
    );
  }

  Widget _bottomCard(MapPickerProvider p, bool wide, MediaQueryData mq) {
    final palette = context.palette;
    final address = p.address;
    final busy = p.resolving || p.moving;
    final card = Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        wide ? AppSpacing.xl : AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.xl + (wide ? 0 : mq.padding.bottom),
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: wide
            ? CleanCard.radius
            : const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        border: context.isDark ? Border.all(color: palette.border) : null,
        boxShadow: wide
            ? cleanShadow(context)
            : const [
                BoxShadow(
                  color: Color(0x1F1E1B4B),
                  blurRadius: 24,
                  offset: Offset(0, -6),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!wide)
            Center(
              child: Container(
                width: 40,
                height: 5,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          Text(
            'SELECTED LOCATION',
            style: AppTextStyles.micro.copyWith(color: palette.textHint),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.place_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.fast),
                  alignment: Alignment.topLeft,
                  child: AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.fast),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topLeft,
                      children: [...previous, ?current],
                    ),
                    child: _placeText(p, busy, address),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SoftPill(
            label: GeoParse.format(p.center),
            icon: Icons.gps_fixed_rounded,
            color: palette.textSecondary,
            background: palette.surfaceVariant,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'NEARBY PLACES · TAP TO USE',
            style: AppTextStyles.micro.copyWith(color: palette.textHint),
          ),
          const SizedBox(height: AppSpacing.sm),
          NearbyStrip(
            places: p.nearby,
            loading: p.loadingNearby,
            selectedName: p.name,
            onTap: _select,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Confirm location',
            icon: Icons.check_rounded,
            onPressed: p.moving ? null : _confirm,
          ),
        ],
      ),
    );
    if (_reduced) return card;
    return card
        .animate()
        .slideY(
          begin: wide ? 0.1 : 0.4,
          end: 0,
          duration: AppMotion.slow,
          curve: AppMotion.enter,
        )
        .fadeIn(duration: AppMotion.normal);
  }
}

/// Fixed center pin: lifts while the map moves, drops when it stops.
class _CenterPin extends StatelessWidget {
  const _CenterPin({required this.lifted});

  final bool lifted;
  static const double _size = 46;

  @override
  Widget build(BuildContext context) {
    final d = AppMotion.of(context, const Duration(milliseconds: 220));
    return SizedBox(
      width: _size,
      height: _size * 1.25 * 2, // tip on the exact center
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: _size * 1.25 - 4,
            child: AnimatedContainer(
              duration: d,
              width: lifted ? 10 : 18,
              height: lifted ? 4 : 7,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: lifted ? 0.18 : 0.32),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          AnimatedSlide(
            duration: d,
            curve: lifted ? Curves.easeOut : Curves.bounceOut,
            offset: Offset(0, lifted ? -0.22 : 0),
            child: const MapPinHead(size: _size),
          ),
        ],
      ),
    );
  }
}
