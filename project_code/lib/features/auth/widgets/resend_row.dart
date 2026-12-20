import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';

/// "Didn't receive the email? **Resend** (60s)".
/// The cooldown starts immediately (an email was just sent) and again
/// after every resend, so nobody can spam the free email quota.
class ResendRow extends StatefulWidget {
  const ResendRow({
    super.key,
    required this.onResend,
    this.cooldown = const Duration(seconds: 60),
    this.text = "Didn't receive the email?",
  });

  /// Returns true when the email was sent (starts a new cooldown).
  final Future<bool> Function() onResend;
  final Duration cooldown;
  final String text;

  @override
  State<ResendRow> createState() => _ResendRowState();
}

class _ResendRowState extends State<ResendRow> {
  Timer? _timer;
  late int _left = widget.cooldown.inSeconds;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    setState(() => _left = widget.cooldown.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  Future<void> _tap() async {
    if (_left > 0 || _sending) return;
    setState(() => _sending = true);
    final ok = await widget.onResend();
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ready = _left <= 0 && !_sending;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          widget.text,
          style: AppTextStyles.body.copyWith(color: p.textSecondary),
        ),
        TextButton(
          onPressed: ready ? _tap : null,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(48, 40),
          ),
          child: _sending
              ? const GooeyLoader(size: 32)
              : Text(
                  'Resend',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: ready ? AppColors.primary : p.textHint,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        // Countdown: a ring that empties + seconds that roll upwards.
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          child: _left > 0
              ? Row(
                  key: const ValueKey('t'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 16,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: _left / widget.cooldown.inSeconds),
                        duration: const Duration(seconds: 1),
                        builder: (_, v, _) => CircularProgressIndicator(
                          value: v,
                          strokeWidth: 2.2,
                          color: AppColors.primary,
                          backgroundColor: p.border,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.fast),
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.5),
                            end: Offset.zero,
                          ).animate(a),
                          child: c,
                        ),
                      ),
                      child: Text(
                        '${_left}s',
                        key: ValueKey(_left),
                        style: AppTextStyles.body.copyWith(
                          color: p.textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                )
              : const SizedBox.shrink(key: ValueKey('e')),
        ),
      ],
    );
  }
}
