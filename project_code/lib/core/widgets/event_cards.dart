import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import '../utils/formatters.dart';
import 'animations/animated_bookmark_button.dart';
import 'app_chip.dart';
import 'app_network_image.dart';
import 'clean_widgets.dart';

/// Soft price pill: green "Free" or Indigo "Rs. 500".
class PriceChip extends StatelessWidget {
  const PriceChip({super.key, required this.label});
  final String label;

  bool get isFree => label.toLowerCase() == 'free' || label == 'Rs. 0';

  @override
  Widget build(BuildContext context) => AppChip(
    label: label,
    color: isFree ? AppColors.success : AppColors.primary,
    dense: true,
  );
}

/// "👥 1.2K interested" counter.
class _CountLabel extends StatelessWidget {
  const _CountLabel({required this.count, required this.label});
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.palette.textSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.people_alt_outlined, size: 13, color: c),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            '${Formatters.compact(count)} $label',
            style: AppTextStyles.caption.copyWith(color: c, fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine({
    required this.icon,
    required this.text,
    this.strong = false,
  });
  final IconData icon;
  final String text;

  /// Indigo icon + darker text (the date line).
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(
          icon,
          size: 13,
          color: strong ? AppColors.primary : p.textSecondary,
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.caption.copyWith(
              color: strong ? p.textPrimary : p.textSecondary,
              fontWeight: strong ? FontWeight.w600 : null,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Price pill + "N interested" in one row.
class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.priceLabel,
    required this.count,
    required this.countLabel,
  });

  final String priceLabel;
  final int? count;
  final String countLabel;

  @override
  Widget build(BuildContext context) {
    final n = count;
    return Row(
      children: [
        PriceChip(label: priceLabel),
        if (n != null) ...[
          AppSpacing.h8,
          Flexible(
            child: _CountLabel(count: n, label: countLabel),
          ),
        ],
      ],
    );
  }
}

/// Big card (clean style): inset rounded image with badge + bookmark,
/// then title, date, venue, price and count.
class EventCardLarge extends StatelessWidget {
  const EventCardLarge({
    super.key,
    required this.title,
    required this.imageUrl,
    required this.startAt,
    required this.venueName,
    required this.priceLabel,
    this.badge,
    this.badgeIcon,
    this.badgeColor = AppColors.primary,
    this.interestedCount,
    this.countLabel = 'interested',
    this.onTap,
    this.width,
    this.heroTag,
    this.isBookmarked,
    this.onBookmarkChanged,
  });

  final String title;
  final String? imageUrl;
  final DateTime startAt;
  final String venueName;

  /// `Free` or `Rs. 500` (use `Formatters.currency(price, freeLabel: true)`).
  final String priceLabel;

  /// Top-left pill on the image, e.g. "Today, 3:00 PM" / "#1".
  final String? badge;
  final IconData? badgeIcon;
  final Color badgeColor;
  final int? interestedCount;
  final String countLabel;
  final VoidCallback? onTap;

  /// Fixed width for horizontal carousels (null = fill parent).
  final double? width;
  final String? heroTag;
  final bool? isBookmarked;
  final ValueChanged<bool>? onBookmarkChanged;

  /// Card height below the image (title, 2 lines, price row, paddings).
  static double infoHeight(BuildContext context) =>
      126 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget image = AppNetworkImage(url: imageUrl, memCacheWidth: 800);
    if (heroTag != null) image = Hero(tag: heroTag!, child: image);
    final saved = isBookmarked;
    final media = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          if (badge != null)
            Positioned(
              top: AppSpacing.sm,
              left: AppSpacing.sm,
              right: 48,
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppChip(
                  label: badge!,
                  icon: badgeIcon,
                  color: badgeColor,
                  filled: true,
                  dense: true,
                ),
              ),
            ),
          if (saved != null)
            Positioned(
              top: 4,
              right: 4,
              child: AnimatedBookmarkButton(
                isActive: saved,
                onChanged: onBookmarkChanged,
                size: 19,
                inactiveColor: p.textPrimary,
                backgroundColor: p.surface.withValues(alpha: 0.92),
              ),
            ),
        ],
      ),
    );
    final info = Padding(
      padding: const EdgeInsets.fromLTRB(6, AppSpacing.md, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: AppTextStyles.title.copyWith(
              color: p.textPrimary,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          AppSpacing.v8,
          _IconLine(
            icon: Icons.calendar_today_rounded,
            text: '${Formatters.date(startAt)}  ·  ${Formatters.time(startAt)}',
            strong: true,
          ),
          const SizedBox(height: 3),
          _IconLine(icon: Icons.location_on_outlined, text: venueName),
          AppSpacing.v12,
          _PriceRow(
            priceLabel: priceLabel,
            count: interestedCount,
            countLabel: countLabel,
          ),
        ],
      ),
    );
    return SizedBox(
      width: width,
      child: CleanCard(
        onTap: onTap,
        padding: const EdgeInsets.all(AppSpacing.sm),
        semanticLabel:
            '$title, ${Formatters.date(startAt)}, $venueName, $priceLabel',
        // In a fixed-height carousel the image shrinks to fit (no overflow);
        // in a grid it keeps a 16:10 ratio.
        child: LayoutBuilder(
          builder: (context, c) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: c.hasBoundedHeight
                ? MainAxisSize.max
                : MainAxisSize.min,
            children: [
              if (c.hasBoundedHeight)
                Expanded(child: media)
              else
                AspectRatio(aspectRatio: 16 / 10, child: media),
              info,
            ],
          ),
        ),
      ),
    );
  }
}

