import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/enums.dart';
import '../../core/router/role_tabs.dart';
import '../../core/router/route_names.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/extensions.dart';
import '../../data/repositories/venue_repository.dart';
import '../../providers/auth_provider.dart';
import '../../providers/leave_now_provider.dart';
import '../../providers/map_picker_provider.dart';
import '../maps/widgets/mini_map_preview.dart';

/// DEBUG ONLY card: "View as Student / Volunteer / ...".
/// Lets us open every role shell before real login exists (M01).
/// Renders nothing in release builds (`kDebugMode` is a compile-time const,
/// so this code is even removed from the release app).
class DebugRoleSwitcher extends StatelessWidget {
  const DebugRoleSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();
    final p = context.palette;
    final auth = context.watch<AuthProvider>();
    final current = auth.isAuthenticated ? auth.role : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bug_report_outlined, size: 18, color: p.textSecondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Developer preview · View as',
                  style: AppTextStyles.label.copyWith(color: p.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final role in UserRole.values)
                _RoleChip(
                  role: role,
                  selected: role == current,
                  onTap: () => context.read<AuthProvider>().debugSignInAs(role),
                ),
              if (auth.isAuthenticated)
                ActionChip(
                  avatar: const Icon(Icons.widgets_outlined, size: 16),
                  label: const Text('Widget gallery'),
                  onPressed: () => context.push(RouteNames.devGallery),
                ),
              // M04 — try the maps module without real venues/tickets.
              if (auth.isAuthenticated) ...[
                ActionChip(
                  avatar: const Icon(Icons.map_outlined, size: 16),
                  label: const Text('Venue map'),
                  onPressed: () => _openVenueMap(context),
                ),
                ActionChip(
                  avatar: const Icon(Icons.directions_run_rounded, size: 16),
                  label: const Text('Leave-now (1 min)'),
                  onPressed: () => _leaveNowTest(context),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_location_alt_outlined, size: 16),
                  label: const Text('Map picker'),
                  onPressed: () => _pickLocation(context),
                ),
              ],
              if (auth.isAuthenticated)
                ActionChip(
                  avatar: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text('Sign out'),
                  onPressed: () => context.read<AuthProvider>().signOut(),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Demo venue + a demo ticket starting in 1 h (Leave Now banner).
Future<void> _openVenueMap(BuildContext context) async {
  await context.read<LeaveNowProvider>().debugAddTestTrip();
  if (!context.mounted) return;
  await context.push(
    RouteNames.venueMap(
      DemoVenues.auditoriumId,
      eventId: LeaveNowProvider.debugEventId,
    ),
  );
}

Future<void> _leaveNowTest(BuildContext context) async {
  final msg = await context.read<LeaveNowProvider>().debugLeaveNowIn1Min();
  if (context.mounted) context.showToast(msg);
}

Future<void> _pickLocation(BuildContext context) async {
  final r = await context.push<PickedLocation>(RouteNames.mapPicker);
  if (r == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Picked location'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MiniMapPreview(point: r.point),
            const SizedBox(height: AppSpacing.md),
            Text(r.address.isEmpty ? 'Unnamed place' : r.address),
            Text(
              '${r.point.latitude.toStringAsFixed(5)}, '
              '${r.point.longitude.toStringAsFixed(5)}',
              style: AppTextStyles.caption,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
      ],
    ),
  );
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final UserRole role;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = RoleTabs.colorOf(role);
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      avatar: CircleAvatar(radius: 5, backgroundColor: color),
      label: Text(role.label),
      selectedColor: color.withValues(alpha: 0.15),
      side: BorderSide(color: selected ? color : context.palette.border),
      labelStyle: AppTextStyles.caption.copyWith(
        fontWeight: FontWeight.w600,
        color: selected ? color : context.palette.textPrimary,
      ),
    );
  }
}
