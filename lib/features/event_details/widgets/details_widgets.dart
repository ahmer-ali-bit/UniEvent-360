import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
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
import '../../../data/models/event_sub_models.dart';
import '../../../providers/bookmark_provider.dart';
import '../../../providers/event_details_provider.dart';
import '../../bookmarks/widgets/bookmark_widgets.dart';
import '../../events/logic/refund_policy.dart';
import '../../events/widgets/ticket_widgets.dart';
import '../../maps/widgets/mini_map_preview.dart';
import '../logic/event_details_logic.dart';

/// Hero tag of a gallery image (strip → full-screen viewer).
String galleryHeroTag(String eventId, int i) => 'gallery-$eventId-$i';

/// Hero tag of a speaker photo (card → Speaker Detail).
String speakerHeroTag(String eventId, String sid) => 'speaker-$eventId-$sid';

/// Route id of a speaker (its id, or its position for old data).
String speakerRouteId(EventModel e, int i) {
  final id = e.speakers[i].id;
  return id.isEmpty ? '$i' : id;
}

// ───────────────────────── Small pieces ─────────────────────────

/// Info row: icon in a tinted circle, text, optional action.
class InfoTile extends StatelessWidget {
  const InfoTile({
    super.key,
    required this.icon,
    required this.color,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: context.isDark ? 0.2 : 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          AppSpacing.h12,
          Expanded(child: child),
          if (trailing case final t?) ...[AppSpacing.h8, t],
        ],
      ),
    );
  }
}

/// Title row of a section ("Gallery" … "View all").
class DetailsSectionTitle extends StatelessWidget {
  const DetailsSectionTitle({
    super.key,
    required this.title,
    this.emoji,
    this.onViewAll,
    this.trailing,
  });

  final String title;
  final String? emoji;
  final VoidCallback? onViewAll;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          if (emoji != null) ...[
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.surfaceVariant,
                shape: BoxShape.circle,
              ),
              child: Text(emoji!, style: const TextStyle(fontSize: 15)),
            ),
            AppSpacing.h8,
          ],
          Expanded(
            child: Text(
              title,
              style: AppTextStyles.h3.copyWith(color: p.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ?trailing,
          if (onViewAll != null)
            TextButton(
              onPressed: onViewAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                textStyle: AppTextStyles.label.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('View all'),
            ),
        ],
      ),
    );
  }
}

/// White soft-shadow card that holds one block.
class DetailsCard extends StatelessWidget {
  const DetailsCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: CleanCard.radius,
        border: context.isDark ? Border.all(color: p.border) : null,
        boxShadow: cleanShadow(context),
      ),
      child: child,
    );
  }
}

/// Small tinted pill ("Students: Rs. 500").
class PricePill extends StatelessWidget {
  const PricePill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => SoftPill(
    label: label,
    color: color,
    icon: icon,
    background: color.withValues(alpha: context.isDark ? 0.2 : 0.1),
  );
}

// ───────────────────────── Info rows ─────────────────────────

