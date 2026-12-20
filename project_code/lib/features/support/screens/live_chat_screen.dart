import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/support_provider.dart';
import '../../profile/widgets/account_web_kit.dart';
import '../logic/support_logic.dart';
import '../widgets/support_actions.dart';
import '../widgets/support_chat_view.dart';
import '../widgets/support_widgets.dart';

/// M02 — Live Chat with the support team (design: column 5).
///
/// Real Firestore chat: messages arrive live on both sides, the admin
/// answers from the Support Inbox. Photos (Cloudinary), location, and
/// issue reports can be attached.
///
/// Phone: header strip + chat (design). Web: chat card in the middle and a
/// side panel with desk hours, conversation status and other contacts.
class LiveChatScreen extends StatefulWidget {
  const LiveChatScreen({super.key});

  @override
  State<LiveChatScreen> createState() => _LiveChatScreenState();
}

class _LiveChatScreenState extends State<LiveChatScreen> {
  SupportChat? _chat;
  Timer? _clock;
  SupportAvailability _availability = SupportLogic.availability(DateTime.now());

  @override
  void initState() {
    super.initState();
    // Desk status changes at 9 AM / 5 PM → re-check every minute.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final next = SupportLogic.availability(DateTime.now());
      if (next.title != _availability.title ||
          next.subtitle != _availability.subtitle) {
        setState(() => _availability = next);
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _onChat(SupportChat? c) {
    if (!mounted || c == _chat) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _chat = c);
    });
  }

  void _showInfo() {
    AppBottomSheet.show<void>(
      context,
      title: 'Support hours',
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: SupportHoursCard(availability: _availability),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    final chatId = context.read<SupportProvider>().myChatId;
    if (user == null || chatId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final chatView = SupportChatView(
      chatId: chatId,
      greetingName: SupportLogic.firstName(user.name),
      onChat: _onChat,
    );
    return Scaffold(
      appBar: const AppAppBar(title: 'Live Chat', centerTitle: true),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final header = SupportStatusHeader(
              availability: _availability,
              agentName: _chat?.staffName,
              onInfo: _showInfo,
            );
            if (c.maxWidth < 900 && !WebFrameScope.active(context)) {
              return Column(
                children: [
                  header,
                  Divider(height: 1, color: context.palette.border),
                  Expanded(child: chatView),
                ],
              );
            }
            return _web(c, header, chatView);
          },
        ),
      ),
    );
  }

  Widget _web(BoxConstraints c, Widget header, Widget chatView) {
    final p = context.palette;
    final side = c.maxWidth >= 1080;
    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brXl,
        border: Border.all(color: p.border.withValues(alpha: 0.8)),
      ),
      child: Column(
        children: [
          header,
          Divider(height: 1, color: p.border),
          Expanded(child: chatView),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: card),
              if (side) ...[
                AppSpacing.h24,
                SizedBox(
                  width: 300,
                  child: _SidePanel(
                    chat: _chat,
                    availability: _availability,
                  ).animate().fadeIn(delay: 150.ms).slideX(begin: 0.05),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// WEB side panel: desk hours, this conversation, other contacts.
class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.chat, required this.availability});
  final SupportChat? chat;
  final SupportAvailability availability;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget card(String title, Widget child) => Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: p.border.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title.toUpperCase(),
            style: AppTextStyles.micro.copyWith(
              color: p.textHint,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
          AppSpacing.v12,
          child,
        ],
      ),
    );

    final c = chat;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card('Support desk', SupportHoursCard(availability: availability)),
          card(
            'This conversation',
            c == null
                ? Text(
                    'No messages yet. Say hi — or tap a quick-start topic.',
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  )
                : Column(
                    children: [
                      WebInfoRow(label: 'Status', value: c.status.label),
                      if (c.createdAt != null)
                        WebInfoRow(
                          label: 'Started',
                          value: Formatters.date(c.createdAt!),
                        ),
                      WebInfoRow(
                        label: 'Agent',
                        value: c.staffName ?? 'Waiting for reply',
                      ),
                    ],
                  ),
          ),
          card(
            'Other ways',
            Column(
              children: [
                _MiniLink(
                  icon: Icons.mail_rounded,
                  color: const Color(0xFF0EA5E9),
                  label: AppConfig.supportEmail,
                  onTap: () => SupportActions.email(context),
                ),
                _MiniLink(
                  icon: Icons.call_rounded,
                  color: AppColors.success,
                  label: AppConfig.supportPhone,
                  onTap: () => SupportActions.call(context),
                ),
                _MiniLink(
                  icon: Icons.bug_report_rounded,
                  color: AppColors.accent,
                  label: 'Report an issue',
                  onTap: () => SupportActions.report(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniLink extends StatelessWidget {
  const _MiniLink({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.brSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            AppSpacing.h12,
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(color: p.textPrimary),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: p.textHint),
          ],
        ),
      ),
    );
  }
}
