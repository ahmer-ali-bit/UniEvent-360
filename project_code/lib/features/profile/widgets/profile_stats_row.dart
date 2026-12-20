import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import 'account_web_kit.dart';

/// One number on the stats card.
class ProfileStat {
  const ProfileStat(this.icon, this.value, this.label);
  final IconData icon;
  final int value;
  final String label;
}

/// ✨ "18 Events Attended | 7 Certificates | 2 Upcoming" card.
/// Numbers count up from 0 (staggered), icons pop in.
class ProfileStatsRow extends StatelessWidget {
  const ProfileStatsRow({super.key, required this.stats});

  final List<ProfileStat> stats;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0)
              VerticalDivider(
                width: 1,
                thickness: 1,
                indent: 6,
                endIndent: 6,
                color: p.border,
              ),
            Expanded(
              child: _StatTile(stat: stats[i], index: i),
            ),
          ],
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.lg,
        horizontal: AppSpacing.xs,
      ),
      decoration: accountCardDecoration(context),
      child: row,
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat, required this.index});
  final ProfileStat stat;
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    final duration = reduced
        ? Duration.zero
        : Duration(milliseconds: 900 + index * 200);

    return Semantics(
      label: '${stat.value} ${stat.label}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: reduced ? 1 : 0, end: 1),
              duration: reduced
                  ? Duration.zero
                  : Duration(milliseconds: 500 + index * 120),
              curve: Curves.elasticOut,
              builder: (context, t, child) =>
                  Transform.scale(scale: t, child: child),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(stat.icon, size: 20, color: AppColors.primary),
              ),
            ),
            AppSpacing.v8,
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: stat.value.toDouble()),
              duration: duration,
              curve: AppMotion.enter,
              builder: (context, v, _) => FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  v.round().toString(),
                  maxLines: 1,
                  style: AppTextStyles.h2.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              stat.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Default student stats.
List<ProfileStat> studentStats({
  required int attended,
  required int certificates,
  required int upcoming,
}) => [
  ProfileStat(Icons.event_available_rounded, attended, 'Events Attended'),
  ProfileStat(Icons.verified_rounded, certificates, 'Certificates'),
  ProfileStat(Icons.upcoming_rounded, upcoming, 'Upcoming'),
];
