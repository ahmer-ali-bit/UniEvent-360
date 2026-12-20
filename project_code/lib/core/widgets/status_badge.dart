import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// Coloured status pill for bookings / tickets / events / users.
/// Unknown statuses fall back to grey.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.status,
    this.dense = false,
    this.showDot = false,
  }) : _color = null,
       _label = null;

  /// Custom label + colour (not from the status map).
  const StatusBadge.custom({
    super.key,
    required String label,
    required Color color,
    this.dense = false,
    this.showDot = false,
  }) : status = label,
       _label = label,
       // ignore: prefer_initializing_formals
       _color = color;

  final String status;
  final bool dense;

  /// Small leading dot (e.g. "● Live").
  final bool showDot;
  final Color? _color;
  final String? _label;

  static const Map<String, Color> _map = {
    'confirmed': AppColors.success,
    'approved': AppColors.success,
    'active': AppColors.success,
    'paid': AppColors.success,
    'completed': AppColors.info,
    'used': Color(0xFF64748B),
    'checkedin': AppColors.success,
    'pending': AppColors.warning,
    'waitlist': Color(0xFF7C3AED),
    'waitlisted': Color(0xFF7C3AED),
    'offered': AppColors.accent,
    'postponed': AppColors.accent,
    'live': AppColors.error,
    'ongoing': AppColors.error,
    'rejected': AppColors.error,
    'cancelled': AppColors.error,
    'canceled': AppColors.error,
    'failed': AppColors.error,
    'suspended': AppColors.error,
    'expired': Color(0xFF64748B),
    'refunded': AppColors.info,
    'draft': Color(0xFF64748B),
    'upcoming': AppColors.primary,
    'published': AppColors.primary,
    'changesrequested': AppColors.accent,
  };

  static Color colorFor(String status) =>
      _map[status.toLowerCase().replaceAll(RegExp(r'[\s_\-]'), '')] ??
      const Color(0xFF64748B);

  static String labelFor(String status) {
    final s = status
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll('_', ' ');
    return s.titleCase;
  }

  @override
  Widget build(BuildContext context) {
    final c = _color ?? colorFor(status);
    final label = _label ?? labelFor(status);
    final isDark = context.isDark;
    final fg = isDark ? Color.lerp(c, Colors.white, 0.3)! : c;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 10,
        vertical: dense ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: (dense ? AppTextStyles.micro : AppTextStyles.label)
                  .copyWith(color: fg),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Role pill: Student / Volunteer / Organizer / Admin / Super Admin.
class RoleBadge extends StatelessWidget {
  const RoleBadge({super.key, required this.role, this.dense = false});

  final String role;
  final bool dense;

  static Color colorFor(String role) =>
      switch (role.toLowerCase().replaceAll(RegExp(r'[\s_]'), '')) {
        'volunteer' => AppColors.roleVolunteer,
        'organizer' => AppColors.roleOrganizer,
        'admin' => AppColors.roleAdmin,
        'superadmin' => AppColors.roleSuperAdmin,
        _ => AppColors.roleStudent,
      };

  static String labelFor(String role) =>
      switch (role.toLowerCase().replaceAll(RegExp(r'[\s_]'), '')) {
        'superadmin' => 'Super Admin',
        final r => r.capitalize,
      };

  @override
  Widget build(BuildContext context) => StatusBadge.custom(
    label: labelFor(role),
    color: colorFor(role),
    dense: dense,
  );
}
