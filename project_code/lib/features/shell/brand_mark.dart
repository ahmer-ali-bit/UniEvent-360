import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/extensions.dart';

/// The UniEvent 360 logo mark: gradient rounded square + ticket icon.
/// Used in the sidebar, rail, splash and maintenance screens.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 40,
    this.showName = false,
    this.glow = false,
    this.nameColor,
  });

  final double size;
  final bool showName;
  final bool glow;

  /// Name colour (default: primary text). White on dark navigation.
  final Color? nameColor;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: glow ? AppShadows.primaryGlow : null,
      ),
      child: Icon(
        Icons.confirmation_number_rounded,
        color: Colors.white,
        size: size * 0.55,
      ),
    );
    if (!showName) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: size * 0.3),
        Flexible(
          child: Text(
            AppConfig.appName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.title.copyWith(
              color: nameColor ?? context.palette.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
