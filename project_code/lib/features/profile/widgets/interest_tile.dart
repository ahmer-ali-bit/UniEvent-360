import 'package:material_ui/material_ui.dart';

import '../../../core/constants/interest_tags.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';

/// ✨ One square interest card.
///
/// Selected → purple gradient fill, white icon, check badge pops in with
/// an elastic bounce; the whole tile does a quick "pop" (scale 1 → 1.06 → 1).
class InterestTile extends StatefulWidget {
  const InterestTile({
    super.key,
    required this.tag,
    required this.selected,
    required this.onTap,
  });

  final InterestTag tag;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<InterestTile> createState() => _InterestTileState();
}

class _InterestTileState extends State<InterestTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  bool _hover = false;

  @override
  void didUpdateWidget(InterestTile old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected && !AppMotion.reduced(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = widget.selected;
    final d = AppMotion.of(context, AppMotion.normal);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(
        button: true,
        selected: on,
        label: widget.tag.label,
        excludeSemantics: true,
        child: AppPressable(
          onTap: widget.onTap,
          scale: 0.94,
          child: AnimatedBuilder(
            animation: _pop,
            builder: (context, child) {
              // 0 → 1: up to 1.06 then back to 1.
              final t = _pop.value;
              final s = 1 + 0.06 * (t < 0.5 ? t * 2 : (1 - t) * 2);
              return Transform.scale(scale: s, child: child);
            },
            child: AnimatedContainer(
              duration: d,
              curve: AppMotion.enter,
              decoration: BoxDecoration(
                gradient: on ? AppColors.primaryGradient : null,
                color: on ? null : (_hover ? p.primarySoft : p.surface),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: on
                      ? Colors.transparent
                      : (_hover
                            ? AppColors.primary.withValues(alpha: 0.4)
                            : p.border),
                ),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: d,
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: on
                                  ? Colors.white.withValues(alpha: 0.2)
                                  : AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Icon(
                              widget.tag.icon,
                              size: 22,
                              color: on ? Colors.white : AppColors.primary,
                            ),
                          ),
                          AppSpacing.v8,
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.tag.label,
                                maxLines: 1,
                                style: AppTextStyles.label.copyWith(
                                  color: on ? Colors.white : p.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: AnimatedScale(
                      scale: on ? 1 : 0,
                      duration: d,
                      curve: on ? Curves.elasticOut : Curves.easeIn,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
