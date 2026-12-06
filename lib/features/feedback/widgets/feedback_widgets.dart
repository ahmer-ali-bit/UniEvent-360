import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/event_categories.dart';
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
import '../logic/feedback_logic.dart';

const _starGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFFDBA74), AppColors.accent],
);

BoxDecoration _card(BuildContext context) {
  final p = context.palette;
  return BoxDecoration(
    color: p.surface,
    borderRadius: AppRadius.brLg,
    border: Border.all(color: p.border),
    boxShadow: context.isDark
        ? null
        : const [
            BoxShadow(
              color: Color(0x141E1B4B),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
  );
}

// ───────────────────────── Event card ─────────────────────────

/// Cover + title + "Attended on Oct 20, 2025".
class FeedbackEventCard extends StatelessWidget {
  const FeedbackEventCard({
    super.key,
    required this.event,
    required this.subtitle,
  });

  final EventModel event;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cover = MediaQuery.sizeOf(context).width < 360 ? 64.0 : 84.0;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: _card(context),
      child: Row(
        children: [
          SizedBox.square(
            dimension: cover,
            child: e.coverUrl.isEmpty
                ? DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: AppRadius.brSm,
                    ),
                    child: Icon(
                      EventCategories.byId(e.category).icon,
                      color: Colors.white,
                      size: 30,
                    ),
                  )
                : AppNetworkImage(
                    url: e.coverUrl,
                    borderRadius: AppRadius.brSm,
                    memCacheWidth: 252,
                  ),
          ),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                ),
                AppSpacing.v4,
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Stars ─────────────────────────

/// 5 big glowing stars; the chosen one pops with a little sparkle.
class StarRatingPicker extends StatelessWidget {
  const StarRatingPicker({
    super.key,
    required this.rating,
    required this.onChanged,
  });

  final int rating;

  /// Null = read-only.
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = (c.maxWidth / 5 - 14).clamp(34.0, 64.0);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              _Star(
                index: i,
                size: size,
                filled: rating >= i,
                focus: rating == i,
                onTap: onChanged == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        onChanged!(i);
                      },
              ),
          ],
        );
      },
    );
  }
}

class _Star extends StatelessWidget {
  const _Star({
    required this.index,
    required this.size,
    required this.filled,
    required this.focus,
    required this.onTap,
  });

  final int index;
  final double size;
  final bool filled;
  final bool focus;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fast = AppMotion.of(context, AppMotion.normal);
    final empty = Color.lerp(p.border, p.textHint, 0.35) ?? p.border;
    Widget star = filled
        ? ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: _starGradient.createShader,
            child: Icon(Icons.star_rounded, size: size, color: Colors.white),
          )
        : Icon(Icons.star_rounded, size: size, color: empty);
    if (filled) {
      star = star
          .animate(key: ValueKey('star-$index-$filled'))
          .scale(
            begin: const Offset(0.5, 0.5),
            duration: AppMotion.of(context, AppMotion.slow),
            delay: AppMotion.of(context, AppMotion.stagger * (index - 1)),
            curve: Curves.elasticOut,
          );
    }
    return Semantics(
      button: onTap != null,
      selected: filled,
      label: 'Rate $index of 5, ${FeedbackLogic.labels[index - 1]}',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: MouseRegion(
          cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: SizedBox(
            width: size + 12,
            height: size + 22,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: fast,
                  width: size * 0.55,
                  height: size * 0.55,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(
                          alpha: filled ? (context.isDark ? 0.45 : 0.32) : 0,
                        ),
                        blurRadius: size * 0.45,
                        spreadRadius: size * 0.06,
                      ),
                    ],
                  ),
                ),
                AnimatedScale(
                  scale: focus ? 1.18 : 1,
                  duration: fast,
                  curve: Curves.easeOutBack,
                  child: star,
                ),
                if (focus)
                  Positioned(
                        left: -2,
                        top: -2,
                        child: CustomPaint(
                          size: Size.square(size * 0.42),
                          painter: const _SparklePainter(AppColors.accent),
                        ),
                      )
                      .animate(key: ValueKey('spark-$index'))
                      .fadeIn(duration: fast)
                      .scale(
                        begin: const Offset(0.3, 0.3),
                        duration: fast,
                        curve: Curves.easeOutBack,
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Three short burst lines above the chosen star.
class _SparklePainter extends CustomPainter {
  const _SparklePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..strokeWidth = math.max(2, size.width * 0.08)
      ..strokeCap = StrokeCap.round;
    final c = Offset(size.width, size.height);
    for (final deg in const [200.0, 235.0, 270.0]) {
      final a = deg * math.pi / 180;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * size.width * 0.55,
        c + dir * size.width * 0.95,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}

/// "Good" under the stars (hint before the first tap).
class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating});

  final int rating;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final picked = rating >= 1;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: 0.85, end: 1.0).animate(a),
          child: child,
        ),
      ),
      child: Text(
        FeedbackLogic.label(rating),
        key: ValueKey(rating),
        textAlign: TextAlign.center,
        style: picked
            ? AppTextStyles.h3.copyWith(color: AppColors.accent)
            : AppTextStyles.body.copyWith(color: p.textHint),
      ),
    );
  }
}

// ───────────────────────── Emoji row ─────────────────────────

/// 😡 … 😍 = 1 … 5 stars (always in sync with [StarRatingPicker]).
class EmojiRatingRow extends StatelessWidget {
  const EmojiRatingRow({
    super.key,
    required this.rating,
    required this.onChanged,
  });