class DateTimeTile extends StatelessWidget {
  const DateTimeTile({super.key, required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InfoTile(
      icon: Icons.calendar_month_rounded,
      color: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Formatters.dateWithDay(event.startAt),
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            Formatters.timeRange(event.startAt, event.endAt),
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class VenueTile extends StatelessWidget {
  const VenueTile({super.key, required this.event, this.onViewMap});
  final EventModel event;
  final VoidCallback? onViewMap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    return InfoTile(
      icon: Icons.location_on_rounded,
      color: AppColors.error,
      trailing: onViewMap == null
          ? null
          : PillButton(
              label: 'View on Map',
              style: PillButtonStyle.soft,
              height: 34,
              onPressed: onViewMap,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            e.venueName.trim().isEmpty ? 'Venue to be announced' : e.venueName,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (e.venueAddress.trim().isNotEmpty)
            Text(
              e.venueAddress,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }
}

class RatingTile extends StatelessWidget {
  const RatingTile({super.key, required this.value, required this.reviews});
  final String value;
  final String reviews;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InfoTile(
      icon: Icons.star_rounded,
      color: AppColors.gold,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$value ',
              style: AppTextStyles.title.copyWith(color: p.textPrimary),
            ),
            TextSpan(
              text: reviews,
              style: AppTextStyles.body.copyWith(color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class PriceTile extends StatelessWidget {
  const PriceTile({super.key, required this.price});
  final PriceSummary price;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = price;
    return InfoTile(
      icon: Icons.confirmation_number_outlined,
      color: AppColors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.headline,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v4,
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (!s.isFree)
                PricePill(
                  label:
                      '${s.insiderLabel}: ${Formatters.currency(s.insiderPrice, freeLabel: true)}',
                  color: AppColors.success,
                ),
              if (s.outsiderLabel != null)
                PricePill(
                  label:
                      '${s.outsiderLabel}: ${Formatters.currency(s.outsiderPrice ?? 0, freeLabel: true)}',
                  color: AppColors.roleSuperAdmin,
                ),
              if (s.youPay != null)
                PricePill(
                  label: 'You pay: ${s.youPay}',
                  color: AppColors.primary,
                  icon: Icons.verified_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Open to outsiders" / "IUB … students only".
class AudiencePill extends StatelessWidget {
  const AudiencePill({super.key, required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final (open, label) = EventDetailsLogic.audience(event);
    return PricePill(
      label: label,
      color: open ? AppColors.success : AppColors.warning,
      icon: open ? Icons.public_rounded : Icons.lock_outline_rounded,
    );
  }
}

/// Postponed / cancelled / ended / live notice (null = nothing to say).
Widget? eventStateBanner(EventModel e, DateTime now) {
  if (e.status == EventStatus.cancelled) {
    return const InfoBanner(
      type: BannerType.error,
      icon: Icons.event_busy_rounded,
      title: 'Event cancelled',
      message: 'This event will not take place. Paid bookings are refunded.',
    );
  }
  if (!e.endAt.isAfter(now) || e.status == EventStatus.completed) {
    return const InfoBanner(
      icon: Icons.event_available_rounded,
      title: 'This event has ended',
      message: 'Thanks to everyone who joined.',
    );
  }
  if (e.isLiveAt(now)) {
    return const InfoBanner(
      type: BannerType.success,
      icon: Icons.sensors_rounded,
      title: 'Happening now',
      message: 'The event is live at the venue.',
    );
  }
  if (e.status == EventStatus.postponed) {
    return InfoBanner(
      type: BannerType.warning,
      icon: Icons.update_rounded,
      title: 'Event postponed',
      message:
          'New date: ${Formatters.dateWithDay(e.startAt)}, '
          '${Formatters.time(e.startAt)}. Your ticket stays valid.',
    );
  }
  return null;
}

// ───────────────────────── Tickets (live) ─────────────────────────

/// Live seats per tier ("VIP · 15 left", "Sold out").
class AvailabilityCard extends StatelessWidget {
  const AvailabilityCard({
    super.key,
    required this.stocks,
    required this.ready,
  });

  final List<TierStock> stocks;

  /// Seat counts arrived (else capacity is shown without "left").
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DetailsSectionTitle(
          title: 'Tickets',
          trailing: ready ? const _LiveDot() : null,
        ),
        if (stocks.isEmpty)
          Text(
            'Ticket details will be announced soon.',
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        for (var i = 0; i < stocks.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpacing.sm),
            child: _TierRow(stock: stocks[i], ready: ready).staggered(i),
          ),
      ],
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: AppColors.success,
        shape: BoxShape.circle,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppMotion.reduced(context)
            ? dot
            : dot
                  .animate(onPlay: (c) => c.repeat(reverse: true))
                  .fade(begin: 1, end: 0.25, duration: 900.ms),
        const SizedBox(width: 6),
        Text(
          'Live',
          style: AppTextStyles.micro.copyWith(
            color: AppColors.success,
            fontWeight: FontWeight.w700,
          ),
        ),
        AppSpacing.h8,
      ],
    );
  }
}

class _TierRow extends StatelessWidget {
  const _TierRow({required this.stock, required this.ready});
  final TierStock stock;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = stock;
    final c = tierColor(s.tier.id);
    final status = s.soldOut
        ? AppColors.error
        : s.fewLeft
        ? AppColors.warning
        : AppColors.success;
    final sub = [
      if (s.tier.perks.isNotEmpty) s.tier.perks.join(' · '),
      if (!ready) '${Formatters.number(s.capacity)} seats',
    ].join(' · ');
    return AnimatedOpacity(
      duration: AppMotion.of(context, AppMotion.normal),
      opacity: s.soldOut ? 0.6 : 1,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: c.withValues(alpha: context.isDark ? 0.14 : 0.06),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: p.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(tierIcon(s.tier.id), size: 20, color: c),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tier.name,
                        style: AppTextStyles.title.copyWith(
                          color: p.textPrimary,
                        ),
                        maxLines: 1,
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
                AppSpacing.h8,
                Text(
                  Formatters.currency(s.price, freeLabel: true),
                  style: AppTextStyles.title.copyWith(color: c),
                ),
              ],
            ),
            if (ready) ...[
              AppSpacing.v8,
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: AppRadius.brPill,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: s.soldRatio),
                        duration: AppMotion.of(context, AppMotion.slow),
                        curve: AppMotion.enter,
                        builder: (_, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 6,
                          color: status,
                          backgroundColor: p.surfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  AppSpacing.h12,
                  AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.normal),
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(scale: a, child: child),
                    ),
                    child: Text(
                      s.label,
                      key: ValueKey(s.label),
                      style: AppTextStyles.micro.copyWith(
                        color: status,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Refund policy ─────────────────────────

/// Paid events: refund window + the organizer's note (Details, Booking).
class RefundPolicyCard extends StatelessWidget {
  const RefundPolicyCard({super.key, required this.event, this.dense = false});

  final EventModel event;

  /// Booking screen: tinted strip instead of a white card.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final summary = RefundPolicy.summary(event);
    if (summary == null) return const SizedBox.shrink();
    final p = context.palette;
    final ok = event.refundAllowed;
    final color = ok ? AppColors.success : AppColors.warning;
    final note = RefundPolicy.note(event);
    final body = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: AppRadius.brMd,
          ),
          child: Icon(
            ok ? Icons.currency_exchange_rounded : Icons.block_rounded,
            size: 18,
            color: color,
          ),
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Refund policy',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              AppSpacing.v4,
              Text(
                summary,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              if (note != null) ...[
                AppSpacing.v8,
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: p.surfaceVariant,
                    borderRadius: AppRadius.brMd,
                    border: Border(left: BorderSide(color: color, width: 3)),
                  ),
                  child: Text(
                    '“$note”',
                    style: AppTextStyles.caption.copyWith(
                      color: p.textPrimary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    if (!dense) return DetailsCard(child: body);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: body,
    );
  }
}

// ───────────────────────── About ─────────────────────────

class AboutCard extends StatefulWidget {
  const AboutCard({super.key, required this.text});
  final String text;

  @override
  State<AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends State<AboutCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.body.copyWith(
      color: p.textSecondary,
      height: 1.5,
    );
    final text = widget.text.trim().isEmpty
        ? 'The organizer has not added a description yet.'
        : widget.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const DetailsSectionTitle(title: 'About Event'),
        LayoutBuilder(
          builder: (context, c) {
            final tp = TextPainter(
              text: TextSpan(text: text, style: style),
              maxLines: 4,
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
                    maxLines: _open ? null : 4,
                    overflow: _open ? null : TextOverflow.ellipsis,
                  ),
                ),
                if (long)
                  TextButton(
                    onPressed: () => setState(() => _open = !_open),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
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

// ───────────────────────── Gallery ─────────────────────────

/// Phone: one-row strip. Wide: grid of up to 8.
class GalleryStrip extends StatelessWidget {
  const GalleryStrip({
    super.key,
    required this.eventId,
    required this.urls,
    required this.onOpen,
    this.grid = false,
  });

  final String eventId;
  final List<String> urls;
  final ValueChanged<int> onOpen;
  final bool grid;

  Widget _thumb(BuildContext context, int i, {String? more}) => Semantics(
    button: true,
    label: 'Open photo ${i + 1} of ${urls.length}',
    child: AppPressable(
      onTap: () => onOpen(i),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Hero(
            tag: galleryHeroTag(eventId, i),
            child: AppNetworkImage(
              url: urls[i],
              borderRadius: BorderRadius.circular(18),
              memCacheWidth: 400,
            ),
          ),
          if (more != null)
            Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(18),
              ),
              alignment: Alignment.center,
              child: Text(
                more,
                style: AppTextStyles.title.copyWith(color: Colors.white),
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final title = DetailsSectionTitle(
      title: 'Gallery',
      onViewAll: () => onOpen(0),
    );
    if (grid) {
      const max = 8;
      final shown = urls.length > max ? max : urls.length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          title,
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: shown,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: 1.25,
            ),
            itemBuilder: (context, i) => _thumb(
              context,
              i,
              more: i == shown - 1 && urls.length > max
                  ? '+${urls.length - max}'
                  : null,
            ).staggered(i),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: urls.length,
            separatorBuilder: (_, _) => AppSpacing.h12,
            itemBuilder: (context, i) => SizedBox(
              width: 120,
              child: _thumb(context, i),
            ).staggered(i, axis: Axis.horizontal),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Speakers ─────────────────────────

/// One "Who's Coming?" card: photo, name, role.
class SpeakerTile extends StatelessWidget {
  const SpeakerTile({
    super.key,
    required this.event,
    required this.index,
    required this.onOpen,
  });

  final EventModel event;
  final int index;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = event.speakers[index];
    final sid = speakerRouteId(event, index);
    final role = [
      s.designation,
      s.organization,
    ].where((x) => x.trim().isNotEmpty).join(', ');
    return Semantics(
      button: true,
      label: 'Speaker ${s.name}',
      child: AppPressable(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            color: p.surfaceVariant,
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.1,
                child: Hero(
                  tag: speakerHeroTag(event.id, sid),
                  child: s.photoUrl.isEmpty
                      ? Container(
                          color: p.primarySoft,
                          alignment: Alignment.center,
                          child: AppAvatar(name: s.name, size: 60),
                        )
                      : AppNetworkImage(url: s.photoUrl, memCacheWidth: 300),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                child: Column(
                  children: [
                    Text(
                      s.name,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (role.isNotEmpty)
                      Text(
                        role,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.micro.copyWith(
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
        ),
      ),
    );
  }
}

/// Phone: horizontal strip. Wide: responsive grid.
class SpeakersSection extends StatelessWidget {
  const SpeakersSection({
    super.key,
    required this.event,
    required this.onOpen,
    required this.onViewAll,
    this.grid = false,
  });

  final EventModel event;
  final ValueChanged<int> onOpen;
  final VoidCallback onViewAll;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final list = event.speakers;
    final title = DetailsSectionTitle(
      title: "Who's Coming?",
      onViewAll: onViewAll,
    );
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    if (grid) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          title,
          LayoutBuilder(
            builder: (context, c) {
              const gap = AppSpacing.md;
              final cols = ((c.maxWidth + gap) / (160 + gap)).floor().clamp(
                2,
                6,
              );
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < list.length; i++)
                    SizedBox(
                      width: w,
                      child: SpeakerTile(
                        event: event,
                        index: i,
                        onOpen: () => onOpen(i),
                      ).staggered(i),
                    ),
                ],
              );
            },
          ),
        ],
      );
    }
    const w = 116.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        SizedBox(
          height: w / 1.1 + 70 * scale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: list.length,
            separatorBuilder: (_, _) => AppSpacing.h12,
            itemBuilder: (context, i) => SizedBox(
              width: w,
              child: SpeakerTile(
                event: event,
                index: i,
                onOpen: () => onOpen(i),
              ),
            ).staggered(i, axis: Axis.horizontal),
          ),
        ),
      ],
    );
  }
}

/// List of every speaker (sheet on phones, dialog on web).
class SpeakerList extends StatelessWidget {
  const SpeakerList({super.key, required this.event, required this.onOpen});

  final EventModel event;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < event.speakers.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AppAvatar(
              imageUrl: event.speakers[i].photoUrl.isEmpty
                  ? null
                  : event.speakers[i].photoUrl,
              name: event.speakers[i].name,
            ),
            title: Text(
              event.speakers[i].name,
              style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            ),
            subtitle: Text(
              EventDetailsLogic.speakerChips(event.speakers[i]).join(' · '),
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: p.textHint),
            onTap: () => onOpen(i),
          ).staggered(i),
      ],
    );
  }
}

// ───────────────────────── Q&A, tags, location ─────────────────────────

/// Q&A card: total + the newest 2 questions (live), or the empty prompt.
class QaPreviewCard extends StatelessWidget {
  const QaPreviewCard({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final qa = context.select<EventDetailsProvider, QaPreview?>((p) => p.qa);
    final p = context.palette;
    final latest = qa?.latest ?? const [];
    final count = qa?.count ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DetailsSectionTitle(
          title: count > 0 ? 'Q&A ($count)' : 'Q&A',
          onViewAll: onOpen,
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: latest.isEmpty
              ? _empty(context)
              : Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: CleanCard.radius,
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, q) in latest.indexed) ...[
                        if (i > 0)
                          Divider(height: AppSpacing.xxl, color: p.border),
                        _QaPreviewRow(question: q).staggered(i),
                      ],
                      AppSpacing.v12,
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: PillButton(
                          label: 'Ask a question',
                          icon: Icons.edit_outlined,
                          style: PillButtonStyle.soft,
                          onPressed: onOpen,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: CleanCard.radius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: p.surface,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.forum_outlined,
                  size: 20,
                  color: AppColors.primary,
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  'Have a question about this event? Ask the organizer.',
                  style: AppTextStyles.body.copyWith(color: p.textPrimary),
                ),
              ),
            ],
          ),
          AppSpacing.v12,
          PillButton(
            label: 'Ask a question',
            icon: Icons.edit_outlined,
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}

/// Avatar · name · time, 2 lines of the question, 👍 and 💬 counts.
class _QaPreviewRow extends StatelessWidget {
  const _QaPreviewRow({required this.question});
  final QuestionModel question;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = question;
    final meta = AppTextStyles.caption.copyWith(color: p.textSecondary);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppAvatar(imageUrl: q.photoUrl, name: q.name, size: 32),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${q.name} · ${Formatters.relative(q.createdAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: meta,
              ),
              AppSpacing.v4,
              Text(
                q.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
              ),
              AppSpacing.v4,
              Row(
                children: [
                  Icon(
                    Icons.thumb_up_alt_outlined,
                    size: 14,
                    color: p.textHint,
                  ),
                  AppSpacing.h4,
                  Text('${q.likes}', style: meta),
                  AppSpacing.h12,
                  Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 14,
                    color: p.textHint,
                  ),
                  AppSpacing.h4,
                  Text('${q.replyCount}', style: meta),
                  if (q.isPinned) ...[
                    AppSpacing.h12,
                    const Icon(
                      Icons.push_pin_rounded,
                      size: 14,
                      color: AppColors.error,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "#AI #Workshop" chips (category + interests).
class EventTags extends StatelessWidget {
  const EventTags({super.key, required this.event});
  final EventModel event;

  static const _colors = [
    AppColors.success,
    AppColors.error,
    AppColors.info,
    AppColors.warning,
    AppColors.roleSuperAdmin,
  ];

  @override
  Widget build(BuildContext context) {
    final tags = [
      EventCategories.byId(event.category).label,
      for (final t in event.interestTags) InterestTags.labelOf(t),
    ];
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (var i = 0; i < tags.length; i++)
          PricePill(
            label: '#${tags[i].replaceAll(' ', '')}',
            color: _colors[i % _colors.length],
          ),
      ],
    );
  }
}

/// Mini map; tap → map.
class LocationCard extends StatelessWidget {
  const LocationCard({super.key, required this.event, required this.onOpen});
  final EventModel event;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final e = event;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const DetailsSectionTitle(title: 'Location'),
        MiniMapPreview(
          point: LatLng(e.venueLat, e.venueLng),
          height: 180,
          onTap: onOpen,
        ),
      ],
    );
  }
}

// ───────────────────────── Bottom bar / side panel ─────────────────────────

/// The main button (animated when the state changes).
class CtaButton extends StatelessWidget {
  const CtaButton({super.key, required this.cta, required this.onPressed});
  final DetailsCta cta;
  final VoidCallback onPressed;

  IconData? get _icon => switch (cta.kind) {
    CtaKind.viewTicket => Icons.qr_code_2_rounded,
    CtaKind.waitlist => Icons.hourglass_top_rounded,
    CtaKind.completePayment => Icons.payments_outlined,
    CtaKind.free => Icons.confirmation_number_outlined,
    CtaKind.rate => Icons.star_rounded,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final color = switch (cta.kind) {
      CtaKind.viewTicket => AppColors.success,
      CtaKind.rate => AppColors.accent,
      _ => null,
    };
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: 0.94, end: 1.0).animate(a),
          child: child,
        ),
      ),
      child: AppButton(
        key: ValueKey(cta.label),
        label: cta.label,
        icon: _icon,
        color: color,
        onPressed: cta.enabled ? onPressed : null,
      ),
    );
  }
}

/// Heart (save / un-save, M10) + live interested count.
class InterestedCount extends StatelessWidget {
  const InterestedCount({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final event = context.watch<EventDetailsProvider?>()?.event;
    final bookmarks = context.watch<BookmarkProvider?>();
    final saved = event == null ? null : bookmarks?.isSaved(event.id);
    return Semantics(
      label: '$count students interested',
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.normal),
        height: 56,
        padding: const EdgeInsets.only(left: 4, right: AppSpacing.lg),
        decoration: BoxDecoration(
          color: saved ?? false ? p.errorSoft : p.surfaceVariant,
          borderRadius: AppRadius.brPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (event == null || saved == null)
              const Padding(
                padding: EdgeInsets.only(left: AppSpacing.sm, right: 4),
                child: Icon(
                  Icons.favorite_border_rounded,
                  color: AppColors.error,
                  size: 22,
                ),
              )
            else
              Tooltip(
                message: saved ? 'Remove from saved' : 'Save event',
                child: AnimatedBookmarkButton(
                  isActive: saved,
                  style: BookmarkStyle.heart,
                  inactiveColor: AppColors.error,
                  size: 22,
                  onChanged: (_) => toggleSaved(context, event),
                ),
              ),
            AppSpacing.h4,
            AnimatedCount(
              value: count,
              style: AppTextStyles.bodyMedium.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Phone bottom bar: note + heart + main button on a rounded sheet.
class CtaBar extends StatelessWidget {
  const CtaBar({
    super.key,
    required this.cta,
    required this.interested,
    required this.onPressed,
  });

  final DetailsCta cta;
  final int interested;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = context.isDark;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: dark ? Border(top: BorderSide(color: p.border)) : null,
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x141E1B4B),
                  blurRadius: 30,
                  offset: Offset(0, -8),
                ),
              ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.normal),
                alignment: Alignment.topCenter,
                child: cta.note == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Text(
                          cta.note!,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
              Row(
                children: [
                  InterestedCount(count: interested),
                  AppSpacing.h12,
                  Expanded(
                    child: CtaButton(cta: cta, onPressed: onPressed),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).animate().slideY(
      begin: 1,
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.enter,
    );
  }
}

/// Loading placeholder shaped like the page.
class DetailsSkeleton extends StatelessWidget {
  const DetailsSkeleton({super.key, this.wide = false});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    Widget box(double h, {double? w}) =>
        SkeletonBox(height: h, width: w, radius: AppRadius.lg);
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        box(28, w: 120),
        AppSpacing.v12,
        box(32),
        AppSpacing.v24,
        for (var i = 0; i < 3; i++) ...[box(56), AppSpacing.v12],
        AppSpacing.v12,
        box(140),
      ],
    );
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.all(wide ? AppSpacing.xxl : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBox(height: wide ? 360 : 320, radius: AppRadius.xl),
          Padding(
            padding: EdgeInsets.all(
              wide ? 0 : AppSpacing.page,
            ).copyWith(top: AppSpacing.xl),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: rows),
                      const SizedBox(width: 32),
                      SizedBox(width: 380, child: box(360)),
                    ],
                  )
                : rows,
          ),
        ],
      ),
    );
  }
}
