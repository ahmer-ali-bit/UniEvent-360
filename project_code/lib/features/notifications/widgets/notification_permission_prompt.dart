import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/widgets.dart';
import '../../../providers/notification_provider.dart';

/// Asks for notification permission ONCE after sign-in, with a friendly
/// dialog first (so the system dialog never comes as a surprise).
/// "Not now" is remembered; Settings → banner lets the user turn it on later.
class NotificationPermissionPrompt extends StatefulWidget {
  const NotificationPermissionPrompt({super.key, required this.child});

  final Widget child;

  @override
  State<NotificationPermissionPrompt> createState() =>
      _NotificationPermissionPromptState();
}

class _NotificationPermissionPromptState
    extends State<NotificationPermissionPrompt> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAsk());
  }

  Future<void> _maybeAsk() async {
    final notifications = context.read<NotificationProvider?>();
    if (notifications == null || !await notifications.shouldAskPermission()) {
      return;
    }
    // Let the home screen settle first.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final yes = await AppDialog.confirm(
      context,
      title: 'Stay in the loop',
      message:
          'Get booking confirmations, event reminders and "Leave now" '
          'alerts — even when the app is closed.',
      confirmLabel: 'Allow',
      cancelLabel: 'Not now',
      icon: Icons.notifications_active_rounded,
    );
    if (!mounted) return;
    if (yes) {
      await notifications.requestPermission();
    } else {
      await notifications.markPermissionAsked();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