  final int rating;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final gap = c.maxWidth < 330 ? AppSpacing.sm : AppSpacing.md;
        final box = ((c.maxWidth - gap * 4) / 5).clamp(40.0, 72.0);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++) ...[
              if (i > 1) SizedBox(width: gap),
              _EmojiBox(
                index: i,
                size: box,
                selected: rating == i,
                onTap: onChanged == null ? null : () => onChanged!(i),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _EmojiBox extends StatelessWidget {
  const _EmojiBox({
    required this.index,
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final double size;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final label = FeedbackLogic.labels[index - 1];
    return Tooltip(
      message: label,
      child: AppPressable(
        onTap: onTap,
        enabled: onTap != null,
        semanticLabel: '$label, $index of 5',
        child: AnimatedContainer(
          duration: d,
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : p.surface,
            borderRadius: BorderRadius.circular(size * 0.26),
            border: Border.all(
              color: selected ? AppColors.accent : p.border,
              width: selected ? 1.6 : 1,
            ),
            boxShadow: selected && !context.isDark
                ? [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.18),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: selected ? 1.12 : 1,
            duration: d,
            curve: Curves.easeOutBack,
            child: Text(
              FeedbackLogic.emojis[index - 1],
              style: TextStyle(fontSize: size * 0.46, height: 1.1),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Quick chips ─────────────────────────

/// "Great Speaker", "On Time" … — tap to toggle.
class QuickTagWrap extends StatelessWidget {
  const QuickTagWrap({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  final Set<String> selected;
  final ValueChanged<String>? onToggle;

  static IconData iconOf(String tag) => switch (tag) {
    'Great Speaker' => Icons.star_outline_rounded,
    'Well Organized' => Icons.description_outlined,
    'Good Venue' => Icons.apartment_rounded,
    'On Time' => Icons.schedule_rounded,
    'Networking' => Icons.handshake_outlined,
    _ => Icons.menu_book_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.fast);
    return Wrap(
      spacing: AppSpacing.sm + 2,
      runSpacing: AppSpacing.sm + 2,
      children: [
        for (final tag in FeedbackLogic.quickTags)
          Builder(
            builder: (context) {
              final on = selected.contains(tag);
              return AppPressable(
                onTap: onToggle == null ? null : () => onToggle!(tag),
                enabled: onToggle != null,
                semanticLabel: '$tag${on ? ', selected' : ''}',
                child: AnimatedContainer(
                  duration: d,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md + 2,
                    vertical: AppSpacing.sm + 2,
                  ),
                  decoration: BoxDecoration(
                    color: on ? p.primarySoft : p.surface,
                    borderRadius: AppRadius.brPill,
                    border: Border.all(
                      color: on ? AppColors.primary : p.border,
                      width: on ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSwitcher(
                        duration: d,
                        child: Icon(
                          on ? Icons.check_circle_rounded : iconOf(tag),
                          key: ValueKey(on),
                          size: 18,
                          color: on ? AppColors.primary : AppColors.accent,
                        ),
                      ),
                      AppSpacing.h8,
                      Text(
                        tag,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: on ? AppColors.primary : p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

// ───────────────────────── My rating ─────────────────────────

/// Read-only copy of my saved rating.
class MyFeedbackCard extends StatelessWidget {
  const MyFeedbackCard({super.key, required this.feedback});

  final FeedbackModel feedback;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = feedback;
    final at = f.updatedAt ?? f.createdAt;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: _card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'YOUR RATING',
            style: AppTextStyles.micro.copyWith(
              color: p.textSecondary,
              letterSpacing: 1,
            ),
          ),
          AppSpacing.v8,
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RatingStars(
                rating: f.rating.toDouble(),
                size: 22,
                color: AppColors.accent,
              ),
              Text(
                '${FeedbackLogic.emojis[f.rating - 1]}  '
                '${FeedbackLogic.labels[f.rating - 1]}',
                style: AppTextStyles.title.copyWith(color: AppColors.accent),
              ),
            ],
          ),
          if (f.review case final r?) ...[
            AppSpacing.v12,
            Text(
              '“$r”',
              style: AppTextStyles.body.copyWith(color: p.textPrimary),
            ),
          ],
          if (f.quickTags.isNotEmpty) ...[
            AppSpacing.v12,
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in f.quickTags)
                  SoftPill(
                    label: t,
                    icon: QuickTagWrap.iconOf(t),
                    color: AppColors.primary,
                  ),
              ],
            ),
          ],
          AppSpacing.v12,
          Text(
            '${f.updatedAt == null ? 'Rated' : 'Updated'} on '
            '${Formatters.date(at)}',
            style: AppTextStyles.caption.copyWith(color: p.textHint),
          ),
        ],
      ),
    );
  }
}

/// Event average after the ratings so far ("4.6 · 18 ratings").
class EventRatingCard extends StatelessWidget {
  const EventRatingCard({super.key, required this.event});

  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = event.counters;
    final count = c.ratingCount;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: _card(context),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: AppRadius.brMd,
            ),
            child: Text(
              count == 0 ? '–' : event.averageRating.toStringAsFixed(1),
              style: AppTextStyles.h2.copyWith(color: AppColors.accent),
            ),
          ),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RatingStars(
                  rating: event.averageRating,
                  size: 18,
                  color: AppColors.accent,
                ),
                AppSpacing.v4,
                Text(
                  count == 0
                      ? 'No ratings yet — be the first!'
                      : '${Formatters.number(count)} '
                            '${count == 1 ? 'rating' : 'ratings'} so far',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
