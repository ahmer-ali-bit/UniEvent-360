import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/upcoming_trip.dart';
import '../../../data/models/venue_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/venue_repository.dart';
import '../../../data/services/location_service.dart';
import '../../../data/services/map_launcher.dart';
import '../../../data/services/nav_assist.dart';
import '../../../data/services/route_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/leave_now_provider.dart';
import '../../../providers/venue_map_provider.dart';
import '../logic/map_logic.dart';
import '../logic/route_logic.dart';
import '../widgets/app_map.dart';
import '../widgets/leave_now_banner.dart';
import '../widgets/route_widgets.dart';
import '../widgets/venue_info_panel.dart';

/// Screen #13 — Venue Map (`/venue-map/:venueId?eventId=`).
/// Phone: full map + draggable venue sheet. Web: map + side panel.
/// Route line for Car / Cycle / Walk + live turn-by-turn navigation.
class VenueMapScreen extends StatelessWidget {
  const VenueMapScreen({super.key, required this.venueId, this.eventId});

  final String venueId;

  /// Event of the user's ticket (for the Leave Now banner).
  final String? eventId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => VenueMapProvider(
        venueId: venueId,
        repository: c.read<VenueRepository>(),
        routes: c.read<RouteService>(),
        prefs: c.read<SharedPreferences>(),
        assist: c.read<NavAssist?>(),
        source: venueId == RouteNames.eventPlace && eventId != null
            ? () => _eventPlace(c.read<EventRepository>(), eventId!)
            : null,
      ),
      child: _VenueMapView(eventId: eventId),
    );
  }
}

/// The organizer's own map pin as a venue (null = no pin).
Future<VenueModel?> _eventPlace(EventRepository repo, String eventId) async {
  final e = await repo.fetch(eventId);
  if (e == null || (e.venueLat == 0 && e.venueLng == 0)) return null;
  return VenueModel(
    id: '',
    name: e.venueName.isEmpty ? 'Event location' : e.venueName,
    address: e.venueAddress,
    lat: e.venueLat,
    lng: e.venueLng,
  );
}

class _VenueMapView extends StatefulWidget {
  const _VenueMapView({this.eventId});
  final String? eventId;

  @override
  State<_VenueMapView> createState() => _VenueMapViewState();
}

