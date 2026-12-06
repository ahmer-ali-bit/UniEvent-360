import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../providers/auth_provider.dart';

/// Branded splash shown while the auth status is `unknown`
/// (Firebase restores the session + loads the profile behind it).
///
/// Animation story (one controller, ~1.6 s, plays once):
/// 1. Four event tickets fall from above one by one and land on a stack
///    (isometric 3-D look, small bounce on landing).
/// 2. When the last ticket lands, a little "burst" of rays pops above the
///    stack and turns into sparkles.
/// 3. "UniEvent 360" + tagline rise in; a thin progress line fills.
/// 4. The stack then floats gently until the app is ready.
///
/// If start-up takes too long (no internet), a Retry button replaces the
/// progress line.
class BootSplashScreen extends StatefulWidget {
  const BootSplashScreen({super.key});

  @override
  State<BootSplashScreen> createState() => _BootSplashScreenState();
}

class _BootSplashScreenState extends State<BootSplashScreen>
    with TickerProviderStateMixin {
  /// Drives tickets + burst + text (plays once).
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  /// Thin progress line under the text (fills once).
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _intro.value = 1;
      _progress.value = 1;
    } else {
      _intro.forward();
      _progress.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final failed = context.select<AuthProvider, bool>((a) => a.bootFailed);
    final size = MediaQuery.sizeOf(context);
    // Ticket width follows the screen, but stays sensible on tablets/web.
    final ticketW = (size.shortestSide * 0.5).clamp(150.0, 220.0);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1E1B8F), AppColors.primary, Color(0xFF6D5DF6)],
          ),
        ),
        child: Stack(
          children: [
            const _Glow(alignment: Alignment(-1.3, -1.0), size: 320),
            const _Glow(alignment: Alignment(1.4, 0.9), size: 260),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: c.maxHeight,
                      minWidth: c.maxWidth,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          const Spacer(flex: 3),
                          _TicketStack(intro: _intro, ticketWidth: ticketW),
                          AppSpacing.v32,
                          _Rise(
                            intro: _intro,
                            start: 0.18,
                            child: const _Title(),
                          ),
                          AppSpacing.v8,
                          _Rise(
                            intro: _intro,
                            start: 0.32,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xxl,
                              ),
                              child: Text(
                                'Smart Campus Events,\nSeamless Experiences',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.body.copyWith(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(flex: 3),
                          AnimatedSwitcher(
                            duration: AppMotion.normal,
                            child: failed
                                ? const _RetryBox(key: ValueKey('retry'))
                                : _ProgressLine(
                                    key: const ValueKey('line'),
                                    progress: _progress,
                                  ),
                          ),
                          AppSpacing.v16,
                          Text(
                            'Islamia University of Bahawalpur',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.caption.copyWith(
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Ticket stack ─────────────────────────

/// Four tickets that drop in and stack up, then a burst of rays.
class _TicketStack extends StatelessWidget {
  const _TicketStack({required this.intro, required this.ticketWidth});

  final AnimationController intro;
  final double ticketWidth;

  /// Bottom → top. Stub colour of each ticket.
  static const _stubColors = [
    Color(0xFF22C55E), // green
    AppColors.accent, // orange
    Color(0xFFA855F7), // purple
    Color(0xFF6366F1), // indigo (top ticket)
  ];

  /// Vertical gap between stacked tickets (the "thickness" you see).
  static const double _step = 9;

  @override
  Widget build(BuildContext context) {
    final w = ticketWidth;
    final h = w * 0.5;
    // After the isometric transform a ticket is ~0.95w wide and ~0.62w tall.
    final boxW = w * 1.25;
    final boxH = w * 0.62 + _step * 3 + w * 0.45; // + room for the burst

    Widget stack = SizedBox(
      width: boxW,
      height: boxH,
      child: AnimatedBuilder(
        animation: intro,
        builder: (context, _) {
          final t = intro.value;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // Soft shadow on the "floor" that grows as tickets land.
              // The fade goes into the shadow colour itself — an Opacity
              // widget over a lone blurred shadow makes iOS Impeller log
              // "SetInheritedOpacity … CanAcceptOpacity" errors in debug.
              Positioned(
                bottom: w * 0.08,
                child: Container(
                  width: w * 0.75,
                  height: w * 0.05,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(w),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFF0F0C4A,
                        ).withValues(alpha: 0.45 * _interval(t, 0.0, 0.3)),
                        blurRadius: 22,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
              for (var i = 0; i < _stubColors.length; i++)
                _fallingTicket(i, t, w, h),
              // Burst of rays above the top ticket.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: w * 0.55,
                child: CustomPaint(
                  painter: _BurstPainter(_interval(t, 0.62, 1.0)),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (!AppMotion.reduced(context)) {
      // Gentle float once everything has landed.
      stack = stack
          .animate(delay: 1600.ms, onPlay: (c) => c.repeat(reverse: true))
          .moveY(begin: 0, end: -6, duration: 1600.ms, curve: Curves.easeInOut);
    }
    return Semantics(label: 'Event tickets', child: stack);
  }

  /// Ticket [i] falls during its own slice of the timeline.
  Widget _fallingTicket(int i, double t, double w, double h) {
    final start = i * 0.12;
    final p = _interval(t, start, start + 0.30);
    if (p <= 0) return const SizedBox.shrink();

    // easeOutBack = falls, overshoots a little, settles (the "bounce").
    final fall = Curves.easeOutBack.transform(p);
    final dropFrom = -w * 1.1;
    final restBottom = w * 0.06 + i * _step;
    return Positioned(
      bottom: restBottom - dropFrom * (1 - fall),
      child: Opacity(
        opacity: (p * 3).clamp(0.0, 1.0),
        child: _IsoTicket(width: w, height: h, stub: _stubColors[i]),
      ),
    );
  }
}

/// A ticket drawn flat, then tilted into an isometric 3-D view:
/// rotate −30° and squash vertically (classic isometric trick).
class _IsoTicket extends StatelessWidget {
  const _IsoTicket({
    required this.width,
    required this.height,
    required this.stub,
  });

  final double width;
  final double height;
  final Color stub;

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.diagonal3Values(1, 0.58, 1)..rotateZ(-math.pi / 6);
    return SizedBox(
      width: width * 1.2,
      height: width * 0.62,
      child: Center(
        child: Transform(
          alignment: Alignment.center,
          transform: matrix,
          child: CustomPaint(
            size: Size(width, height),
            painter: _TicketPainter(stub),
          ),
        ),
      ),
    );
  }
}

/// Ticket shape: rounded card with two half-circle notches at the
/// perforation, a coloured stub on the left, dashed tear line, two "text"
/// bars and a tiny QR block on the right. A darker copy underneath gives
/// it thickness.
class _TicketPainter extends CustomPainter {
  _TicketPainter(this.stub);
  final Color stub;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cut = w * 0.32; // perforation x
    final notch = h * 0.13;
    final shape = _shape(size, cut, notch);

    // Thickness (edge) + main face.
    canvas.drawPath(
      shape.shift(const Offset(0, 5)),
      Paint()..color = Color.lerp(stub, Colors.black, 0.45)!,
    );
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.drawRect(Rect.fromLTWH(0, 0, cut, h), Paint()..color = stub);
    canvas.restore();

    // Dashed tear line.
    final dash = Paint()
      ..color = stub.withValues(alpha: 0.5)
      ..strokeWidth = 1.6;
    for (var y = notch + 4; y < h - notch - 4; y += 7) {
      canvas.drawLine(Offset(cut, y), Offset(cut, y + 3.5), dash);
    }

    // Star on the stub.
    final star = Paint()..color = Colors.white.withValues(alpha: 0.9);
    canvas.drawCircle(Offset(cut / 2, h / 2), h * 0.14, star);
    canvas.drawCircle(Offset(cut / 2, h / 2), h * 0.07, Paint()..color = stub);

    // "Text" bars.
    final bar = Paint()..color = const Color(0xFFCBD5E1);
    final x0 = cut + w * 0.08;
    RRect pill(double x, double y, double bw, double bh) =>
        RRect.fromLTRBR(x, y, x + bw, y + bh, Radius.circular(bh / 2));
    canvas
      ..drawRRect(
        pill(x0, h * 0.26, w * 0.30, h * 0.09),
        Paint()..color = const Color(0xFF1E1B4B),
      )
      ..drawRRect(pill(x0, h * 0.45, w * 0.22, h * 0.07), bar)
      ..drawRRect(pill(x0, h * 0.62, w * 0.16, h * 0.07), bar);

    // Mini QR block.
    final q = h * 0.36;
    final qx = w - q - w * 0.07;
    final qy = (h - q) / 2;
    final qr = Paint()..color = const Color(0xFF1E1B4B);
    final cell = q / 5;
    const on = [0, 1, 4, 5, 7, 9, 12, 14, 15, 17, 19, 20, 21, 23, 24];
    for (final k in on) {
      canvas.drawRect(
        Rect.fromLTWH(qx + (k % 5) * cell, qy + (k ~/ 5) * cell, cell, cell),
        qr,
      );
    }
  }

  Path _shape(Size s, double cut, double notch) {
    final r = Radius.circular(s.height * 0.14);
    final body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, r));
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(cut, 0), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(cut, s.height), radius: notch));
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  bool shouldRepaint(_TicketPainter old) => old.stub != stub;
}

/// Rays shoot out above the stack, shrink into dots and fade away.
class _BurstPainter extends CustomPainter {
  _BurstPainter(this.p);
  final double p; // 0 → 1

  @override
  void paint(Canvas canvas, Size size) {
    if (p <= 0 || p >= 1) return;
    final origin = Offset(size.width / 2, size.height * 1.05);
    final out = Curves.easeOutCubic.transform(p);
    final inner = size.height * (0.35 + 0.45 * out);
    final length = size.height * 0.22 * (1 - p); // shrinks → becomes a dot
    final fade = p < 0.7 ? 1.0 : (1 - (p - 0.7) / 0.3);
    const colors = [AppColors.accent, Color(0xFFFDE68A), Color(0xFFA5B4FC)];

    for (var i = 0; i < 7; i++) {
      final a = -math.pi + math.pi * (i + 1) / 8; // fan from left to right
      final dir = Offset(math.cos(a), math.sin(a));
      final paint = Paint()
        ..color = colors[i % 3].withValues(alpha: fade)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        origin + dir * inner,
        origin + dir * (inner + length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.p != p;
}

// ───────────────────────── Text + progress ─────────────────────────

/// Fades + slides its child up during [start] … start + 0.35 of the intro.
class _Rise extends StatelessWidget {
  const _Rise({required this.intro, required this.start, required this.child});

  final Animation<double> intro;
  final double start;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: intro,
      child: child,
      builder: (context, child) {
        final v = AppMotion.enter.transform(
          _interval(intro.value, start, start + 0.35),
        );
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - v)),
            child: child,
          ),
        );
      },
    );
  }
}

/// "UniEvent" white + "360" in light indigo, like the design.
class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) {
    final name = AppConfig.appName; // "UniEvent 360"
    final split = name.lastIndexOf(' ');
    final first = split > 0 ? name.substring(0, split) : name;
    final last = split > 0 ? name.substring(split) : '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: first),
              TextSpan(
                text: last,
                style: const TextStyle(color: Color(0xFFA5B4FC)),
              ),
              const TextSpan(
                text: '.',
                style: TextStyle(color: AppColors.accent),
              ),
            ],
          ),
          textAlign: TextAlign.center,
          style: AppTextStyles.display.copyWith(
            color: Colors.white,
            fontSize: 34,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}

/// Thin rounded line that fills left → right (like the reference video).
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({super.key, required this.progress});
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, _) {
          final v = Curves.easeInOutCubic.transform(progress.value);
          return Container(
            width: 72,
            height: 4,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(2),
            ),
            child: FractionallySizedBox(
              widthFactor: 0.06 + 0.94 * v,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.6),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Big blurred light spot in the background.
class _Glow extends StatelessWidget {
  const _Glow({required this.alignment, required this.size});
  final Alignment alignment;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown after `bootTimeout` when start-up is stuck (usually offline).
class _RetryBox extends StatelessWidget {
  const _RetryBox({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Taking longer than usual.\nCheck your internet connection.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: Colors.white),
          ),
          AppSpacing.v16,
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primary,
              minimumSize: const Size(160, 48),
            ),
            onPressed: () => context.read<AuthProvider>().retryBoot(),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

/// Maps [t] into 0…1 inside the window [a, b] (clamped outside).
double _interval(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);
