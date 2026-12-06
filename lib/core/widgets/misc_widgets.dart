import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'app_chip.dart';

/// Display-only code boxes ("3 7 2 9 1 4") e.g. referral or verification codes.
class OtpLikeCodeBox extends StatelessWidget {
  const OtpLikeCodeBox({
    super.key,
    required this.code,
    this.boxSize = 44,
    this.highlightIndex,
  });
  final String code;
  final double boxSize;
  final int? highlightIndex;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final chars = code.split('');
    return LayoutBuilder(
      builder: (context, c) {
        final gap = 8.0;
        final maxBox = (c.maxWidth - gap * (chars.length - 1)) / chars.length;
        final size = boxSize.clamp(24.0, maxBox.isFinite ? maxBox : boxSize);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < chars.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Container(
                width: size,
                height: size * 1.1,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: AppRadius.brSm,
                  border: Border.all(
                    color: i == highlightIndex ? AppColors.primary : p.border,
                    width: i == highlightIndex ? 1.5 : 1,
                  ),
                ),
                child: Text(
                  chars[i],
                  style: AppTextStyles.h3.copyWith(
                    color: p.textPrimary,
                    fontSize: size * 0.42,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Star rating: display-only when [onChanged] is null, else tappable input.
class RatingStars extends StatelessWidget {
  const RatingStars({
    super.key,
    required this.rating,
    this.onChanged,
    this.size = 20,
    this.color = AppColors.gold,
  });
  final double rating;
  final ValueChanged<int>? onChanged;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'Rating ${rating.toStringAsFixed(1)} out of 5',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            GestureDetector(
              onTap: onChanged == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      onChanged!(i);
                    },
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: onChanged == null ? 0 : 4,
                ),
                child: AnimatedScale(
                  scale: onChanged != null && rating >= i ? 1.1 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(
                    rating >= i
                        ? Icons.star_rounded
                        : (rating >= i - 0.5
                              ? Icons.star_half_rounded
                              : Icons.star_outline_rounded),
                    color: rating >= i - 0.5 ? color : p.textHint,
                    size: size,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Wrap of small tag chips ("#AI", "Workshop").
class TagWrap extends StatelessWidget {
  const TagWrap({
    super.key,
    required this.tags,
    this.color,
    this.onTap,
    this.max,
  });
  final List<String> tags;
  final Color? color;
  final ValueChanged<String>? onTap;

  /// Show only the first N tags and a "+3" chip.
  final int? max;

  @override
  Widget build(BuildContext context) {
    final shown = max == null ? tags : tags.take(max!).toList();
    final extra = tags.length - shown.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final t in shown)
          AppChip(
            label: t,
            color: color,
            dense: true,
            onTap: onTap == null ? null : () => onTap!(t),
          ),
        if (extra > 0)
          AppChip(
            label: '+$extra',
            color: context.palette.textSecondary,
            dense: true,
          ),
      ],
    );
  }
}
