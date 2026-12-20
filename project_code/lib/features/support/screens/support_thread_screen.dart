import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../providers/support_provider.dart';
import '../widgets/support_chat_view.dart';
import 'support_inbox_screen.dart' show ResolveButton;

/// M02 — PHONE: one support conversation opened from the inbox
/// (Admin / Super Admin). Web shows the same chat inside the inbox panes.
class SupportThreadScreen extends StatefulWidget {
  const SupportThreadScreen({super.key, required this.chatId});
  final String chatId;

  @override
  State<SupportThreadScreen> createState() => _SupportThreadScreenState();
}

class _SupportThreadScreenState extends State<SupportThreadScreen> {
  late final Stream<SupportChat?> _chat = context
      .read<SupportProvider>()
      .watchChat(widget.chatId);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return StreamBuilder<SupportChat?>(
      stream: _chat,
      builder: (context, snap) {
        final chat = snap.data;
        return Scaffold(
          appBar: AppAppBar(
            titleWidget: chat == null
                ? const Text('Conversation')
                : Row(
                    children: [
                      AppAvatar(
                        imageUrl: chat.userPhoto,
                        name: chat.userName,
                        size: 36,
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              chat.userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.title.copyWith(
                                color: p.textPrimary,
                              ),
                            ),
                            Text(
                              '${RoleBadge.labelFor(chat.userRole)} · '
                              '${chat.status.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
            actions: [
              if (chat != null) ResolveButton(chat: chat, compact: true),
            ],
          ),
          body: SafeArea(
            top: false,
            child:
                snap.connectionState == ConnectionState.active && chat == null
                ? const Center(
                    child: EmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'Conversation not found',
                      message: 'It may have been removed.',
                    ),
                  )
                : SupportChatView(chatId: widget.chatId),
          ),
        );
      },
    );
  }
}
