import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_details_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_details_provider.dart';
import '../logic/event_details_logic.dart';
import '../widgets/details_widgets.dart';

/// M06 — full-screen gallery (`/event/:id/gallery?index=`): swipe,
/// pinch / double-tap zoom, thumbnails, share. Web: arrows + ← → Esc.
class GalleryViewerScreen extends StatelessWidget {
  const GalleryViewerScreen({
    super.key,
    required this.eventId,
    this.initial,
    this.index = 0,
  });

  final String eventId;
  final EventModel? initial;
  final int index;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => EventDetailsProvider(
        eventId: eventId,
        auth: c.read<AuthProvider>(),
        repository: c.read<EventDetailsRepository?>(),
        initial: initial,
        extras: false,
      )..start(),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: _GalleryGate(index: index),
      ),
    );
  }
}

class _GalleryGate extends StatelessWidget {
  const _GalleryGate({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventDetailsProvider>();
    final e = p.event;
    if (e != null && e.galleryUrls.isNotEmpty) {
      return _Viewer(
        eventId: e.id,
        urls: e.galleryUrls,
        initial: EventDetailsLogic.galleryIndex('$index', e.galleryUrls.length),
      );
    }
    final white = AppTextStyles.body.copyWith(color: Colors.white70);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: p.loading
            ? const CircularProgressIndicator(color: Colors.white)
            : Text(
                p.error?.message ?? 'No photos to show',
                style: white,
                textAlign: TextAlign.center,
              ),
      ),
    );
  }
}

class _Viewer extends StatefulWidget {
  const _Viewer({
    required this.eventId,
    required this.urls,
    required this.initial,
  });

  final String eventId;
  final List<String> urls;
  final int initial;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  static const double _thumb = 64;
  static const double _gap = 8;

