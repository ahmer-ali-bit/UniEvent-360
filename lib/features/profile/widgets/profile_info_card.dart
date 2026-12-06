import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../data/models/user_model.dart';
import '../logic/profile_logic.dart';

/// Locked identity facts (grey box inside the profile card).
///
/// * Student: Roll Number + Batch + Department (from the IUB email → 🔒).
/// * Staff (organizer / admin / super admin): Role + member since.
class ProfileInfoCard extends StatelessWidget {
  const ProfileInfoCard({super.key, required this.user});

  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final student = user.isIubStudent;
    final rows = student
        ? [
            _InfoRow(
              icon: Icons.badge_outlined,
              label: 'Roll Number',
              value: user.rollNumber ?? '',
              locked: true,
            ),
            _InfoRow(
              icon: Icons.event_outlined,
              label: 'Batch',
              value: user.batch ?? 'Not detected',
              locked: true,
            ),
            _InfoRow(
              icon: Icons.account_balance_outlined,
              label: 'Department',
              value: user.departmentName ?? 'Not detected',
              locked: true,
            ),
          ]
        : [
            _InfoRow(
              icon: Icons.verified_user_outlined,
              label: 'Account type',
              value: user.role.label,
            ),
            _InfoRow(
              icon: Icons.calendar_month_outlined,
              label: 'Membership',
              value: ProfileLogic.memberSince(user.createdAt),
            ),
          ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0)
              Divider(
                height: AppSpacing.xl,
                color: p.border.withValues(alpha: 0.6),
              ),
            r,
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.locked = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (locked)
          Tooltip(
            message: 'Comes from your university email',
            child: Icon(
              Icons.lock_outline_rounded,
              size: 18,
              color: p.textHint,
            ),
          ),
      ],
    );
  }
}
