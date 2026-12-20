import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_details_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/discovery_provider.dart';
import '../../../providers/event_details_provider.dart';
import '../../discovery/widgets/discovery_widgets.dart';
import '../../shell/web_page.dart';
import '../logic/event_details_logic.dart';
import '../widgets/details_widgets.dart';

/// M06 — Speaker Detail (`/event/:id/speaker/:sid`): gradient header with
/// photo, About, Talk Topic, social links and other events by the same
/// speaker (from the cached discovery list — no extra reads).
class SpeakerDetailScreen extends StatelessWidget {
  const SpeakerDetailScreen({
    super.key,
    required this.eventId,
    required this.speakerId,
    this.initial,
  });

  final String eventId;
  final String speakerId;
  final EventModel? initial;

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
      child: _SpeakerView(speakerId: speakerId),
    );
  }
}

class _SpeakerView extends StatefulWidget {
  const _SpeakerView({required this.speakerId});
  final String speakerId;

  @override
  State<_SpeakerView> createState() => _SpeakerViewState();
}

class _SpeakerViewState extends State<_SpeakerView> {
  final GlobalKey _shareKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    context.read<DiscoveryProvider?>()?.start();
  }

  /// By id, else by position (old data without ids).
  int _indexOf(EventModel e) {
    final byId = e.speakers.indexWhere((s) => s.id == widget.speakerId);
    if (byId >= 0) return byId;
    final i = int.tryParse(widget.speakerId);
    return i != null && i >= 0 && i < e.speakers.length ? i : -1;
  }

  Future<void> _launch(String url) async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!ok && mounted) {
      context.showToast('Could not open the link', type: ToastType.error);
    }
  }

  Future<void> _share(EventModel e, SpeakerModel s) async {
    final text =
        '${s.name} is speaking at ${e.title} — '
        '${Formatters.dateWithDay(e.startAt)} on UniEvent 360';
    if (!kIsWeb) {
      final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
      try {
        await SharePlus.instance.share(
          ShareParams(
            text: text,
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
    if (mounted) context.showToast('Copied', type: ToastType.success);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventDetailsProvider>();
    final e = p.event;
    final i = e == null ? -1 : _indexOf(e);
    if (e == null || i < 0) {
      return Scaffold(
        appBar: const AppAppBar(title: 'Speaker'),
        body: p.loading
            ? const AppLoader()
            : p.error != null
            ? ErrorState(message: p.error!.message, onRetry: p.retry)
            : const EmptyState(
                icon: Icons.person_off_outlined,
                title: 'Speaker not found',
                message: 'This speaker is no longer listed for the event.',
              ),
      );
    }
    final s = e.speakers[i];
    final others = EventDetailsLogic.otherEventsBy(
      s.name,
      context.watch<DiscoveryProvider?>()?.events ?? const [],
      excludeId: e.id,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final header = _Header(
          event: e,
          speaker: s,
          heroTag: speakerHeroTag(e.id, speakerRouteId(e, i)),
          compact: wide,
          shareKey: wide ? null : _shareKey,
          onShare: () => _share(e, s),
        );
        final body = _body(e, s, others, wide);
        if (!wide) {
          return Scaffold(
            body: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  header,
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var k = 0; k < body.length; k++) ...[
                          if (k > 0) AppSpacing.v12,
                          body[k].staggered(k),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Scaffold(
          appBar: AppAppBar(
            title: s.name,
            actions: [
              CleanIconButton(
                key: _shareKey,
                icon: Icons.ios_share_rounded,
                tooltip: 'Share',
                onPressed: () => _share(e, s),
              ),
            ],
          ),
          body: WebPage(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 360, child: header.fadeInUp()),
                  const SizedBox(width: 32),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var k = 0; k < body.length; k++) ...[
                          if (k > 0) AppSpacing.v16,
                          body[k].staggered(k + 1),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _body(
    EventModel e,
    SpeakerModel s,
    List<EventModel> others,
    bool wide,
  ) {
    final p = context.palette;
    final links = [
      if (s.linkedin case final u?) _Social.linkedin(u),
      if (s.twitter case final u?) _Social.x(u),
      if (s.website case final u?) _Social.web(u),
    ];
    return [
      if (s.bio.trim().isNotEmpty)
        DetailsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DetailsSectionTitle(title: 'About'),
              Text(
                s.bio.trim(),
                style: AppTextStyles.body.copyWith(
                  color: p.textSecondary,
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),
      DetailsCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: p.primarySoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mic_none_rounded,
                color: AppColors.primary,
              ),
            ),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Talk Topic',
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ),
                  AppSpacing.v8,
                  Text(
                    s.topic.trim().isEmpty ? e.title : s.topic.trim(),
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  AppSpacing.v4,
                  Text(
                    'At ${e.title} · ${Formatters.dateWithDay(e.startAt)}, '
                    '${Formatters.time(e.startAt)}',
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
      if (links.isNotEmpty && !wide)
        DetailsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DetailsSectionTitle(title: 'Social Links'),
              _SocialRow(links: links, onTap: _launch),
            ],
          ),
        ),
      if (wide && links.isNotEmpty)
        DetailsCard(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Social Links',
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
              ),
              _SocialRow(links: links, onTap: _launch),
            ],
          ),
        ),
      if (others.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailsSectionTitle(
              title: 'Other Events',
              onViewAll: () => context.push(
                '${RouteNames.search}?q=${Uri.encodeQueryComponent(s.name)}',
              ),
            ),
            if (wide)
              LayoutBuilder(
                builder: (context, c) {
                  final cols = math.max(1, (c.maxWidth / 240).floor());
                  final w = (c.maxWidth - AppSpacing.sm * (cols - 1)) / cols;
                  return Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (var k = 0; k < others.length; k++)
                        SizedBox(
                          width: w,
                          child: _OtherEventCard(event: others[k]).staggered(k),
                        ),
                    ],
                  );
                },
              )
            else
              SizedBox(
                height:
                    112 *
                    MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: others.length,
                  separatorBuilder: (_, _) => AppSpacing.h8,
                  itemBuilder: (_, k) => SizedBox(
                    width: 220,
                    child: _OtherEventCard(event: others[k]),
                  ).staggered(k, axis: Axis.horizontal),
                ),
              ),
          ],
        ),
    ];
  }
}