/// Search / list row: rounded thumbnail left, details right.
class EventListTile extends StatelessWidget {
  const EventListTile({
    super.key,
    required this.title,
    required this.imageUrl,
    required this.startAt,
    required this.venueName,
    required this.priceLabel,
    this.interestedCount,
    this.countLabel = 'interested',
    this.tags = const [],
    this.isBookmarked,
    this.onBookmarkChanged,
    this.onTap,
    this.heroTag,
    this.badge,
  });

  final String title;
  final String? imageUrl;
  final DateTime startAt;
  final String venueName;
  final String priceLabel;
  final int? interestedCount;
  final String countLabel;
  final List<String> tags;
  final bool? isBookmarked;
  final ValueChanged<bool>? onBookmarkChanged;
  final VoidCallback? onTap;
  final String? heroTag;

  /// Optional status badge widget under the title (e.g. StatusBadge).
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget thumb = AppNetworkImage(url: imageUrl, memCacheWidth: 360);
    if (heroTag != null) thumb = Hero(tag: heroTag!, child: thumb);
    final saved = isBookmarked;
    return CleanCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      semanticLabel: '$title, ${Formatters.date(startAt)}, $venueName',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 104,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 104),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: thumb,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  0,
                  AppSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (saved != null)
                          AnimatedBookmarkButton(
                            isActive: saved,
                            onChanged: onBookmarkChanged,
                            size: 20,
                          ),
                      ],
                    ),
                    if (badge != null) ...[AppSpacing.v4, badge!],
                    AppSpacing.v4,
                    _IconLine(
                      icon: Icons.calendar_today_rounded,
                      text:
                          '${Formatters.dateWithDay(startAt)} · '
                          '${Formatters.time(startAt)}',
                      strong: true,
                    ),
                    const SizedBox(height: 3),
                    _IconLine(
                      icon: Icons.location_on_outlined,
                      text: venueName,
                    ),
                    AppSpacing.v8,
                    _PriceRow(
                      priceLabel: priceLabel,
                      count: interestedCount,
                      countLabel: countLabel,
                    ),
                    if (tags.isNotEmpty) ...[
                      AppSpacing.v8,
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in tags.take(3))
                            SoftPill(
                              label: t,
                              color: p.textSecondary,
                              background: p.surfaceVariant,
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
      ),
    );
  }
}

/// Small 2-column card ("This Week", "Your Department").
class EventMiniCard extends StatelessWidget {
  const EventMiniCard({
    super.key,
    required this.title,
    required this.imageUrl,
    required this.startAt,
    required this.venueName,
    required this.priceLabel,
    this.interestedCount,
    this.countLabel = 'interested',
    this.onTap,
    this.heroTag,
    this.badge,
  });

  final String title;
  final String? imageUrl;
  final DateTime startAt;
  final String venueName;
  final String priceLabel;
  final int? interestedCount;
  final String countLabel;
  final VoidCallback? onTap;
  final String? heroTag;

  /// Optional status badge under the title (e.g. "Postponed").
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget thumb = AppNetworkImage(
      url: imageUrl,
      width: 58,
      height: 58,
      borderRadius: BorderRadius.circular(14),
      memCacheWidth: 200,
    );
    if (heroTag != null) thumb = Hero(tag: heroTag!, child: thumb);
    return CleanCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      semanticLabel: '$title, ${Formatters.date(startAt)}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          thumb,
          AppSpacing.h8,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AppTextStyles.caption.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (badge != null) ...[const SizedBox(height: 3), badge!],
                const SizedBox(height: 2),
                Text(
                  Formatters.date(startAt),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                AppSpacing.v4,
                // Wrap: on narrow tiles the count moves under the price.
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PriceChip(label: priceLabel),
                    if (interestedCount != null)
                      _CountLabel(count: interestedCount!, label: countLabel),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
