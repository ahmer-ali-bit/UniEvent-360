import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/utils/extensions.dart';

/// Gently floats [child] up and down forever (off when reduce-motion is on).
class _Float extends StatelessWidget {
  const _Float({required this.child, this.dy = 6, this.ms = 2200});
  final Widget child;
  final double dy;
  final int ms;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return child
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .moveY(
          begin: -dy / 2,
          end: dy / 2,
          duration: ms.ms,
          curve: Curves.easeInOut,
        );
  }
}

/// Soft circle backdrop used behind every illustration.
class _Halo extends StatelessWidget {
  const _Halo({required this.size, required this.child});
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.palette.primarySoft;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size * 0.92,
            height: size * 0.92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)]),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

/// Envelope with a coloured "M" letter + paper planes (Verify Email /
/// Reset link sent screens).
class MailIllustration extends StatelessWidget {
  const MailIllustration({super.key, this.size = 150, this.success = false});
  final double size;

  /// Shows a green tick badge instead of the plain envelope.
  final bool success;

  @override
  Widget build(BuildContext context) {
    final s = size;
    return _Halo(
          size: s,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned(
                left: s * 0.02,
                top: s * 0.18,
                child: _Float(
                  dy: 8,
                  ms: 2600,
                  child: Transform.rotate(
                    angle: -0.4,
                    child: Icon(
                      Icons.send_rounded,
                      size: s * 0.14,
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: s * 0.02,
                top: s * 0.08,
                child: _Float(
                  dy: 6,
                  ms: 2000,
                  child: Transform.rotate(
                    angle: 0.5,
                    child: Icon(
                      Icons.send_rounded,
                      size: s * 0.11,
                      color: AppColors.accent.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              ),
              _Float(
                child: SizedBox(
                  width: s * 0.62,
                  height: s * 0.5,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            boxShadow: AppShadows.elevated(
                              Theme.of(context).brightness,
                            ),
                          ),
                          child: CustomPaint(painter: _EnvelopePainter()),
                        ),
                      ),
                      Positioned(
                        right: -s * 0.06,
                        bottom: -s * 0.06,
                        child: AnimatedSwitcher(
                          duration: AppMotion.normal,
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: Container(
                            key: ValueKey(success),
                            width: s * 0.2,
                            height: s * 0.2,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: success
                                  ? AppColors.success
                                  : AppColors.accent,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                            child: Icon(
                              success
                                  ? Icons.check_rounded
                                  : Icons.mark_email_unread_rounded,
                              color: Colors.white,
                              size: s * 0.1,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        )
        .animate()
        .fadeIn(duration: AppMotion.slow)
        .scale(begin: const Offset(0.85, 0.85), curve: Curves.easeOutBack);
  }
}

class _EnvelopePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(12),
    );
    canvas.save();
    canvas.clipRRect(r);
    // Body.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF93A5F5),
    );
    // Letter peeking out.
    final letter = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.08, w * 0.72, h * 0.7),
      const Radius.circular(6),
    );
    canvas.drawRRect(letter, Paint()..color = Colors.white);
    // Coloured "M".
    final m = Path()
      ..moveTo(w * 0.27, h * 0.56)
      ..lineTo(w * 0.27, h * 0.24)
      ..lineTo(w * 0.5, h * 0.42)
      ..lineTo(w * 0.73, h * 0.24)
      ..lineTo(w * 0.73, h * 0.56);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = const LinearGradient(
        colors: [
          Color(0xFF4285F4),
          Color(0xFFEA4335),
          Color(0xFFFBBC05),
          Color(0xFF34A853),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(m, stroke);
    // Front flaps.
    final front = Path()
      ..moveTo(0, h * 0.35)
      ..lineTo(w * 0.5, h * 0.72)
      ..lineTo(w, h * 0.35)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(front, Paint()..color = const Color(0xFF6D83F2));
    final v = Path()
      ..moveTo(0, h)
      ..lineTo(w * 0.5, h * 0.62)
      ..lineTo(w, h);
    canvas.drawPath(
      v,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The 3 onboarding pictures, built from shapes + icons (no image files).
enum OnboardingArtKind { discover, scan, community }

class OnboardingArt extends StatelessWidget {
  const OnboardingArt({super.key, required this.kind, this.size = 240});
  final OnboardingArtKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return switch (kind) {
      OnboardingArtKind.discover => _DiscoverArt(size: size),
      OnboardingArtKind.scan => _ScanArt(size: size),
      OnboardingArtKind.community => _CommunityArt(size: size),
    };
  }
}

Widget _chip(BuildContext context, IconData icon, Color color, double s) {
  return Container(
    width: s,
    height: s,
    decoration: BoxDecoration(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(s * 0.3),
      boxShadow: AppShadows.elevated(Theme.of(context).brightness),
    ),
    child: Icon(icon, color: color, size: s * 0.55),
  );
}

class _DiscoverArt extends StatelessWidget {
  const _DiscoverArt({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = size;
    final p = context.palette;
    Widget card(String title, String sub, Color color, IconData icon) =>
        Container(
          width: s * 0.62,
          padding: EdgeInsets.all(s * 0.035),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            boxShadow: AppShadows.elevated(Theme.of(context).brightness),
          ),
          child: Row(
            children: [
              Container(
                width: s * 0.15,
                height: s * 0.15,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color, color.withValues(alpha: 0.6)],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, color: Colors.white, size: s * 0.08),
              ),
              SizedBox(width: s * 0.04),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: s * 0.05,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    SizedBox(height: s * 0.01),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: s * 0.04,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

    return _Halo(
      size: s,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: s * 0.2,
            child: Transform.rotate(
              angle: -0.05,
              child: card(
                'Music Fest',
                'Fri · Main Lawn',
                AppColors.primary,
                Icons.music_note_rounded,
              ),
            ).animate().fadeIn(delay: 100.ms).slideX(begin: -0.2),
          ),
          Positioned(
            top: s * 0.44,
            child: Transform.rotate(
              angle: 0.04,
              child: card(
                'Tech Talk',
                'Mon · IT Dept',
                AppColors.accent,
                Icons.memory_rounded,
              ),
            ).animate().fadeIn(delay: 250.ms).slideX(begin: 0.2),
          ),
          Positioned(
            right: s * 0.06,
            top: s * 0.04,
            child: _Float(
              child: _chip(
                context,
                Icons.location_on_rounded,
                AppColors.error,
                s * 0.16,
              ),
            ),
          ),
          Positioned(
            left: s * 0.04,
            bottom: s * 0.1,
            child: _Float(
              ms: 2600,
              child: _chip(
                context,
                Icons.calendar_month_rounded,
                AppColors.primary,
                s * 0.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanArt extends StatelessWidget {
  const _ScanArt({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = size;
    final reduced = AppMotion.reduced(context);
    Widget scanLine = Container(
      height: 2.5,
      width: s * 0.26,
      decoration: BoxDecoration(
        color: AppColors.accent,
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.6),
            blurRadius: 8,
          ),
        ],
      ),
    );
    if (!reduced) {
      scanLine = scanLine
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .moveY(
            begin: -s * 0.12,
            end: s * 0.12,
            duration: 1400.ms,
            curve: Curves.easeInOut,
          );
    }
    return _Halo(
      size: s,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          _Float(
            child: Container(
              width: s * 0.42,
              height: s * 0.74,
              padding: EdgeInsets.all(s * 0.025),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1B4B),
                borderRadius: BorderRadius.circular(s * 0.07),
                boxShadow: AppShadows.elevated(Theme.of(context).brightness),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(s * 0.05),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size.square(s * 0.26),
                      painter: _QrPainter(),
                    ),
                    scanLine,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: s * 0.17,
            bottom: s * 0.16,
            child:
                Container(
                      width: s * 0.16,
                      height: s * 0.16,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: s * 0.09,
                      ),
                    )
                    .animate(delay: 500.ms)
                    .scale(curve: Curves.elasticOut, duration: 900.ms),
          ),
          Positioned(
            left: s * 0.08,
            top: s * 0.14,
            child: _Float(
              ms: 2600,
              child: _chip(
                context,
                Icons.confirmation_number_rounded,
                AppColors.accent,
                s * 0.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A fake but convincing QR pattern (deterministic so it never flickers).
class _QrPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const n = 21;
    final cell = size.width / n;
    final dark = Paint()..color = const Color(0xFF1E1B4B);
    final rnd = math.Random(360);
    bool finder(int x, int y) =>
        (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (finder(x, y)) continue;
        if (rnd.nextBool()) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), dark);
        }
      }
    }
    void eye(double ox, double oy) {
      canvas.drawRect(Rect.fromLTWH(ox, oy, cell * 7, cell * 7), dark);
      canvas.drawRect(
        Rect.fromLTWH(ox + cell, oy + cell, cell * 5, cell * 5),
        Paint()..color = Colors.white,
      );
      canvas.drawRect(
        Rect.fromLTWH(ox + cell * 2, oy + cell * 2, cell * 3, cell * 3),
        dark,
      );
    }

    eye(0, 0);
    eye(size.width - cell * 7, 0);
    eye(0, size.height - cell * 7);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CommunityArt extends StatelessWidget {
  const _CommunityArt({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = size;
    Widget person(Color c, double d, String initials) => Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [c, c.withValues(alpha: 0.65)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: AppShadows.elevated(Theme.of(context).brightness),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: d * 0.32,
        ),
      ),
    );
    return _Halo(
      size: s,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: s * 0.12,
            top: s * 0.36,
            child: person(
              AppColors.accent,
              s * 0.24,
              'SA',
            ).animate().fadeIn(delay: 100.ms).scale(),
          ),
          Positioned(
            right: s * 0.12,
            top: s * 0.36,
            child: person(
              const Color(0xFF0EA5E9),
              s * 0.24,
              'HK',
            ).animate().fadeIn(delay: 200.ms).scale(),
          ),
          Positioned(
            top: s * 0.26,
            child: person(
              AppColors.primary,
              s * 0.32,
              'AA',
            ).animate().fadeIn().scale(),
          ),
          Positioned(
            top: s * 0.06,
            right: s * 0.2,
            child: _Float(
              child: _chip(
                context,
                Icons.chat_bubble_rounded,
                AppColors.primary,
                s * 0.15,
              ),
            ),
          ),
          Positioned(
            top: s * 0.12,
            left: s * 0.16,
            child: _Float(
              ms: 2700,
              child: _chip(
                context,
                Icons.favorite_rounded,
                AppColors.error,
                s * 0.13,
              ),
            ),
          ),
          Positioned(
            bottom: s * 0.12,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: s * 0.05,
                vertical: s * 0.025,
              ),
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(99),
                boxShadow: AppShadows.elevated(Theme.of(context).brightness),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.groups_rounded,
                    color: AppColors.success,
                    size: s * 0.07,
                  ),
                  SizedBox(width: s * 0.02),
                  Text(
                    '+120 going',
                    style: TextStyle(
                      fontSize: s * 0.05,
                      fontWeight: FontWeight.w700,
                      color: context.palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.4),
          ),
        ],
      ),
    );
  }
}
