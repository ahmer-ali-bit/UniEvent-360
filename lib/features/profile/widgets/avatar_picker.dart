import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/widgets.dart';
import 'profile_avatar.dart';

/// What the user chose in the photo menu.
enum AvatarAction { camera, gallery, remove }

/// ✨ Big avatar with a camera badge (Edit Profile).
///
/// Shows, in this order of priority:
/// 1. the photo just picked (bytes, works on web + mobile),
/// 2. initials if the user tapped "Remove photo",
/// 3. the saved Cloudinary photo.
/// The swap animates (scale + fade); a ring spinner shows while uploading.
class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    super.key,
    required this.name,
    required this.onAction,
    this.currentUrl,
    this.pickedBytes,
    this.removed = false,
    this.uploading = false,
    this.size = 112,
  });

  final String name;
  final String? currentUrl;
  final Uint8List? pickedBytes;
  final bool removed;
  final bool uploading;
  final double size;
  final ValueChanged<AvatarAction> onAction;

  bool get _hasPhoto =>
      pickedBytes != null || (!removed && (currentUrl?.isNotEmpty ?? false));

  Future<void> _openMenu(BuildContext context) async {
    HapticFeedback.selectionClick();
    final options = [
      if (!kIsWeb)
        (AvatarAction.camera, Icons.photo_camera_rounded, 'Take a photo'),
      (
        AvatarAction.gallery,
        Icons.photo_library_rounded,
        kIsWeb ? 'Upload from computer' : 'Choose from gallery',
      ),
      if (_hasPhoto)
        (AvatarAction.remove, Icons.delete_outline_rounded, 'Remove photo'),
    ];

    Widget list(BuildContext ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (action, icon, label) in options)
          _SheetOption(
            icon: icon,
            label: label,
            danger: action == AvatarAction.remove,
            onTap: () => Navigator.of(ctx).pop(action),
          ),
      ],
    );

    final AvatarAction? choice;
    if (context.screenWidth >= 600) {
      // Web / tablet → a small dialog instead of a bottom sheet.
      choice = await showDialog<AvatarAction>(
        context: context,
        builder: (ctx) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                    child: Text('Profile photo', style: AppTextStyles.h3),
                  ),
                  list(ctx),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      choice = await AppBottomSheet.show<AvatarAction>(
        context,
        title: 'Profile photo',
        child: Builder(builder: list),
      );
    }
    if (choice != null) onAction(choice);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget photo;
    if (pickedBytes != null) {
      photo = Hero(
        key: const ValueKey('picked'),
        tag: kProfileAvatarHero,
        child: ClipOval(
          child: Image.memory(
            pickedBytes!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        ),
      );
    } else {
      photo = AppAvatar(
        key: ValueKey(removed ? 'initials' : 'saved'),
        name: name,
        imageUrl: removed ? null : currentUrl,
        size: size,
        heroTag: kProfileAvatarHero,
      );
    }

    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: GestureDetector(
        onTap: uploading ? null : () => _openMenu(context),
        child: SizedBox(
          width: size + 12,
          height: size + 12,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: size + 12,
                height: size + 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.primaryGradient,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
              ),
              Container(
                width: size + 6,
                height: size + 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.surface,
                ),
              ),
              AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.normal),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: Tween(begin: 0.8, end: 1.0).animate(
                    CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                  ),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: photo,
              ),
              if (uploading)
                Container(
                  width: size,
                  height: size,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0x66000000),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary,
                    border: Border.all(color: p.surface, width: 3),
                  ),
                  child: const Icon(
                    Icons.photo_camera_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = danger ? AppColors.error : AppColors.primary;
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(
        label,
        style: AppTextStyles.bodyMedium.copyWith(
          color: danger ? AppColors.error : p.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
