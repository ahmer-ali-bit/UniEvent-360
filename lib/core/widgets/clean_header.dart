import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/staggered_item.dart';
import 'clean_widgets.dart';

/// Phone page heading of the clean style: Back (when the page can pop),
/// two-tone title, optional subtitle and trailing actions.
class CleanHeader extends StatelessWidget {
  const CleanHeader({
    super.key,
    required this.main,
    required this.soft,
    this.subtitle,
    this.actions = const [],
  });

  final String main;
  final String soft;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final back = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return Row(
      children: [
        if (back) ...[
          CleanIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          AppSpacing.h12,
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TwoToneTitle(main: main, soft: soft, size: 26),
              if (subtitle case final s?) ...[
                AppSpacing.v4,
                Text(
                  s,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ],
          ),
        ),
        for (final a in actions) ...[AppSpacing.h8, a],
      ],
    ).fadeInUp();
  }
}
