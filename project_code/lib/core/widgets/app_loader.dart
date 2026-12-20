import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/gooey_loader.dart';

/// Centered circular spinner.
class AppLoader extends StatelessWidget {
  const AppLoader({super.key, this.size = 28, this.color, this.message});
  final double size;
  final Color? color;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: color ?? AppColors.primary,
            ),
          ),
          if (message != null) ...[
            AppSpacing.v12,
            Text(
              message!,
              style: AppTextStyles.body.copyWith(
                color: context.palette.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Dims the screen and blocks touches while [isLoading] (e.g. "Processing payment…").
/// The card in the middle shows the liquid [GooeyLoader] + the message.
class LoadingOverlay extends StatelessWidget {
  const LoadingOverlay({
    super.key,
    required this.isLoading,
    required this.child,
    this.message,
  });
  final bool isLoading;
  final Widget child;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        IgnorePointer(
          ignoring: !isLoading,
          child: AnimatedOpacity(
            opacity: isLoading ? 1 : 0,
            duration: AppMotion.of(context, AppMotion.fast),
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.35),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.xxl),
                  margin: const EdgeInsets.all(AppSpacing.xxl),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: AppRadius.brLg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const GooeyLoader(size: 64),
                      if (message != null) ...[
                        AppSpacing.v12,
                        Text(
                          message!,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: context.palette.textPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
