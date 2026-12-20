import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/router/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/extensions.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/widgets.dart';
import '../../providers/auth_provider.dart';

/// Shown to everyone (except Admin / Super Admin) while
/// `settings/public.maintenanceMode` is true.
///
/// No "refresh" polling is needed: the settings listener is live, so when
/// staff turn maintenance off, the router sends people back automatically.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final signedIn = context.select<AuthProvider, bool>(
      (a) => a.isAuthenticated,
    );
    final reduced = AppMotion.reduced(context);

    Widget gear = Container(
      width: 120,
      height: 120,
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.settings_rounded, color: Colors.white, size: 60),
    );
    if (!reduced) {
      gear = gear
          .animate(onPlay: (c) => c.repeat())
          .rotate(duration: 6.seconds);
    }

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: AppSpacing.pageAll,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - AppSpacing.page * 2,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppBreakpoints.formMaxWidth,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      gear,
                      const SizedBox(height: AppSpacing.xxl),
                      Text(
                        "We'll be right back",
                        textAlign: TextAlign.center,
                        style: AppTextStyles.h1.copyWith(color: p.textPrimary),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        '${AppConfig.appName} is getting an upgrade. This page will refresh by itself '
                        'as soon as we are back online.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      const InfoBanner(
                        message:
                            'Your tickets and bookings are safe. Nothing is lost during maintenance.',
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      if (signedIn)
                        AppButton.outline(
                          label: 'Sign out',
                          icon: Icons.logout_rounded,
                          onPressed: () =>
                              context.read<AuthProvider>().signOut(),
                        )
                      else
                        AppButton.text(
                          label: 'Staff sign in',
                          icon: Icons.admin_panel_settings_outlined,
                          onPressed: () => context.go(RouteNames.login),
                        ),
                    ],
                  ).animate().fadeIn(duration: AppMotion.of(context, AppMotion.slow)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
