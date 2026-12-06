import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/event_categories.dart';
import '../../../core/constants/interest_tags.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../logic/event_form_logic.dart';
import '../logic/refund_policy.dart';
import '../../../core/utils/responsive.dart';
import 'ticket_widgets.dart';

/// The event page students see (cover, info, about, gallery, speakers,
/// tickets, Q&A). Used by the organizer preview now and by M06 later.
/// Phone: one column. Wide: content + side info card.
class EventDetailsView extends StatelessWidget {
  const EventDetailsView({
    super.key,
    required this.event,
    this.top,
    this.aside,
    this.padding = const EdgeInsets.only(bottom: AppSpacing.xxl),
  });

  final EventModel event;

  /// Shown above the cover (e.g. the preview banner).
  final Widget? top;

  /// Extra panel (e.g. the admin's Validation Checks): after the FAQ on
  /// phones, top of the side column on wide screens.
  final Widget? aside;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900;
        return wide ? _wide(context) : _phone(context);
      },
    );
  }

  Widget _phone(BuildContext context) {
    final e = event;
    final sections = <Widget>[
      _Cover(event: e, height: 200, radius: 0),
      Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Headline(event: e),
            AppSpacing.v20,
            _About(text: e.description),
            if (e.galleryUrls.isNotEmpty) ...[
              AppSpacing.v20,
              _Gallery(urls: e.galleryUrls),
            ],
            if (e.speakers.isNotEmpty) ...[
              AppSpacing.v20,
              _Speakers(event: e, columns: 2),
            ],
            AppSpacing.v20,
            _Tickets(event: e),
            AppSpacing.v20,
            _Faq(event: e),
            if (aside != null) ...[AppSpacing.v20, aside!],
          ],
        ),
      ),
    ];
    return ListView(
      padding: padding,
      children: [
        if (top != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.md,
            ),
            child: top,
          ),
        for (var i = 0; i < sections.length; i++) sections[i].staggered(i),
      ],
    );
  }

  Widget _wide(BuildContext context) {
    final e = event;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (top != null) ...[top!, AppSpacing.v16],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Cover(event: e, height: 340, radius: AppRadius.lg),
                        AppSpacing.v24,
                        _Headline(event: e, showMeta: false),
                        AppSpacing.v24,
                        _About(text: e.description),
                        if (e.galleryUrls.isNotEmpty) ...[
                          AppSpacing.v24,
                          _Gallery(urls: e.galleryUrls),
                        ],
                        if (e.speakers.isNotEmpty) ...[
                          AppSpacing.v24,
                          _Speakers(event: e, columns: 3),
                        ],
                        AppSpacing.v24,
                        _Faq(event: e),
                      ],
                    ).fadeInUp(),
                  ),
                  AppSpacing.h24,
                  SizedBox(
                    width: 340,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (aside != null) ...[aside!, AppSpacing.v16],
                        AppCard(child: _Meta(event: e)),
                        AppSpacing.v16,
                        AppCard(child: _Tickets(event: e)),
                      ],
                    ).staggered(1),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({
    required this.event,
    required this.height,
    required this.radius,
  });

  final EventModel event;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final url = event.coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url.isEmpty)
              Container(
                decoration: const BoxDecoration(
                  gradient: AppColors.primaryGradient,
                ),
                child: Icon(
                  Icons.image_outlined,
                  size: 48,
                  color: p.surface.withValues(alpha: 0.7),
                ),
              )
            else
              GestureDetector(
                onTap: () => showGalleryViewer(context, [url], 0),
                child: Hero(
                  tag: 'cover-${event.id}',
                  child: AppNetworkImage(url: url, memCacheWidth: 1200),
                ),
              ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0x55000000)],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: AppMotion.of(context, AppMotion.slow));
  }
}

class _Headline extends StatelessWidget {
  const _Headline({required this.event, this.showMeta = true});

  final EventModel event;
  final bool showMeta;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cat = EventCategories.all
        .where((c) => c.id == e.category)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          e.title.trim().isEmpty ? 'Untitled event' : e.title,
          style: AppTextStyles.h2.copyWith(color: p.textPrimary),
        ),
        if (showMeta) ...[AppSpacing.v12, _Meta(event: e, dense: true)],
        AppSpacing.v12,
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (cat != null) AppChip(label: cat.label, color: cat.color),
            AppChip(
              label: EventFormLogic.levelLabel(e),
              color: AppColors.success,
            ),
            for (final t in e.interestTags)
              AppChip(
                label: InterestTags.labelOf(t),
                color: AppColors.roleSuperAdmin,
              ),
          ],
        ),
      ],
    );
  }
}

