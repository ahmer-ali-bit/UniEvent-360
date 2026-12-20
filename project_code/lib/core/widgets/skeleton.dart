import 'package:material_ui/material_ui.dart';
import 'package:shimmer/shimmer.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/extensions.dart';
import '../utils/responsive.dart';

/// A single shimmering placeholder block (a.k.a. ShimmerBox).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = AppRadius.sm,
    this.circle = false,
  });

  final double? width;
  final double? height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Shimmer.fromColors(
      baseColor: p.shimmerBase,
      highlightColor: p.shimmerHighlight,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: p.shimmerBase,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

enum ShimmerLayout { listTile, card, compact, grid }

/// Loading state for lists. Matches the shape of the real content.
class ShimmerList extends StatelessWidget {
  const ShimmerList({
    super.key,
    this.itemCount = 6,
    this.layout = ShimmerLayout.listTile,
    this.padding = const EdgeInsets.all(AppSpacing.page),
    this.shrinkWrap = false,
  });

  final int itemCount;
  final ShimmerLayout layout;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (layout == ShimmerLayout.grid) {
      return GridView.builder(
        padding: padding,
        shrinkWrap: shrinkWrap,
        physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
        itemCount: itemCount,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: context.gridColumns,
          crossAxisSpacing: AppSpacing.md,
          mainAxisSpacing: AppSpacing.md,
          childAspectRatio: 0.78,
        ),
        itemBuilder: (_, _) => const SkeletonBox(radius: AppRadius.lg),
      );
    }
    return Shimmer.fromColors(
      baseColor: p.shimmerBase,
      highlightColor: p.shimmerHighlight,
      child: ListView.separated(
        padding: padding,
        shrinkWrap: shrinkWrap,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => AppSpacing.v12,
        itemBuilder: (_, _) => _item(p.shimmerBase),
      ),
    );
  }

  Widget _item(Color c) {
    Widget block(double? w, double h, [double r = 6]) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(r),
      ),
    );
    switch (layout) {
      case ShimmerLayout.card:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: block(null, 0, AppRadius.lg),
            ),
            AppSpacing.v8,
            block(220, 14),
            AppSpacing.v8,
            block(140, 12),
          ],
        );
      case ShimmerLayout.compact:
        return block(null, 56, AppRadius.md);
      case ShimmerLayout.listTile:
      case ShimmerLayout.grid:
        return Row(
          children: [
            block(96, 80, AppRadius.md),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  block(double.infinity, 14),
                  AppSpacing.v8,
                  block(160, 12),
                  AppSpacing.v8,
                  block(100, 12),
                ],
              ),
            ),
          ],
        );
    }
  }
}
