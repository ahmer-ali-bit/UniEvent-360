import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/extensions.dart';
import 'skeleton.dart';

/// Cached network image with shimmer placeholder and a graceful error state.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.errorIcon = Icons.image_outlined,
    this.memCacheWidth,
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData errorIcon;

  /// Decode width in px (saves memory for thumbnails).
  final int? memCacheWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fallback = Container(
      width: width,
      height: height,
      color: p.surfaceVariant,
      alignment: Alignment.center,
      child: Icon(errorIcon, color: p.textHint, size: 28),
    );
    final u = url;
    Widget img;
    if (u == null || u.isEmpty) {
      img = fallback;
    } else {
      img = CachedNetworkImage(
        imageUrl: u,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: memCacheWidth,
        fadeInDuration: const Duration(milliseconds: 250),
        placeholder: (_, _) =>
            SkeletonBox(width: width, height: height, radius: 0),
        errorWidget: (_, _, _) => fallback,
      );
    }
    return borderRadius == null
        ? img
        : ClipRRect(borderRadius: borderRadius!, child: img);
  }
}
