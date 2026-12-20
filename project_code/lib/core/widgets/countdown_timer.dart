import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/formatters.dart';

/// Live countdown to [target] (ticks every second). Calls [onFinished] once.
class CountdownTimer extends StatefulWidget {
  const CountdownTimer({
    super.key,
    required this.target,
    this.style,
    this.prefix = '',
    this.onFinished,
    this.finishedText = '00:00:00',
    this.warnBelow = const Duration(minutes: 1),
  });

  final DateTime target;
  final TextStyle? style;
  final String prefix;
  final VoidCallback? onFinished;
  final String finishedText;

  /// Turns red when remaining time is below this.
  final Duration warnBelow;

  @override
  State<CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<CountdownTimer> {
  Timer? _timer;
  late Duration _left = _remaining();
  bool _done = false;

  Duration _remaining() => widget.target.difference(DateTime.now());

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didUpdateWidget(covariant CountdownTimer old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) {
      _done = false;
      _tick();
    }
  }

  void _tick() {
    if (!mounted) return;
    final left = _remaining();
    setState(() => _left = left);
    if (left.isNegative || left == Duration.zero) {
      if (!_done) {
        _done = true;
        widget.onFinished?.call();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finished = _left.isNegative || _left == Duration.zero;
    final warn = !finished && _left < widget.warnBelow;
    final base =
        widget.style ??
        AppTextStyles.title.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return Text(
      finished
          ? widget.finishedText
          : '${widget.prefix}${Formatters.countdown(_left)}',
      style: warn ? base.copyWith(color: AppColors.error) : base,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