/// Date, time, venue and organizer rows.
class _Meta extends StatelessWidget {
  const _Meta({required this.event, this.dense = false});

  final EventModel event;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    Widget row(IconData icon, String title, String? sub) => Padding(
      padding: EdgeInsets.only(bottom: dense ? AppSpacing.sm : AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dense)
            Icon(icon, size: 18, color: p.textSecondary)
          else
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: p.primarySoft,
                borderRadius: AppRadius.brMd,
              ),
              child: Icon(icon, size: 20, color: AppColors.primary),
            ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: (dense ? AppTextStyles.body : AppTextStyles.bodyMedium)
                      .copyWith(color: p.textPrimary),
                ),
                if (sub != null && sub.isNotEmpty)
                  Text(
                    sub,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final time = Formatters.timeRange(e.startAt, e.endAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        row(
          Icons.calendar_today_outlined,
          dense
              ? '${Formatters.dateWithDay(e.startAt)}  ·  $time'
              : Formatters.dateWithDay(e.startAt),
          dense ? null : time,
        ),
        row(
          Icons.location_on_outlined,
          e.venueName.isEmpty ? 'Venue to be announced' : e.venueName,
          dense ? null : e.venueAddress,
        ),
        if (e.organizerName.isNotEmpty)
          row(
            Icons.person_outline_rounded,
            'By ${e.organizerName}',
            dense ? null : 'Organizer',
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: AppTextStyles.title.copyWith(color: context.palette.textPrimary),
    ),
  );
}