  late final PageController _page = PageController(initialPage: widget.initial);
  final ScrollController _strip = ScrollController();
  final GlobalKey _shareKey = GlobalKey();
  late int _index = widget.initial;
  bool _zoomed = false;
  bool _chrome = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _center(jump: true));
  }

  @override
  void dispose() {
    _page.dispose();
    _strip.dispose();
    super.dispose();
  }

  /// Keeps the selected thumbnail in the middle of the strip.
  void _center({bool jump = false}) {
    if (!_strip.hasClients) return;
    final pos = _strip.position;
    final target =
        (_index * (_thumb + _gap) - (pos.viewportDimension - _thumb) / 2).clamp(
          0.0,
          pos.maxScrollExtent,
        );
    if (jump) {
      _strip.jumpTo(target);
    } else {
      _strip.animateTo(
        target,
        duration: AppMotion.of(context, AppMotion.normal),
        curve: AppMotion.enter,
      );
    }
  }

  void _go(int i) {
    if (i < 0 || i >= widget.urls.length) return;
    _page.animateToPage(
      i,
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
    );
  }

  Future<void> _share() async {
    final url = widget.urls[_index];
    if (!kIsWeb) {
      final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
      try {
        await SharePlus.instance.share(
          ShareParams(
            uri: Uri.parse(url),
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
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      context.showToast('Image link copied', type: ToastType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.urls.length;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final hint = kIsWeb ? 'Double-click or scroll to zoom' : 'Pinch to zoom';
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _go(_index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _go(_index + 1),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              PageView.builder(
                controller: _page,
                physics: _zoomed
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                itemCount: count,
                onPageChanged: (i) {
                  setState(() {
                    _index = i;
                    _zoomed = false;
                  });
                  _center();
                },
                itemBuilder: (context, i) => _ZoomImage(
                  url: widget.urls[i],
                  heroTag: galleryHeroTag(widget.eventId, i),
                  onZoom: (z) {
                    if (z != _zoomed) setState(() => _zoomed = z);
                  },
                  onTap: () => setState(() => _chrome = !_chrome),
                ),
              ),
              _fade(
                Align(alignment: Alignment.topCenter, child: _topBar(count)),
              ),
              if (wide && count > 1) ...[
                _fade(
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _arrow(
                      Icons.chevron_left_rounded,
                      'Previous',
                      _index > 0 ? () => _go(_index - 1) : null,
                    ),
                  ),
                ),
                _fade(
                  Align(
                    alignment: Alignment.centerRight,
                    child: _arrow(
                      Icons.chevron_right_rounded,
                      'Next',
                      _index < count - 1 ? () => _go(_index + 1) : null,
                    ),
                  ),
                ),
              ],
              _fade(
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Hint(text: hint),
                        AppSpacing.v16,
                        if (count > 1) _thumbs(count),
                        AppSpacing.v12,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fade(Widget child) => IgnorePointer(
    ignoring: !_chrome,
    child: AnimatedOpacity(
      duration: AppMotion.of(context, AppMotion.normal),
      opacity: _chrome ? 1 : 0,
      child: child,
    ),
  );

  Widget _topBar(int count) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x99000000), Color(0x00000000)],
      ),
    ),
    child: SafeArea(
      bottom: false,
      child: SizedBox(
        height: kToolbarHeight,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.fast),
                child: Text(
                  '${_index + 1} of $count',
                  key: ValueKey(_index),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMedium.copyWith(color: Colors.white),
                ),
              ),
            ),
            IconButton(
              key: _shareKey,
              tooltip: 'Share image',
              onPressed: _share,
              icon: const Icon(Icons.share_outlined, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _arrow(IconData icon, String tip, VoidCallback? onTap) => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Material(
      color: Colors.white.withValues(alpha: onTap == null ? 0.05 : 0.15),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tip,
        iconSize: 32,
        onPressed: onTap,
        icon: Icon(icon, color: onTap == null ? Colors.white24 : Colors.white),
      ),
    ),
  );

  Widget _thumbs(int count) => SizedBox(
    height: _thumb,
    child: Center(
      child: ListView.separated(
        controller: _strip,
        shrinkWrap: true,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, i) {
          final on = i == _index;
          return Semantics(
            button: true,
            selected: on,
            label: 'Photo ${i + 1}',
            child: GestureDetector(
              onTap: () => _go(i),
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.normal),
                curve: AppMotion.enter,
                width: _thumb,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: AppRadius.brSm,
                  border: Border.all(
                    color: on ? AppColors.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: AnimatedOpacity(
                  duration: AppMotion.of(context, AppMotion.normal),
                  opacity: on ? 1 : 0.55,
                  child: AppNetworkImage(
                    url: widget.urls[i],
                    borderRadius: BorderRadius.circular(6),
                    memCacheWidth: 200,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// One page: pinch / scroll zoom + double-tap to zoom in / out.
class _ZoomImage extends StatefulWidget {
  const _ZoomImage({
    required this.url,
    required this.heroTag,
    required this.onZoom,
    required this.onTap,
  });

  final String url;
  final String heroTag;
  final ValueChanged<bool> onZoom;
  final VoidCallback onTap;

  @override
  State<_ZoomImage> createState() => _ZoomImageState();
}

class _ZoomImageState extends State<_ZoomImage>
    with SingleTickerProviderStateMixin {
  final TransformationController _t = TransformationController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: AppMotion.normal,
  );
  Animation<Matrix4>? _tween;
  Offset _tapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final m = _tween?.value;
      if (m != null) _t.value = m;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _t.dispose();
    super.dispose();
  }

  bool get _isZoomed => _t.value.getMaxScaleOnAxis() > 1.01;

  void _doubleTap() {
    const scale = 2.5;
    final end = _isZoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(
              -_tapAt.dx * (scale - 1),
              -_tapAt.dy * (scale - 1),
              0,
              1,
            )
            ..scaleByDouble(scale, scale, 1, 1));
    _tween = Matrix4Tween(
      begin: _t.value,
      end: end,
    ).animate(CurvedAnimation(parent: _anim, curve: AppMotion.emphasized));
    _anim.forward(from: 0);
    widget.onZoom(!_isZoomed);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (d) => _tapAt = d.localPosition,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _t,
        maxScale: 4,
        onInteractionEnd: (_) => widget.onZoom(_isZoomed),
        child: Center(
          child: Hero(
            tag: widget.heroTag,
            child: AppNetworkImage(url: widget.url, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

/// "Pinch to zoom" hint that fades away after a moment.
class _Hint extends StatelessWidget {
  const _Hint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final hint = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.pinch_outlined, color: Colors.white, size: 32),
        AppSpacing.v4,
        Text(text, style: AppTextStyles.caption.copyWith(color: Colors.white)),
      ],
    );
    if (AppMotion.reduced(context)) return hint;
    return hint
        .animate()
        .fadeIn(duration: 400.ms)
        .moveY(begin: 8, end: 0, duration: 400.ms)
        .then(delay: 2200.ms)
        .fadeOut(duration: 500.ms);
  }
}
