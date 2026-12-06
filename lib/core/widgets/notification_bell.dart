import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

/// Bell icon with an animated unread badge (shows `9+` above 9).
class NotificationBell extends StatelessWidget {
  const NotificationBell({
    super.key,
    required this.count,
    this.onTap,
    this.color,
  });

  final int count;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: count > 0 ? '$count unread notifications' : 'Notifications',
      onPressed: onTap,
      icon: Badge(
        isLabelVisible: count > 0,
        backgroundColor: AppColors.error,
        label: AnimatedSwitcher(
          duration: AppMotion.fast,
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: Text(count > 9 ? '9+' : '$count', key: ValueKey(count)),
        ),
        child: Icon(Icons.notifications_none_rounded, color: color, size: 26),
      ),
    );
  }
}
