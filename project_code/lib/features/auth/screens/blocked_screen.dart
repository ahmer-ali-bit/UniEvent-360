import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';

/// Shown when an admin has deactivated the account (`isActive == false`).
/// The live profile listener moves the user out automatically if an admin
/// re-activates them.
///
/// ✨ Motion: shield pops in + shakes once, then soft red "alert" rings
/// keep pulsing out from behind it.
class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) {
      context.showToast('Could not open ${uri.path}', type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = context.select<AuthProvider, String?>((a) => a.user?.name);
    final reason = context.select<AuthProvider, String?>(
      (a) => a.user?.statusReason,
    );
    Widget icon = Container(
      width: 110,
      height: 110,
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.gpp_bad_rounded,
        size: 56,
        color: AppColors.error,
      ),
    );
    if (!AppMotion.reduced(context)) {
      icon = icon
          .animate()
          .scale(curve: Curves.elasticOut, duration: 900.ms)
          .then()
          .shakeX(hz: 4, amount: 3, duration: 400.ms);
    }

    return AuthLayout(
      canPop: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _PulseRings(child: icon)),
          const SizedBox(height: AppSpacing.xl),
          const AuthTitle(main: 'Account', soft: 'suspended.', center: true),
          AppSpacing.v8,
          Text(
            '${name == null ? 'Your' : '$name, your'} account has been '
            'deactivated by the university admin. If you think this is a '
            'mistake, please contact support.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          if (reason != null) ...[
            AppSpacing.v16,
            InfoBanner(
              title: 'Reason',
              message: reason,
              type: BannerType.error,
            ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.2),
          ],
          const SizedBox(height: AppSpacing.xxl),
          AppButton(
            label: 'Email Support',
            icon: Icons.mail_rounded,
            onPressed: () => _open(
              context,
              Uri(
                scheme: 'mailto',
                path: AppConfig.supportEmail,
                query: 'subject=UniEvent%20360%20account%20review',
              ),
            ),
          ),
          AppSpacing.v12,
          AppButton.outline(
            label: 'Call ${AppConfig.supportPhone}',
            icon: Icons.call_rounded,
            onPressed: () => _open(
              context,
              Uri(scheme: 'tel', path: AppConfig.supportPhone),
            ),
          ),
          AppSpacing.v16,
          Center(
            child: TextButton.icon(
              onPressed: () => context.read<AuthProvider>().signOut(),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign out'),
            ),
          ),
        ],
      ),
    );
  }
}

/// ✨ Red rings that grow and fade behind [child] (like an alert radar).
/// Turned off when the user prefers reduced motion.
class _PulseRings extends StatefulWidget {
  const _PulseRings({required this.child});
  final Widget child;

  @override
  State<_PulseRings> createState() => _PulseRingsState();
}

class _PulseRingsState extends State<_PulseRings>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      height: 170,
      child: CustomPaint(
        painter: _RingsPainter(_c),
        child: Center(child: widget.child),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.anim) : super(repaint: anim);
  final Animation<double> anim;

  @override
  void paint(Canvas canvas, Size size) {
    if (anim.value == 0) return;
    final center = size.center(Offset.zero);
    const start = 55.0; // icon radius
    final end = math.min(size.width, size.height) / 2;
    // Two rings, half a cycle apart.
    for (final phase in const [0.0, 0.5]) {
      final t = (anim.value + phase) % 1.0;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.error.withValues(alpha: 0.35 * (1 - t));
      canvas.drawCircle(center, start + (end - start) * t, paint);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => false;
}