// ───────────────────────── Header ─────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.event,
    required this.speaker,
    required this.heroTag,
    required this.compact,
    required this.shareKey,
    required this.onShare,
  });

  final EventModel event;
  final SpeakerModel speaker;
  final String heroTag;

  /// Web: a card (no back / share row — the top bar has them).
  final bool compact;
  final GlobalKey? shareKey;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final s = speaker;
    final chips = EventDetailsLogic.speakerChips(s);
    final size = compact ? 140.0 : 160.0;
    final photo = Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Hero(
        tag: heroTag,
        child: ClipOval(
          child: s.photoUrl.isEmpty
              ? ColoredBox(
                  color: AppColors.primaryLight,
                  child: Center(
                    child: AppAvatar(name: s.name, size: size * 0.7),
                  ),
                )
              : AppNetworkImage(url: s.photoUrl, memCacheWidth: 500),
        ),
      ),
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        photo,
        AppSpacing.v16,
        Text(
          s.name,
          textAlign: TextAlign.center,
          style: AppTextStyles.h1.copyWith(color: Colors.white),
        ),
        if (chips.isNotEmpty) ...[
          AppSpacing.v4,
          Text(
            chips.join(', '),
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          AppSpacing.v12,
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final c in chips)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.brPill,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    c,
                    style: AppTextStyles.caption.copyWith(color: Colors.white),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
    return ClipRRect(
      borderRadius: compact
          ? AppRadius.brXl
          : const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: CustomPaint(
          painter: _NetworkPainter(),
          child: SafeArea(
            bottom: false,
            top: !compact,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page,
                compact ? AppSpacing.xxl : AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.xxl,
              ),
              child: Column(
                children: [
                  if (!compact)
                    Row(
                      children: [
                        _GlassButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const Spacer(),
                        _GlassButton(
                          key: shareKey,
                          icon: Icons.ios_share_rounded,
                          tooltip: 'Share',
                          onPressed: onShare,
                        ),
                      ],
                    ),
                  content,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// White-on-glass round button for the gradient header.
class _GlassButton extends StatelessWidget {
  const _GlassButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: 0.18),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox.square(
          dimension: 46,
          child: Icon(icon, size: 21, color: Colors.white),
        ),
      ),
    ),
  );
}

/// Faint "network" dots and lines on the header gradient.
class _NetworkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final points = [
      for (var i = 0; i < 18; i++)
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
    ];
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.18);
    for (var i = 0; i < points.length; i++) {
      for (var j = i + 1; j < points.length; j++) {
        if ((points[i] - points[j]).distance < size.shortestSide * 0.45) {
          canvas.drawLine(points[i], points[j], line);
        }
      }
      canvas.drawCircle(points[i], 2.5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ───────────────────────── Social ─────────────────────────

class _Social {
  const _Social(this.label, this.url, this.color, {this.icon, this.text});

  factory _Social.linkedin(String url) =>
      _Social('LinkedIn', url, AppColors.info, text: 'in');
  factory _Social.x(String url) =>
      _Social('X (Twitter)', url, AppColors.lightTextPrimary, text: '𝕏');
  factory _Social.web(String url) =>
      _Social('Website', url, AppColors.primary, icon: Icons.language_rounded);

  final String label;
  final String url;
  final Color color;
  final IconData? icon;
  final String? text;
}

class _SocialRow extends StatelessWidget {
  const _SocialRow({required this.links, required this.onTap});
  final List<_Social> links;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.md,
      children: [
        for (var i = 0; i < links.length; i++)
          Tooltip(
            message: links[i].label,
            child: AppPressable(
              onTap: () => onTap(links[i].url),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: links[i].color,
                  borderRadius: AppRadius.brMd,
                ),
                alignment: Alignment.center,
                child: links[i].icon != null
                    ? Icon(links[i].icon, color: Colors.white)
                    : Text(
                        links[i].text ?? '',
                        style: AppTextStyles.title.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ).staggered(i, axis: Axis.horizontal),
          ),
      ],
    );
  }
}

// ───────────────────────── Other events ─────────────────────────

class _OtherEventCard extends StatelessWidget {
  const _OtherEventCard({required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final rating = EventDetailsLogic.rating(e);
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => openEvent(context, e),
      child: Row(
        children: [
          Container(
            width: 56,
            margin: const EdgeInsets.all(AppSpacing.sm),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: AppRadius.brSm,
              border: const Border(
                top: BorderSide(color: AppColors.primary, width: 3),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  Formatters.monthShort(e.startAt),
                  style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                ),
                Text(
                  Formatters.dayNumber(e.startAt),
                  style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                0,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    e.title,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  AppSpacing.v4,
                  Text(
                    e.venueName,
                    style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (rating != null) ...[
                    AppSpacing.v4,
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          rating.$1,
                          style: AppTextStyles.micro.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