class _VenueMapViewState extends State<_VenueMapView>
    with SingleTickerProviderStateMixin {
  final MapController _map = MapController();
  late final AnimatedMapMover _mover;
  final StreamController<void> _reset = StreamController<void>.broadcast();
  final ValueNotifier<double> _sheet = ValueNotifier(0);
  final GlobalKey _shareKey = GlobalKey();
  late final AppLifecycleListener _life = AppLifecycleListener(
    onResume: _onResume,
  );

  bool _ready = false;
  bool _fittedBoth = false;
  RoutePlan? _fittedPlan;

  /// Navigation camera follows me until the user drags the map.
  bool _follow = true;
  LatLng? _followed;
  bool _celebrated = false;
  bool _tilesFailed = false;
  bool _bannerClosed = false;

  /// Map area hidden by overlays (top bar, sheet / nothing on web).
  EdgeInsets _clear = const EdgeInsets.all(48);

  VenueMapProvider get _p => context.read<VenueMapProvider>();

  @override
  void initState() {
    super.initState();
    _mover = AnimatedMapMover(controller: _map, vsync: this);
    _life;
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    _life.dispose();
    _mover.dispose();
    _map.dispose();
    _reset.close();
    _sheet.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _p.load();
    if (!mounted || _p.access != LocationAccess.serviceOff) return;
    final open = await AppDialog.confirm(
      context,
      title: 'Turn on location',
      message:
          'Location is off. Turn it on to see the distance and travel '
          'time to this venue.',
      confirmLabel: 'Open Settings',
      cancelLabel: 'Not now',
      icon: Icons.location_disabled_rounded,
    );
    if (open) await _p.openSettingsFor(LocationAccess.serviceOff);
  }

  /// Back from Settings → try again quietly.
  void _onResume() {
    if (_p.venuePoint != null && _p.access != LocationAccess.granted) {
      unawaited(_p.locate());
    }
  }

  // ───────────────────────── Camera ─────────────────────────

  bool get _reduced => AppMotion.reduced(context);

  void _showVenue({bool instant = false}) {
    final v = _p.venuePoint;
    if (v == null || !_ready) return;
    _mover.fit([v], padding: _clear, instant: instant || _reduced);
  }

  Future<void> _recenter() async {
    HapticFeedback.selectionClick();
    if (_p.me == null) await _p.locate(request: true);
    if (!mounted) return;
    final me = _p.me;
    if (me == null) {
      _locationAction();
      return;
    }
    _mover.fit([me], padding: _clear, maxZoom: 17, instant: _reduced);
  }

  void _afterFrame(VoidCallback fn) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fn();
      });

  /// Navigating → follow me. Else a new route → show all of it, or the
  /// first fix → venue + me together (when in the same city).
  void _updateCamera(VenueMapProvider p) {
    if (!_ready) return;
    final v = p.venuePoint, me = p.me, plan = p.route;
    if (p.navigating) {
      if (!_follow || me == null || identical(me, _followed)) return;
      _followed = me;
      _afterFrame(
        () =>
            _mover.fit([me], padding: _clear, maxZoom: 17.5, instant: _reduced),
      );
      return;
    }
    if (plan != null && !identical(plan, _fittedPlan)) {
      _fittedPlan = plan;
      _fittedBoth = true;
      _afterFrame(
        () => _mover.fit(
          plan.points,
          padding: _clear,
          maxZoom: 17,
          instant: _reduced,
        ),
      );
      return;
    }
    if (_fittedBoth || v == null || me == null) return;
    _fittedBoth = true;
    if (GeoMath.haversineKm(v, me) > 50) return;
    _afterFrame(() => _mover.fit([v, me], padding: _clear, instant: _reduced));
  }

  void _onTileError() {
    if (!_tilesFailed && mounted) setState(() => _tilesFailed = true);
  }

  void _retryTiles() {
    setState(() => _tilesFailed = false);
    _reset.add(null);
  }

  // ───────────────────────── Navigation ─────────────────────────

  void _start() {
    HapticFeedback.mediumImpact();
    setState(() {
      _follow = true;
      _followed = null;
      _celebrated = false;
    });
    _p.startNavigation();
  }

  void _end() {
    HapticFeedback.selectionClick();
    _p.stopNavigation();
    setState(() => _fittedPlan = null);
  }

  void _followMe() {
    HapticFeedback.selectionClick();
    setState(() {
      _follow = true;
      _followed = null;
    });
  }

  void _onCamera(MapCamera _, bool hasGesture) {
    if (hasGesture && _follow && _p.navigating) {
      setState(() => _follow = false);
    }
  }

  void _onMode(TravelMode m) {
    HapticFeedback.selectionClick();
    _p.setMode(m);
  }

  void _showSteps() {
    final p = _p;
    AppBottomSheet.show<void>(
      context,
      title: 'Route steps',
      child: ChangeNotifierProvider.value(
        value: p,
        child: Consumer<VenueMapProvider>(
          builder: (_, p, _) => RouteStepsList(
            steps: p.route?.steps ?? const [],
            current: p.navigating ? p.progress?.stepIndex : null,
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _directions(LatLng to) async {
    HapticFeedback.lightImpact();
    final ok = await const MapLauncher().openDirections(to);
    if (!ok && mounted) {
      context.showToast(
        "Couldn't open maps on this device",
        type: ToastType.error,
      );
    }
  }

  Future<void> _call(String phone) async {
    final ok = await const MapLauncher().call(phone);
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: phone));
      if (mounted) context.showToast('Number copied: $phone');
    }
  }

  Future<void> _share(VenueModel v, LatLng point) async {
    final text = MapLinks.shareText(v.name, point, address: v.address);
    if (!kIsWeb) {
      final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
      try {
        await SharePlus.instance.share(
          ShareParams(
            text: text,
            subject: v.name,
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size,
          ),
        );
        return;
      } catch (_) {
        // falls through to copy
      }
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      context.showToast('Location link copied', type: ToastType.success);
    }
  }

  void _locationAction() {
    final a = _p.access;
    if (a == null || a == LocationAccess.denied) {
      unawaited(_p.locate(request: true));
    } else if (a != LocationAccess.granted) {
      unawaited(_p.openSettingsFor(a));
    }
  }

  void _back() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.maybePop();
      return;
    }
    final role = context.read<AuthProvider>().role;
    if (role != null) context.go(RouteNames.homeFor(role));
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = context.watch<VenueMapProvider>();
    final venue = p.venue;
    if (p.loading || venue == null) {
      return Scaffold(
        appBar: const AppAppBar(title: 'Venue map'),
        body: p.loading
            ? const AppLoader(message: 'Loading venue…')
            : p.error != null
            ? ErrorState(
                title: "Couldn't load the venue",
                message: ErrorMapper.map(p.error!).message,
                onRetry: _init,
              )
            : const EmptyState(
                icon: Icons.location_off_rounded,
                title: 'Venue not found',
                message: 'This venue may have been removed.',
              ),
      );
    }
    final point = p.venuePoint;
    if (point == null) return _addressOnly(p, venue);
    _updateCamera(p);
    if (p.arrived && !_celebrated) {
      _celebrated = true;
      HapticFeedback.heavyImpact();
    }
    final wide =
        MediaQuery.sizeOf(context).width >= 900 ||
        WebFrameScope.active(context);
    return PopScope(
      canPop: !p.navigating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _end();
      },
      child: wide
          ? _web(p, venue, point)
          : p.navigating
          ? _phoneNav(p, venue, point)
          : _phone(p, venue, point),
    );
  }

  UpcomingTrip? _trip(VenueMapProvider p) => context
      .watch<LeaveNowProvider?>()
      ?.tripFor(eventId: widget.eventId, venue: p.venuePoint);

  Widget? _banner(VenueMapProvider p) {
    final trip = _trip(p);
    if (trip == null || _bannerClosed || p.navigating) return null;
    final eta = p.driveEta;
    return LeaveNowBanner(
      key: ValueKey(trip.eventId),
      startAt: trip.startAt,
      travel: eta != null && eta <= LeaveNowLogic.maxTravel ? eta : null,
      onClose: () => setState(() => _bannerClosed = true),
    );
  }

  Widget _mapView(VenueMapProvider p, VenueModel venue, LatLng point) {
    final me = p.me, plan = p.route, nav = p.progress;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: point,
        initialZoom: MapDefaults.venueZoom,
        minZoom: MapDefaults.minZoom,
        maxZoom: MapDefaults.maxZoom,
        backgroundColor: context.palette.surfaceVariant,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onPositionChanged: _onCamera,
        onMapReady: () {
          _ready = true;
          _showVenue(instant: true);
          _updateCamera(p);
        },
      ),
      children: [
        AppMapTiles(
          style: p.style,
          onError: _onTileError,
          reset: _reset.stream,
        ),
        if (plan != null)
          RouteLayer(
            plan: plan,
            travelledM: p.navigating ? nav?.travelledM ?? 0 : null,
          ),
        MarkerLayer(
          markers: [
            if (me != null && p.navigating)
              Marker(
                point: me,
                width: NavArrow.size,
                height: NavArrow.size,
                child: NavArrow(bearing: nav?.bearing ?? 0),
              )
            else if (me != null)
              Marker(
                point: me,
                width: MyLocationDot.size,
                height: MyLocationDot.size,
                child: const MyLocationDot(),
              ),
            Marker(
              point: point,
              width: VenuePin.width,
              height: VenuePin.height,
              child: GestureDetector(
                onTap: _showVenue,
                child: VenuePin(label: venue.name),
              ),
            ),
          ],
        ),
      ],
    );
  }

  VenueInfoPanel _panel(
    VenueMapProvider p,
    VenueModel v,
    LatLng point, {
    required bool phoneSteps,
  }) {
    final phone = v.phone, plan = p.route;
    return VenueInfoPanel(
      venue: v,
      estimate: p.estimate,
      mode: p.mode,
      access: p.access,
      locating: p.locating,
      modeSelector: p.me == null
          ? null
          : TravelModeSelector(
              selected: p.mode,
              estimateFor: p.estimateFor,
              isRouting: p.isRouting,
              isAvailable: p.modeAvailable,
              onSelected: _onMode,
            ),
      onStart: p.canNavigate ? _start : null,
      onSteps: phoneSteps && plan != null ? _showSteps : null,
      showDetails: phoneSteps,
      onDirections: () => _directions(point),
      onCall: phone == null || phone.trim().isEmpty ? null : () => _call(phone),
      onLocationAction: _locationAction,
    );
  }

  Widget _rerouting() => const AppChip(
    label: 'Rerouting…',
    icon: Icons.alt_route_rounded,
    color: AppColors.warning,
    filled: true,
  ).fadeInUp();

  Widget _instruction(VenueMapProvider p) {
    final step = p.currentStep, nav = p.progress;
    if (step == null || nav == null) return const SizedBox.shrink();
    return NavInstructionCard(
      index: nav.stepIndex,
      step: step,
      toStepM: nav.toStepM,
      then: p.thenStep,
    );
  }

  Widget _summary(VenueMapProvider p, VenueModel venue, {required bool phone}) {
    final nav = p.progress, at = p.arrivalAt;
    if (p.arrived) return ArrivedCard(venueName: venue.name, onDone: _end);
    if (nav == null || at == null) return const SizedBox.shrink();
    return NavSummaryBar(
      remaining: nav.remaining,
      remainingM: nav.remainingM,
      arrivalAt: at,
      onEnd: _end,
      onSteps: phone ? _showSteps : null,
    );
  }

  /// DEBUG: simulators can't move → drive along the route.
  Widget? _simulateChip(VenueMapProvider p) {
    if (!kDebugMode || p.simulating || p.arrived) return null;
    return ActionChip(
      avatar: const Icon(Icons.play_arrow_rounded, size: 18),
      label: const Text('Simulate drive'),
      onPressed: p.debugSimulate,
    );
  }

  MapRoundButton _voiceButton(VenueMapProvider p) => MapRoundButton(
    icon: p.voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
    tooltip: p.voiceOn ? 'Mute voice (M)' : 'Unmute voice (M)',
    size: 44,
    onPressed: p.toggleVoice,
  );

  MapRoundButton _layerButton(VenueMapProvider p, {double size = 44}) =>
      MapRoundButton(
        icon: p.style == MapStyle.street
            ? Icons.satellite_alt_rounded
            : Icons.map_rounded,
        tooltip: p.style == MapStyle.street ? 'Satellite view' : 'Map view',
        size: size,
        onPressed: p.toggleStyle,
      );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(VenueMapProvider p, VenueModel venue, LatLng point) {
    final top = MediaQuery.paddingOf(context).top;
    final banner = _banner(p);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, c) {
          final h = c.maxHeight;
          final initial = (400 / h).clamp(0.34, 0.62);
          final minSize = (150 / h).clamp(0.14, initial);
          if (_sheet.value == 0) _sheet.value = initial * h;
          final topBar = top + AppSpacing.sm + 60;
          _clear = EdgeInsets.fromLTRB(80, topBar + 48, 80, initial * h + 64);
          return Stack(
            children: [
              Positioned.fill(child: _mapView(p, venue, point)),
              // Soft scrim so the status bar stays readable on imagery.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top + 40,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          context.palette.surface.withValues(alpha: 0.85),
                          context.palette.surface.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: top + AppSpacing.sm,
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                child: _topCard(venue, point),
              ),
              Positioned(
                top: topBar + AppSpacing.md,
                left: AppSpacing.lg,
                right: 76,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: MapAttributionPill(style: p.style),
                ),
              ),
              Positioned(
                top: topBar + AppSpacing.md,
                right: AppSpacing.lg,
                child: _layerButton(p),
              ),
              if (_tilesFailed)
                Positioned(
                  top: topBar + 64,
                  left: AppSpacing.lg,
                  right: AppSpacing.lg,
                  child: Center(child: MapOfflineChip(onRetry: _retryTiles)),
                ),
              ValueListenableBuilder<double>(
                valueListenable: _sheet,
                builder: (context, sheetPx, child) => Positioned(
                  left: 0,
                  right: 0,
                  bottom: sheetPx + AppSpacing.md,
                  child: IgnorePointer(
                    ignoring: sheetPx > h * 0.7,
                    child: AnimatedOpacity(
                      duration: AppMotion.fast,
                      opacity: sheetPx > h * 0.7 ? 0 : 1,
                      child: child,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.lg),
                      child: MapRoundButton(
                        icon: Icons.my_location_rounded,
                        tooltip: 'My location',
                        size: 60,
                        busy: p.locating,
                        onPressed: _recenter,
                      ),
                    ),
                    if (banner != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: Center(child: banner),
                      ),
                    ],
                  ],
                ),
              ),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  _sheet.value = n.extent * h;
                  return false;
                },
                child: DraggableScrollableSheet(
                  initialChildSize: initial,
                  minChildSize: minSize,
                  maxChildSize: 0.9,
                  snap: true,
                  snapSizes: [initial],
                  builder: (context, scroll) =>
                      _sheetBody(p, venue, point, scroll),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _topCard(VenueModel venue, LatLng point) {
    final p = context.palette;
    final card = Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(31),
        boxShadow: AppShadows.elevated(Theme.of(context).brightness),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final roomy = c.maxWidth >= 480;
          return Row(
            children: [
              CleanIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onPressed: _back,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      venue.name,
                      style: AppTextStyles.title.copyWith(color: p.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (venue.campus.isNotEmpty)
                      Text(
                        venue.campus,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              KeyedSubtree(
                key: _shareKey,
                child: roomy
                    ? PillButton(
                        label: 'Share location',
                        icon: Icons.ios_share_rounded,
                        style: PillButtonStyle.soft,
                        onPressed: () => _share(venue, point),
                      )
                    : CleanIconButton(
                        icon: Icons.ios_share_rounded,
                        tooltip: 'Share location',
                        onPressed: () => _share(venue, point),
                      ),
              ),
            ],
          );
        },
      ),
    );
    if (_reduced) return card;
    return card
        .animate()
        .fadeIn(duration: AppMotion.normal)
        .slideY(begin: -0.6, end: 0, curve: AppMotion.enter);
  }

  Widget _sheetBody(
    VenueMapProvider p,
    VenueModel venue,
    LatLng point,
    ScrollController scroll,
  ) {
    final palette = context.palette;
    final sheet = DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 24,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: _panel(p, venue, point, phoneSteps: true),
            ),
          ),
        ],
      ),
    );
    if (_reduced) return sheet;
    return sheet
        .animate()
        .slideY(
          begin: 0.35,
          end: 0,
          duration: AppMotion.slow,
          curve: AppMotion.enter,
        )
        .fadeIn(duration: AppMotion.normal);
  }

  Widget _phoneNav(VenueMapProvider p, VenueModel venue, LatLng point) {
    final pad = MediaQuery.paddingOf(context);
    final sim = _simulateChip(p);
    _clear = EdgeInsets.fromLTRB(64, pad.top + 220, 64, pad.bottom + 200);
    final card = _instruction(p);
    final bottom = _summary(p, venue, phone: true);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: _mapView(p, venue, point)),
          Positioned(
            top: pad.top + AppSpacing.sm,
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!p.arrived)
                  _reduced
                      ? card
                      : card
                            .animate()
                            .fadeIn(duration: AppMotion.normal)
                            .slideY(
                              begin: -0.5,
                              end: 0,
                              curve: AppMotion.enter,
                            ),
                if (p.rerouting) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _rerouting(),
                ],
                if (_tilesFailed) ...[
                  const SizedBox(height: AppSpacing.sm),
                  MapOfflineChip(onRetry: _retryTiles),
                ],
              ],
            ),
          ),
          Positioned(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            bottom: pad.bottom + AppSpacing.md,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ?sim,
                    const Spacer(),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _voiceButton(p),
                        const SizedBox(height: AppSpacing.sm),
                        _layerButton(p),
                        if (!_follow) ...[
                          const SizedBox(height: AppSpacing.sm),
                          MapRoundButton(
                            icon: Icons.navigation_rounded,
                            tooltip: 'Re-center',
                            size: 52,
                            onPressed: _followMe,
                          ).animate().scale(curve: AppMotion.bounce),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: a, child: child),
                  ),
                  child: KeyedSubtree(key: ValueKey(p.arrived), child: bottom),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Web / wide ─────────────────────────

  Widget _web(VenueMapProvider p, VenueModel venue, LatLng point) {
    final banner = _banner(p);
    _clear = const EdgeInsets.fromLTRB(96, 96, 120, 96);
    return Scaffold(
      appBar: AppAppBar(
        title: venue.name,
        subtitle: venue.campus.isEmpty ? null : venue.campus,
        actions: [
          TextButton.icon(
            key: _shareKey,
            onPressed: () => _share(venue, point),
            icon: const Icon(Icons.link_rounded, size: 18),
            label: const Text('Copy location link'),
          ),
        ],
      ),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyN): () {
            if (p.canNavigate) _start();
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (p.navigating) _end();
          },
          const SingleActivator(LogicalKeyboardKey.keyM): () {
            if (p.navigating) p.toggleVoice();
          },
          const SingleActivator(LogicalKeyboardKey.keyD): () =>
              _directions(point),
          const SingleActivator(LogicalKeyboardKey.keyR): _recenter,
          const SingleActivator(LogicalKeyboardKey.keyV): _showVenue,
          const SingleActivator(LogicalKeyboardKey.keyL): p.toggleStyle,
          const SingleActivator(LogicalKeyboardKey.equal): () =>
              _mover.zoomBy(1),
          const SingleActivator(LogicalKeyboardKey.numpadAdd): () =>
              _mover.zoomBy(1),
          const SingleActivator(LogicalKeyboardKey.minus): () =>
              _mover.zoomBy(-1),
          const SingleActivator(LogicalKeyboardKey.numpadSubtract): () =>
              _mover.zoomBy(-1),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, c) {
              final panelW = c.maxWidth >= 1100 ? 400.0 : 360.0;
              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xxl,
                  AppSpacing.xxl,
                  0,
                  0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                        child: _webMapCard(p, venue, point, banner),
                      ),
                    ),
                    SizedBox(
                      width: panelW + AppSpacing.xxl * 2,
                      child: AnimatedSwitcher(
                        duration: AppMotion.of(context, AppMotion.normal),
                        child: ListView(
                          key: ValueKey(p.navigating),
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.xxl,
                            0,
                            AppSpacing.xxl,
                            AppSpacing.xxl,
                          ),
                          children: [
                            for (final (i, w)
                                in (p.navigating
                                        ? _webNavPanel(p, venue)
                                        : _webPanel(p, venue, point))
                                    .indexed) ...[
                              if (i > 0) const SizedBox(height: AppSpacing.lg),
                              w.staggered(i),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Rounded map card with floating controls.
  Widget _webMapCard(
    VenueMapProvider p,
    VenueModel venue,
    LatLng point,
    Widget? banner,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: cleanShadow(context),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Stack(
          children: [
            Positioned.fill(child: _mapView(p, venue, point)),
            if (banner != null)
              Positioned(
                top: AppSpacing.lg,
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                child: Center(child: banner),
              ),
            if (p.rerouting)
              Positioned(
                top: AppSpacing.lg,
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                child: Center(child: _rerouting()),
              ),
            if (_tilesFailed)
              Positioned(
                top: 72,
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                child: Center(child: MapOfflineChip(onRetry: _retryTiles)),
              ),
            Positioned(
              right: AppSpacing.lg,
              bottom: AppSpacing.lg,
              child: _webControls(p),
            ),
            Positioned(
              left: AppSpacing.md,
              bottom: AppSpacing.md,
              child: MapAttributionPill(style: p.style),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(Widget child) =>
      CleanCard(padding: const EdgeInsets.all(AppSpacing.xl), child: child);

  Text _cardLabel(String text) => Text(
    text,
    style: AppTextStyles.micro.copyWith(color: context.palette.textHint),
  );

  List<Widget> _webPanel(VenueMapProvider p, VenueModel venue, LatLng point) {
    final plan = p.route;
    return [
      _card(_panel(p, venue, point, phoneSteps: false)),
      if (plan != null)
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cardLabel('ROUTE · ${plan.steps.length} STEPS'),
              const SizedBox(height: AppSpacing.sm),
              RouteStepsList(key: ObjectKey(plan), steps: plan.steps),
            ],
          ),
        ),
      _card(VenueAbout(venue: venue)),
      _card(const _ShortcutHints()),
    ];
  }

  List<Widget> _webNavPanel(VenueMapProvider p, VenueModel venue) {
    final plan = p.route;
    final sim = _simulateChip(p);
    return [
      if (!p.arrived) _instruction(p),
      _summary(p, venue, phone: false),
      if (sim != null) Align(alignment: Alignment.centerLeft, child: sim),
      if (plan != null && !p.arrived)
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cardLabel('STEPS'),
              const SizedBox(height: AppSpacing.sm),
              RouteStepsList(steps: plan.steps, current: p.progress?.stepIndex),
            ],
          ),
        ),
    ];
  }

  Widget _webControls(VenueMapProvider p) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (p.navigating) ...[
          _voiceButton(p),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (p.navigating && !_follow) ...[
          MapRoundButton(
            icon: Icons.navigation_rounded,
            tooltip: 'Re-center',
            size: 52,
            onPressed: _followMe,
          ).animate().scale(curve: AppMotion.bounce),
          const SizedBox(height: AppSpacing.md),
        ],
        MapControlGroup(
          controls: [
            MapControl(
              icon: Icons.add_rounded,
              tooltip: 'Zoom in (+)',
              onPressed: () => _mover.zoomBy(1),
            ),
            MapControl(
              icon: Icons.remove_rounded,
              tooltip: 'Zoom out (−)',
              onPressed: () => _mover.zoomBy(-1),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        MapControlGroup(
          controls: [
            MapControl(
              icon: p.style == MapStyle.street
                  ? Icons.satellite_alt_rounded
                  : Icons.map_rounded,
              tooltip: p.style == MapStyle.street
                  ? 'Satellite view'
                  : 'Map view',
              onPressed: p.toggleStyle,
            ),
            MapControl(
              icon: Icons.place_rounded,
              tooltip: 'Show venue (V)',
              onPressed: _showVenue,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        MapRoundButton(
          icon: Icons.my_location_rounded,
          tooltip: 'My location (R)',
          size: 52,
          busy: p.locating,
          onPressed: _recenter,
        ),
      ],
    );
  }

  // ───────────────────────── No coordinates ─────────────────────────

  Widget _addressOnly(VenueMapProvider p, VenueModel venue) {
    final phone = venue.phone;
    return Scaffold(
      appBar: AppAppBar(title: venue.name),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: AppSpacing.pageAll,
              children: [
                const InfoBanner(
                  message:
                      'The map location of this venue has not been added '
                      'yet. Use the address below.',
                  icon: Icons.map_outlined,
                ),
                const SizedBox(height: AppSpacing.xl),
                _card(
                  VenueInfoPanel(
                    venue: venue,
                    onDirections: null,
                    onCall: phone == null || phone.trim().isEmpty
                        ? null
                        : () => _call(phone),
                    onLocationAction: _locationAction,
                  ),
                ).fadeInUp(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Web: keyboard shortcut legend.
class _ShortcutHints extends StatelessWidget {
  const _ShortcutHints();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget key(String k, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: p.surfaceVariant,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: p.border),
          ),
          child: Text(
            k,
            style: AppTextStyles.micro.copyWith(color: p.textPrimary),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'KEYBOARD SHORTCUTS',
          style: AppTextStyles.micro.copyWith(color: p.textHint),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.sm,
          children: [
            key('N', 'Start'),
            key('Esc', 'End'),
            key('D', 'Maps app'),
            key('R', 'My location'),
            key('V', 'Venue'),
            key('L', 'Layers'),
            key('+ / −', 'Zoom'),
          ],
        ),
      ],
    );
  }
}
