import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';

/// Hero tag shared by the Profile and Edit Profile avatars, so the photo
/// "flies" between the two screens.
const String kProfileAvatarHero = 'profile-avatar';

/// ✨ Profile photo with a slowly spinning Indigo ring + soft glow.
///
/// ```
///    ╭──────╮   ← sweep-gradient ring (rotates every 8 s)
///   │ (AA) │   ← AppAvatar (photo or initials)
///    ╰──────╯
/// ```
/// One AnimationController, stopped when "reduce motion" is on.
class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 96,
    this.onTap,
    this.heroTag = kProfileAvatarHero,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final VoidCallback? onTap;
  final String? heroTag;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final ring = s + 12;
    final gap = context.palette.surface;

    return Semantics(
      button: widget.onTap != null,
      label: 'Profile photo of ${widget.name}',
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: ring,
          height: ring,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Glow + spinning ring.
              RotationTransition(
                turns: _spin,
                child: Container(
                  width: ring,
                  height: ring,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const SweepGradient(
                      colors: [
                        AppColors.primary,
                        Color(0xFFA5B4FC),
                        Color(0xFFEEF2FF),
                        AppColors.primary,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.18),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: s + 5,
                height: s + 5,
                decoration: BoxDecoration(shape: BoxShape.circle, color: gap),
              ),
              AppAvatar(
                name: widget.name,
                imageUrl: widget.imageUrl,
                size: s,
                heroTag: widget.heroTag,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
