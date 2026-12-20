import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/roll_number_parser.dart';

/// Live card under the email field. It reads the roll number straight
/// from the email, so students never type it separately:
///
/// * `s23binft1m01017@iub.edu.pk` → ✓ IUB Student · S23BINFT1M01017 ·
///   BS Information Technology · Faculty · Spring 2023 · Morning
/// * anything else → small grey tip (the field itself shows red errors
///   like "Only IUB university emails can sign up").
///
/// ✨ Motion: the card grows open, the ✓ badge pops with a bounce, and the
/// detail chips slide in one after another (all off with Reduce Motion).
class IubEmailDetectCard extends StatelessWidget {
  const IubEmailDetectCard({super.key, required this.email});

  /// Listen to the email field's controller.
  final ValueListenable<TextEditingValue> email;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: email,
      builder: (context, v, _) => IubEmailDetectView(email: v.text),
    );
  }
}

/// Same card for a fixed email (e.g. the locked email on Complete profile).
class IubEmailDetectView extends StatelessWidget {
  const IubEmailDetectView({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final info = RollNumberParser.fromEmail(email);

    // Errors (not an IUB email, no roll number, unknown program) are shown
    // by the field's own validator in red, so the card never repeats them.
    final Widget child = (info != null && info.program != null)
        ? _StudentCard(key: ValueKey(info.normalized), info: info)
        : _Hint(
            key: const ValueKey('tip'),
            icon: Icons.auto_awesome_rounded,
            color: p.textSecondary,
            text:
                'Use your IUB email (rollnumber@iub.edu.pk) — roll number & '
                'department are detected automatically.',
          );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.normal),
        switchInCurve: AppMotion.enter,
        switchOutCurve: AppMotion.exit,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SizeTransition(
            sizeFactor: a,
            alignment: Alignment.topCenter,
            child: c,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({super.key, required this.info});
  final RollNumberInfo info;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final program = info.program!;
    final reduced = AppMotion.reduced(context);
    final chips = <(IconData, String)>[
      (Icons.school_outlined, program.name),
      (Icons.account_balance_outlined, program.department.name),
      (Icons.apartment_rounded, program.department.facultyName),
      (Icons.event_outlined, info.sessionLabel),
      (
        info.shiftCode == 'M'
            ? Icons.wb_sunny_outlined
            : Icons.nights_stay_outlined,
        '${info.shift} shift',
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.successSoft, p.primarySoft],
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // ✓ badge pops in: small → full size with a bounce.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: reduced ? 1 : 0, end: 1),
                duration: AppMotion.of(
                  context,
                  const Duration(milliseconds: 700),
                ),
                curve: Curves.elasticOut,
                builder: (_, v, child) =>
                    Transform.scale(scale: 0.4 + 0.6 * v, child: child),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'IUB Student detected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        info.normalized,
                        maxLines: 1,
                        style: AppTextStyles.title.copyWith(
                          color: p.textPrimary,
                          letterSpacing: 1.2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.v12,
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (var i = 0; i < chips.length; i++)
                _ChipIn(
                  index: i,
                  reduced: reduced,
                  child: _InfoChip(icon: chips[i].$1, text: chips[i].$2),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Slides + fades a chip in after a small per-index delay.
class _ChipIn extends StatelessWidget {
  const _ChipIn({
    required this.index,
    required this.reduced,
    required this.child,
  });

  final int index;
  final bool reduced;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduced) return child;
    const step = 70;
    final total = 260 + step * index;
    final start = (step * index) / total;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, t, child) {
        final v = Curves.easeOutCubic.transform(
          ((t - start) / (1 - start)).clamp(0.0, 1.0),
        );
        return FractionalTranslation(
          translation: Offset(0, 0.4 * (1 - v)),
          child: Opacity(opacity: v, child: child),
        );
      },
      child: child,
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: color),
        ),
        AppSpacing.h8,
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.caption.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
