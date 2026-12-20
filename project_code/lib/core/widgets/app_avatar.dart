import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../utils/extensions.dart';
import 'app_network_image.dart';

/// Circular avatar: network photo, or initials on an indigo tint.
/// The photo is always cut with [ClipOval]; the optional border is a
/// separate ring around it, so the picture can never show square.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    this.imageUrl,
    required this.name,
    this.size = 44,
    this.borderColor,
    this.onTap,
    this.showEditBadge = false,
    this.heroTag,
  });

  final String? imageUrl;
  final String name;
  final double size;
  final Color? borderColor;
  final VoidCallback? onTap;

  /// Small camera badge (profile edit).
  final bool showEditBadge;

  /// Hero tag (e.g. `avatar-<uid>`) for profile transitions.
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    final ring = borderColor == null ? 0.0 : (size > 60 ? 3.0 : 2.0);
    final inner = size - ring * 2;
    Widget avatar = ClipOval(
      child: Container(
        width: inner,
        height: inner,
        color: context.palette.primarySoft,
        alignment: Alignment.center,
        child: hasImage
            ? AppNetworkImage(
                url: imageUrl,
                width: inner,
                height: inner,
                memCacheWidth: (inner * 3).round(),
              )
            : Text(
                name.initials,
                style: TextStyle(
                  fontSize: size * 0.38,
                  fontWeight: FontWeight.w700,
                  color: context.isDark
                      ? const Color(0xFFC7D2FE)
                      : AppColors.primary,
                ),
              ),
      ),
    );
    if (borderColor != null) {
      avatar = Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(ring),
        decoration: BoxDecoration(color: borderColor, shape: BoxShape.circle),
        child: avatar,
      );
    }
    if (heroTag != null) avatar = Hero(tag: heroTag!, child: avatar);
    if (showEditBadge) {
      avatar = Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.all(size * 0.06),
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: context.palette.surface, width: 2),
              ),
              child: Icon(
                Icons.camera_alt_rounded,
                color: Colors.white,
                size: size * 0.16,
              ),
            ),
          ),
        ],
      );
    }
    return Semantics(
      label: '$name profile picture',
      image: true,
      child: onTap == null
          ? avatar
          : GestureDetector(onTap: onTap, child: avatar),
    );
  }
}
