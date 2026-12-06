import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// The gradient "hero" card at the top of the Login screen (phone/tablet).
///
/// ```
/// ┌──────────────────────────────────────────┐
/// │ [🎟] UniEvent 360             🎓  ⚑  ✦   │
/// │      IUB · Smart Campus Events   /▔▔▔\      │  ← campus scene
/// │                                  ║║║║║     │
/// │ ( 🌙 Good evening )                       │
/// └──────────────────────────────────────────┘
/// ```
/// ✨ Motion (ONE controller drives everything = cheap):
/// * card pops in, then a soft light sweep crosses it every few seconds;
/// * campus scene on the right: the flag waves, a graduation cap floats
///   and tilts, sparkles twinkle;
/// * background bubbles slowly drift;
/// * tap the logo → it spins 360° with a little haptic.
/// Reduce-motion → everything stays still.
class LoginHero extends StatefulWidget {
  const LoginHero({super.key, this.now});

  /// Only for tests; normally the device clock (PK time on the phone).
  final DateTime? now;

  static const double height = 164;

  /// Greeting by the hour: morning / afternoon / evening / night.
  static (String, IconData) greetingFor(DateTime t) {
    final h = t.hour;
    if (h >= 5 && h < 12) return ('Good morning', Icons.wb_sunny_rounded);
    if (h >= 12 && h < 17) return ('Good afternoon', Icons.light_mode_rounded);
    if (h >= 17 && h < 21) return ('Good evening', Icons.wb_twilight_rounded);
    return ('Good night', Icons.nights_stay_rounded);
  }

  @override
  State<LoginHero> createState() => _LoginHeroState();
}

class _LoginHeroState extends State<LoginHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  int _spins = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  void _spinLogo() {
    if (AppMotion.reduced(context)) return;
    HapticFeedback.lightImpact();
    setState(() => _spins++);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final (greeting, greetIcon) = LoginHero.greetingFor(
      widget.now ?? DateTime.now(),
    );

    final card = LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        // Narrow phones (≤ 330 px) hide the campus art so text never clips.
        final showArt = w >= 330;
        return Container(
          height: LoginHero.height,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF4F46E5), Color(0xFF6D28D9), Color(0xFF7C3AED)],
            ),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            // Soft purple glow that sits under the card (wide + blurred).
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF6D28D9).withValues(alpha: 0.30),
                blurRadius: 30,
                spreadRadius: -8,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: AnimatedBuilder(
              animation: _loop,
              builder: (context, child) {
                final t = _loop.value; // 0 → 1 every 6 s
                final wave = math.sin(t * 2 * math.pi);
                return Stack(
                  children: [
                    // Drifting bubbles.
                    _Bubble(
                      size: 150,
                      left: w - 110 + wave * 6,
                      top: -60 + wave * 4,
                      alpha: 0.08,
                    ),
                    _Bubble(
                      size: 90,
                      left: -30 - wave * 5,
                      top: LoginHero.height - 50,
                      alpha: 0.07,
                    ),
                    _Bubble(
                      size: 14,
                      left: w * 0.52,
                      top: 26 - wave * 6,
                      alpha: 0.22,
                    ),
                    // Dotted grid in the corner (static detail).
                    const Positioned(right: 14, bottom: 12, child: _DotGrid()),
                    if (showArt)
                      Positioned(
                        right: 16,
                        top: 0,
                        bottom: 0,
                        child: _CampusArt(t: t, reduced: reduced),
                      ),
                    // Light sweep: crosses during the first 22% of each loop.
                    if (!reduced && t < 0.22)
                      Positioned(
                        top: -40,
                        bottom: -40,
                        left: -120 + (w + 240) * (t / 0.22),
                        child: Transform.rotate(
                          angle: 0.35,
                          child: Container(
                            width: 70,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0),
                                  Colors.white.withValues(alpha: 0.16),
                                  Colors.white.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    child!,
                  ],
                );
              },
              // Text content does not rebuild every frame.
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.xl,
                  showArt ? 132 : AppSpacing.xl,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _GlassLogo(spins: _spins, onTap: _spinLogo),
                        AppSpacing.h12,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  AppConfig.appName,
                                  maxLines: 1,
                                  style: AppTextStyles.h3.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'IUB · Smart Campus Events',
                                  maxLines: 1,
                                  style: AppTextStyles.caption.copyWith(
                                    color: Colors.white.withValues(alpha: 0.82),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    _GreetingPill(text: greeting, icon: greetIcon),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    if (reduced) return card;
    return card
        .animate()
        .fadeIn(duration: AppMotion.slow)
        .scale(
          begin: const Offset(0.94, 0.94),
          end: const Offset(1, 1),
          duration: AppMotion.slow,
          curve: Curves.easeOutBack,
        );
  }
}

// ───────────────────────────── Pieces ─────────────────────────────

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.size,
    required this.left,
    required this.top,
    required this.alpha,
  });

  final double size;
  final double left;
  final double top;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: alpha),
          ),
        ),
      ),
    );
  }
}

