import 'package:material_ui/material_ui.dart';

import '../../theme/app_motion.dart';

/// Counts up from the previous value to [value] (dashboard stats).
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.formatter,
    this.duration = const Duration(milliseconds: 600),
    this.prefix = '',
    this.suffix = '',
    this.textAlign,
  });

  final num value;
  final TextStyle? style;

  /// Custom formatting (e.g. `Formatters.compact`). Default: integer.
  final String Function(num value)? formatter;
  final Duration duration;
  final String prefix;
  final String suffix;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final fmt = formatter ?? (num v) => v.round().toString();
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: AppMotion.of(context, duration),
      curve: AppMotion.enter,
      builder: (context, v, _) => Text(
        '$prefix${fmt(v)}$suffix',
        style: style,
        textAlign: textAlign,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
