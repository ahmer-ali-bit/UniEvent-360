import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/support_provider.dart';

/// One way to reach support (shared by Help, Contact and the web panels).
class SupportContactOption {
  const SupportContactOption({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int badge;
}

/// Email / call / chat actions with safe fallbacks (copy to clipboard
/// when the device can't open the app).
abstract final class SupportActions {
  static Future<void> email(BuildContext context) async {
    final to = AppConfig.supportEmail;
    final uri = Uri.parse(
      'mailto:$to?subject=${Uri.encodeComponent('UniEvent 360 support')}',
    );
    var ok = false;
    try {
      ok = await launchUrl(uri);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) await _copy(context, to, 'Email address');
  }

  /// Phones dial; web/desktop copies the number (no dialer there).
  static Future<void> call(BuildContext context) async {
    final number = AppConfig.supportPhone;
    if (kIsWeb) return _copy(context, number, 'Phone number');
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse('tel:${number.replaceAll(' ', '')}'));
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) await _copy(context, number, 'Phone number');
  }

  static Future<void> _copy(BuildContext c, String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (c.mounted) {
      c.showToast('$what copied: $text', type: ToastType.success);
    }
  }

  /// Staff answer chats in the inbox; everyone else opens Live Chat.
  static void chat(BuildContext context) {
    final staff = context.read<SupportProvider>().me?.isStaff ?? false;
    context.push(staff ? RouteNames.systemSupport : RouteNames.helpChat);
  }

  static void report(BuildContext context) =>
      context.push(RouteNames.helpReport);

  /// The 4 options in the design order. [detailed] = Contact Support
  /// wording ("Chat in real-time"), else Help wording.
  static List<SupportContactOption> options(
    BuildContext context, {
    required bool staff,
    int unread = 0,
    bool detailed = false,
  }) => [
    SupportContactOption(
      icon: staff ? Icons.inbox_rounded : Icons.forum_rounded,
      color: AppColors.primary,
      title: staff ? 'Support Inbox' : 'Live Chat',
      subtitle: staff
          ? 'Answer chats and issue reports'
          : unread > 0
          ? '$unread new ${unread == 1 ? 'reply' : 'replies'} from support'
          : detailed
          ? 'Chat in real-time'
          : 'Chat with our support team',
      badge: unread,
      onTap: () => chat(context),
    ),
    SupportContactOption(
      icon: Icons.mail_rounded,
      color: const Color(0xFF0EA5E9),
      title: detailed ? 'Email Support' : 'Email Us',
      subtitle: detailed ? "We'll reply via email" : AppConfig.supportEmail,
      onTap: () => email(context),
    ),
    SupportContactOption(
      icon: Icons.call_rounded,
      color: AppColors.success,
      title: detailed ? 'Call Support' : 'Call Us',
      subtitle: detailed ? 'Speak with our team' : AppConfig.supportPhone,
      onTap: () => call(context),
    ),
    SupportContactOption(
      icon: Icons.bug_report_rounded,
      color: AppColors.accent,
      title: 'Report an Issue',
      subtitle: detailed ? 'Help us improve' : 'Let us know about a problem',
      onTap: () => report(context),
    ),
  ];
}