/// 4×3 tiny dots — a subtle "designed" texture in the corner.
class _DotGrid extends StatelessWidget {
  const _DotGrid();

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 3,
      height: 3,
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.28),
      ),
    );
    return IgnorePointer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          3,
          (_) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [dot, dot, dot, dot],
          ),
        ),
      ),
    );
  }
}

/// White frosted logo tile; spins a full turn on every tap.
class _GlassLogo extends StatelessWidget {
  const _GlassLogo({required this.spins, required this.onTap});
  final int spins;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${AppConfig.appName} logo',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedRotation(
          turns: spins.toDouble(),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutBack,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            ),
            child: const Icon(
              Icons.confirmation_number_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        ),
      ),
    );
  }
}

/// "🌙 Good evening" glass pill; the icon fades/rotates in.
class _GreetingPill extends StatelessWidget {
  const _GreetingPill({required this.text, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    Widget iconW = Icon(icon, size: 16, color: const Color(0xFFFDE68A));
    if (!AppMotion.reduced(context)) {
      iconW = iconW
          .animate(delay: 500.ms)
          .rotate(
            begin: -0.25,
            end: 0,
            duration: 600.ms,
            curve: Curves.easeOutBack,
          )
          .fadeIn(duration: 400.ms);
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconW,
            const SizedBox(width: 6),
            Text(
              text,
              style: AppTextStyles.label.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated campus scene: a classical university building with a waving
/// flag, a graduation cap that floats and tilts above it, and twinkling
/// sparkles. Everything is driven by the hero's single loop ([t]).
class _CampusArt extends StatelessWidget {
  const _CampusArt({required this.t, required this.reduced});

  /// 0 → 1 loop progress from the hero controller.
  final double t;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final wave = reduced ? 0.0 : math.sin(t * 2 * math.pi);
    double twinkle(double phase) => reduced
        ? 0.7
        : 0.35 + 0.65 * (0.5 + 0.5 * math.sin((t + phase) * 4 * math.pi));
    return IgnorePointer(
      child: SizedBox(
        width: 112,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              height: 104,
              child: CustomPaint(painter: _CampusPainter(wave: wave)),
            ),
            // Graduation cap: floats up/down and tilts.
            Positioned(
              left: 2,
              top: 14 + wave * 5,
              child: Transform.rotate(
                angle: -0.22 + wave * 0.12,
                child: const Icon(
                  Icons.school_rounded,
                  size: 30,
                  color: Color(0xFFFDE68A),
                  shadows: [Shadow(color: Color(0x551E1B4B), blurRadius: 8)],
                ),
              ),
            ),
            Positioned(
              right: 0,
              top: 22,
              child: Opacity(
                opacity: twinkle(0),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
            Positioned(
              left: 40,
              top: 6,
              child: Opacity(
                opacity: twinkle(0.33),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 10,
                  color: Color(0xFFFDE68A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Classical faculty building (pediment, 4 columns, arched door, steps)
/// with a flag on top whose cloth waves with [wave].
class _CampusPainter extends CustomPainter {
  const _CampusPainter({required this.wave});

  /// −1 … 1.
  final double wave;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final white = Paint()..color = Colors.white;
    final frost = Paint()..color = Colors.white.withValues(alpha: 0.30);
    final ink = Paint()..color = AppColors.primary;

    // Geometry (relative to the box).
    final roofY = h * 0.30; // bottom of the pediment
    final beamB = roofY + 7; // bottom of the beam
    final stepT = h - 12; // top of the steps
    final apex = Offset(w / 2, h * 0.08);

    // Soft shadow under the whole building.
    final silhouette = Path()
      ..moveTo(4, h)
      ..lineTo(4, stepT)
      ..lineTo(10, stepT)
      ..lineTo(10, roofY)
      ..lineTo(apex.dx, apex.dy)
      ..lineTo(w - 10, roofY)
      ..lineTo(w - 10, stepT)
      ..lineTo(w - 4, stepT)
      ..lineTo(w - 4, h)
      ..close();
    canvas.drawShadow(silhouette, const Color(0xFF1E1B4B), 8, false);

    // Flag pole + waving cloth.
    final poleTop = Offset(apex.dx, apex.dy - 20);
    canvas.drawLine(
      apex,
      poleTop,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    const fw = 18.0;
    final flag = Path()
      ..moveTo(poleTop.dx, poleTop.dy)
      ..quadraticBezierTo(
        poleTop.dx + fw / 2,
        poleTop.dy - 3 * wave,
        poleTop.dx + fw,
        poleTop.dy + 1 + 2 * wave,
      )
      ..lineTo(poleTop.dx + fw, poleTop.dy + 10 + 2 * wave)
      ..quadraticBezierTo(
        poleTop.dx + fw / 2,
        poleTop.dy + 9 - 3 * wave,
        poleTop.dx,
        poleTop.dy + 10,
      )
      ..close();
    canvas.drawPath(flag, Paint()..color = AppColors.accent);

    // Back wall (frosted) behind the columns.
    canvas.drawRect(Rect.fromLTRB(14, beamB, w - 14, stepT), frost);

    // Pediment + beam.
    final roof = Path()
      ..moveTo(8, roofY)
      ..lineTo(apex.dx, apex.dy)
      ..lineTo(w - 8, roofY)
      ..close();
    canvas.drawPath(roof, white);
    canvas.drawRect(Rect.fromLTRB(10, roofY, w - 10, beamB), white);
    // Emblem in the pediment.
    canvas.drawCircle(Offset(apex.dx, roofY - 7), 4, ink);

    // Four columns.
    const colW = 7.0;
    const left = 18.0;
    final right = w - 18 - colW;
    for (var i = 0; i < 4; i++) {
      final x = left + (right - left) * i / 3;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, beamB, colW, stepT - beamB),
          const Radius.circular(1.5),
        ),
        white,
      );
    }

    // Arched door between the middle columns (warm light inside).
    const doorW = 12.0;
    final doorH = (stepT - beamB) * 0.55;
    final door = RRect.fromRectAndCorners(
      Rect.fromLTWH(w / 2 - doorW / 2, stepT - doorH, doorW, doorH),
      topLeft: const Radius.circular(6),
      topRight: const Radius.circular(6),
    );
    canvas.drawRRect(door, Paint()..color = const Color(0xFFFDE68A));

    // Two steps.
    canvas.drawRect(Rect.fromLTRB(10, stepT, w - 10, stepT + 6), white);
    canvas.drawRect(Rect.fromLTRB(4, stepT + 6, w - 4, h), white);
  }

  @override
  bool shouldRepaint(_CampusPainter old) => old.wave != wave;
}
