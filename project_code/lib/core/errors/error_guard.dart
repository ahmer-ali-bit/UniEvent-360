import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../utils/logger.dart';

/// Global safety net (FINAL). Debug: full errors in the console.
/// Release: no red screen — a broken widget shows [FriendlyErrorBox] and
/// uncaught async errors are swallowed instead of killing the app.
abstract final class ErrorGuard {
  static void install() {
    FlutterError.onError = (details) {
      if (!kReleaseMode) FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = handleUncaught;
    if (kReleaseMode) {
      ErrorWidget.builder = (_) => const FriendlyErrorBox();
    }
  }

  /// Uncaught async error → logged (debug only), marked as handled.
  static bool handleUncaught(Object error, StackTrace stack) {
    AppLogger.e(
      'Uncaught error',
      error: error,
      stackTrace: stack,
      tag: 'ASYNC',
    );
    return true;
  }
}

/// Shown in place of a widget that failed to build (release builds).
/// Works without a Theme / Material / Directionality above it.
class FriendlyErrorBox extends StatelessWidget {
  const FriendlyErrorBox({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppColors.primaryLight,
        child: LayoutBuilder(
          builder: (context, c) {
            final tiny = c.maxHeight < 72 || c.maxWidth < 120;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.sentiment_dissatisfied_rounded,
                      color: AppColors.primary,
                      size: 28,
                    ),
                    if (!tiny) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Something went wrong here',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.lightTextPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Go back and try again.',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.lightTextSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