class _About extends StatefulWidget {
  const _About({required this.text});
  final String text;

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.body.copyWith(
      color: p.textSecondary,
      height: 1.5,
    );
    final text = widget.text.trim().isEmpty
        ? 'No description yet.'
        : widget.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SectionTitle('About This Event'),
        LayoutBuilder(
          builder: (context, c) {
            final tp = TextPainter(
              text: TextSpan(text: text, style: style),
              maxLines: 5,
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(maxWidth: c.maxWidth);
            final long = tp.didExceedMaxLines;
            tp.dispose();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.normal),
                  curve: AppMotion.emphasized,
                  alignment: Alignment.topCenter,
                  child: Text(
                    text,
                    style: style,
                    maxLines: _open ? null : 5,
                    overflow: _open ? null : TextOverflow.ellipsis,
                  ),
                ),
                if (long)
                  TextButton(
                    onPressed: () => setState(() => _open = !_open),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                    ),
                    child: Text(_open ? 'Show less' : 'Read more'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.urls});
  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    const shown = 4;
    final extra = urls.length - shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SectionTitle('Gallery'),
        Row(
          children: [
            for (var i = 0; i < shown; i++) ...[
              if (i > 0) AppSpacing.h8,
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1.25,
                  child: i >= urls.length
                      ? const SizedBox.shrink()
                      : Semantics(
                          button: true,
                          label: 'Open image ${i + 1}',
                          child: AppPressable(
                            onTap: () => showGalleryViewer(context, urls, i),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AppNetworkImage(
                                  url: urls[i],
                                  borderRadius: AppRadius.brMd,
                                  memCacheWidth: 400,
                                ),
                                if (i == shown - 1 && extra > 0)
                                  Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.55,
                                      ),
                                      borderRadius: AppRadius.brMd,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '+$extra',
                                      style: AppTextStyles.h3.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Full-screen swipeable image viewer with pinch-zoom.
Future<void> showGalleryViewer(
  BuildContext context,
  List<String> urls,
  int initial,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black,
    useSafeArea: false,
    builder: (ctx) => _GalleryViewer(urls: urls, initial: initial),
  );
}

class _GalleryViewer extends StatefulWidget {
  const _GalleryViewer({required this.urls, required this.initial});
  final List<String> urls;
  final int initial;

  @override
  State<_GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<_GalleryViewer> {
  late final _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: AppNetworkImage(
                  url: widget.urls[i],
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  const Spacer(),
                  if (widget.urls.length > 1)
                    Text(
                      '${_index + 1} / ${widget.urls.length}',
                      style: AppTextStyles.label.copyWith(color: Colors.white),
                    ),
                  AppSpacing.h16,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Speakers extends StatelessWidget {
  const _Speakers({required this.event, required this.columns});
  final EventModel event;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final list = event.speakers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SectionTitle('Speakers'),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth < 340 ? 1 : columns;
            final w = (c.maxWidth - AppSpacing.sm * (cols - 1)) / cols;
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (var i = 0; i < list.length; i++)
                  SizedBox(
                    width: w,
                    child: _SpeakerCard(speaker: list[i]).staggered(i),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SpeakerCard extends StatelessWidget {
  const _SpeakerCard({required this.speaker});
  final SpeakerModel speaker;

  Future<void> _open(BuildContext context) {
    final s = speaker;
    final body = _SpeakerDetails(speaker: s);
    final wide = context.screenWidth >= 900;
    if (!wide) return AppBottomSheet.show<void>(context, child: body);
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: body,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = speaker;
    final sub = [
      s.designation,
      s.organization,
    ].where((x) => x.trim().isNotEmpty).join(', ');
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      onTap: () => _open(context),
      child: Row(
        children: [
          AppAvatar(
            imageUrl: s.photoUrl.isEmpty ? null : s.photoUrl,
            name: s.name,
            size: 52,
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeakerDetails extends StatelessWidget {
  const _SpeakerDetails({required this.speaker});
  final SpeakerModel speaker;

  Future<void> _launch(BuildContext context, String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      context.showToast('Could not open the link', type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = speaker;
    final links = [
      if (s.linkedin case final u?) (Icons.work_outline_rounded, 'LinkedIn', u),
      if (s.twitter case final u?) (Icons.alternate_email_rounded, 'X', u),
      if (s.website case final u?) (Icons.language_rounded, 'Website', u),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppAvatar(
          imageUrl: s.photoUrl.isEmpty ? null : s.photoUrl,
          name: s.name,
          size: 88,
        ).animate().scale(
          begin: const Offset(0.7, 0.7),
          curve: Curves.easeOutBack,
          duration: AppMotion.of(context, AppMotion.normal),
        ),
        AppSpacing.v12,
        Text(
          s.name,
          textAlign: TextAlign.center,
          style: AppTextStyles.h3.copyWith(color: p.textPrimary),
        ),
        if (s.designation.isNotEmpty || s.organization.isNotEmpty)
          Text(
            [
              s.designation,
              s.organization,
            ].where((x) => x.isNotEmpty).join(' · '),
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        if (s.topic.isNotEmpty) ...[
          AppSpacing.v12,
          AppChip(label: s.topic, icon: Icons.mic_none_rounded),
        ],
        if (s.bio.isNotEmpty) ...[
          AppSpacing.v16,
          Text(
            s.bio,
            style: AppTextStyles.body.copyWith(
              color: p.textSecondary,
              height: 1.5,
            ),
          ),
        ],
        if (links.isNotEmpty) ...[
          AppSpacing.v16,
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final (icon, label, url) in links)
                OutlinedButton.icon(
                  onPressed: () => _launch(context, url),
                  icon: Icon(icon, size: 18),
                  label: Text(label),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Tickets extends StatelessWidget {
  const _Tickets({required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final tiers = e.sortedTiers;
    final other = EventFormLogic.outsidersOn(e)
        ? EventFormLogic.outsiderGroup(e.level)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SectionTitle('Tickets'),
        if (tiers.isEmpty)
          Text(
            'Tickets not set yet',
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        for (final t in tiers)
          Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: tierColor(t.id).withValues(alpha: 0.07),
              borderRadius: AppRadius.brMd,
              border: Border.all(color: tierColor(t.id).withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(tierIcon(t.id), color: tierColor(t.id), size: 22),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        [
                          '${Formatters.number(t.capacity)} seats',
                          ...t.perks,
                        ].join(' · '),
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                AppSpacing.h8,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      e.isFree
                          ? 'Free'
                          : Formatters.currency(
                              t.studentPrice,
                              freeLabel: true,
                            ),
                      style: AppTextStyles.title.copyWith(
                        color: tierColor(t.id),
                      ),
                    ),
                    if (!e.isFree && other != null)
                      Text(
                        '$other ${Formatters.currency(t.outsiderPrice, freeLabel: true)}',
                        style: AppTextStyles.micro.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        Text(
          '${EventFormLogic.audienceLine(e)} · ${e.bookingMode.label} · '
          '${e.refundAllowed ? 'Refunds until ${RefundPolicy.window(e.refundCutoffHours)} before' : 'No refunds'}',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      ],
    );
  }
}

class _Faq extends StatelessWidget {
  const _Faq({required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SectionTitle('Q&A'),
        for (final (q, a) in EventFaq.of(event))
          Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: AppRadius.brMd,
              border: Border.all(color: p.border),
            ),
            child: Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const RoundedRectangleBorder(),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                expandedAlignment: Alignment.centerLeft,
                title: Text(
                  q,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
                children: [
                  Text(
                    a,
                    style: AppTextStyles.body.copyWith(
                      color: p.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
