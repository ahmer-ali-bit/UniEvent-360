import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/notification_provider.dart';

/// Top-right bell used on every main screen (design: "Any screen
/// top-right bell icon" → Notification Center).
/// ✨ Rings (shakes) whenever the unread count goes UP.
class NotificationBellButton extends StatefulWidget {
  const NotificationBellButton({super.key, this.color});

  final Color? color;

  @override
  State<NotificationBellButton> createState() => _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<NotificationBellButton> {
  int? _last;
  int _rings = 0;

  @override
  Widget build(BuildContext context) {
    final count = context.select<NotificationProvider?, int>(
      (n) => n?.unreadCount ?? 0,
    );
    final last = _last;
    if (last != null && count > last) _rings++;
    _last = count;

    Widget bell = NotificationBell(
      count: count,
      color: widget.color,
      onTap: () => context.push(RouteNames.notifications),
    );
    if (_rings > 0 && !AppMotion.reduced(context)) {
      bell = bell
          .animate(key: ValueKey(_rings))
          .shake(hz: 5, rotation: 0.12, offset: Offset.zero, duration: 700.ms);
    }
    return bell;
  }
}
