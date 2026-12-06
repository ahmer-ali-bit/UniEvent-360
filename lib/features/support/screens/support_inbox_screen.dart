import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../providers/support_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../logic/support_logic.dart';
import '../widgets/support_chat_view.dart';
import '../widgets/support_widgets.dart';

enum InboxFilter { open, resolved, all }

/// Filter + search for the inbox list (pure → unit-tested).
List<SupportChat> filterInbox(
  List<SupportChat> chats,
  InboxFilter filter,
  String query,
) {
  final q = query.trim().toLowerCase();
  return [
    for (final c in chats)
      if ((filter == InboxFilter.all ||
              (filter == InboxFilter.open && c.isOpen) ||
              (filter == InboxFilter.resolved && c.isResolved)) &&
          (q.isEmpty ||
              c.userName.toLowerCase().contains(q) ||
              c.userEmail.toLowerCase().contains(q) ||
              c.lastMessage.toLowerCase().contains(q)))
        c,
  ];
}

/// M02 — Support Inbox (Admin + Super Admin, `System` menu).
///
/// Every user's Live Chat and issue reports in ONE live list (one
/// Firestore query on the summary docs, newest first). Open a chat to
/// reply, share photos/location, and mark it resolved.
///
/// Phone: list → chat page. Web: master-detail — list | chat | user
/// details (≥ 1320 px). Alt+↑ / Alt+↓ switches conversations.
class SupportInboxScreen extends StatefulWidget {
  const SupportInboxScreen({super.key, this.initialChatId});

  /// Web deep link `/system/support/{id}` → opens with that chat.
  final String? initialChatId;

  @override
  State<SupportInboxScreen> createState() => _SupportInboxScreenState();
}

class _SupportInboxScreenState extends State<SupportInboxScreen> {
  late final SupportProvider _support = context.read<SupportProvider>();
  late final Stream<List<SupportChat>> _inbox = _support.watchInbox();
  InboxFilter _filter = InboxFilter.open;
  String _query = '';
  late String? _selectedId = widget.initialChatId;

  void _open(SupportChat chat, {required bool wide}) {
    HapticFeedback.selectionClick();
    if (wide) {
      setState(() => _selectedId = chat.id);
    } else {
      context.push(RouteNames.systemSupportChat(chat.id));
    }
  }

  void _move(List<SupportChat> list, int delta) {
    if (list.isEmpty) return;
    final i = list.indexWhere((c) => c.id == _selectedId);
    final next = (i < 0 ? 0 : i + delta).clamp(0, list.length - 1);
    setState(() => _selectedId = list[next].id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppAppBar(title: 'Support Inbox'),
      body: SafeArea(
        top: false,
        child: StreamBuilder<List<SupportChat>>(
          stream: _inbox,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: ErrorState(message: authErrorText(snap.error!)),
              );
            }
            final all = snap.data;
            return LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
                final list = all == null
                    ? null
                    : filterInbox(all, _filter, _query);
                if (!wide) return _listPane(all, list, wide: false);
                return _web(c, all, list);
              },
            );
          },
        ),
      ),
    );
  }

  // ───────────────────────── List pane ─────────────────────────

  Widget _listPane(
    List<SupportChat>? all,
    List<SupportChat>? list, {
    required bool wide,
  }) {
    final p = context.palette;
    final open = all?.where((c) => c.isOpen).length;
    final resolved = all?.where((c) => c.isResolved).length;
    final unread = all?.fold<int>(0, (s, c) => s + c.unreadForStaff) ?? 0;

    Widget body;
    if (list == null) {
      body = const ShimmerList(itemCount: 6);
    } else if (list.isEmpty) {
      body = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: EmptyState(
            compact: true,
            icon: _query.isNotEmpty
                ? Icons.search_off_rounded
                : Icons.mark_chat_read_outlined,
            title: _query.isNotEmpty
                ? 'No matches'
                : _filter == InboxFilter.open
                ? 'All caught up!'
                : 'No conversations',
            message: _query.isNotEmpty
                ? 'Try another name, email or word.'
                : _filter == InboxFilter.open
                ? 'No open support chats right now.'
                : 'Chats from users will appear here.',
          ),
        ),
      );
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        itemCount: list.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          indent: 72,
          color: p.border.withValues(alpha: 0.5),
        ),
        itemBuilder: (context, i) {
          final chat = list[i];
          return _InboxTile(
            key: ValueKey(chat.id),
            chat: chat,
            selected: wide && chat.id == _selectedId,
            onTap: () => _open(chat, wide: wide),
          ).staggered(i);
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.sm,
          ),
          child: AppSearchBar(
            hint: 'Search name, email or message',
            debounce: const Duration(milliseconds: 250),
            onChanged: (q) => setState(() => _query = q),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: SegmentedTabs(
            tabs: const ['Open', 'Resolved', 'All'],
            counts: [open, resolved, all?.length],
            selectedIndex: _filter.index,
            onChanged: (i) => setState(() => _filter = InboxFilter.values[i]),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          child: unread == 0
              ? const SizedBox(width: double.infinity, height: AppSpacing.sm)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.sm,
                    AppSpacing.page,
                    0,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                        ),
                      ),
                      AppSpacing.h8,
                      Text(
                        '$unread unread ${unread == 1 ? 'message' : 'messages'}',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            child: KeyedSubtree(
              key: ValueKey('${_filter.name}-${list == null}-${list?.isEmpty}'),
              child: body,
            ),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(
    BoxConstraints c,
    List<SupportChat>? all,
    List<SupportChat>? list,
  ) {
    final p = context.palette;
    SupportChat? selected;
    for (final chat in all ?? const <SupportChat>[]) {
      if (chat.id == _selectedId) selected = chat;
    }
    final details = c.maxWidth >= 1320 && selected != null;
    final visible = list ?? const <SupportChat>[];

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            _move(visible, 1),
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            _move(visible, -1),
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: AppRadius.brXl,
              border: Border.all(color: p.border.withValues(alpha: 0.8)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: c.maxWidth >= 1200 ? 360 : 320,
                  child: _listPane(all, list, wide: true),
                ),
                VerticalDivider(width: 1, color: p.border),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.normal),
                    child: selected == null
                        ? Center(
                            key: const ValueKey('none'),
                            child: EmptyState(
                              compact: true,
                              icon: Icons.forum_outlined,
                              title: 'Pick a conversation',
                              message:
                                  'Select a chat on the left to read and '
                                  'reply. Tip: Alt + ↑ / ↓ switches chats.',
                            ),
                          )
                        : _ChatPane(key: ValueKey(selected.id), chat: selected),
                  ),
                ),
                if (details) ...[
                  VerticalDivider(width: 1, color: p.border),
                  SizedBox(width: 280, child: _UserPane(chat: selected)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One conversation row. ✨ Selected row gets an indigo bar that grows in;
/// hover tint on web.
class _InboxTile extends StatefulWidget {
  const _InboxTile({
    super.key,
    required this.chat,
    required this.selected,
    required this.onTap,
  });
  final SupportChat chat;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_InboxTile> createState() => _InboxTileState();
}

class _InboxTileState extends State<_InboxTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.chat;
    final unread = c.unreadForStaff > 0;
    final d = AppMotion.of(context, AppMotion.fast);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: widget.selected
            ? p.primarySoft
            : _hover
            ? p.surfaceVariant.withValues(alpha: 0.6)
            : Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppAvatar(
                      imageUrl: c.userPhoto,
                      name: c.userName,
                      size: 44,
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  c.userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    color: p.textPrimary,
                                    fontWeight: unread
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                              AppSpacing.h8,
                              Text(
                                SupportLogic.shortAgo(c.lastMessageAt),
                                style: AppTextStyles.micro.copyWith(
                                  color: unread
                                      ? AppColors.primary
                                      : p.textHint,
                                  fontWeight: unread
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${c.lastFromStaff ? 'You: ' : ''}'
                                  '${c.lastMessage}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    color: unread
                                        ? p.textPrimary
                                        : p.textSecondary,
                                    fontWeight: unread
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (unread) ...[
                                AppSpacing.h8,
                                UnreadBadge(
                                  count: c.unreadForStaff,
                                  color: AppColors.primary,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              RoleBadge(role: c.userRole, dense: true),
                              AppSpacing.h8,
                              if (c.isResolved)
                                const StatusBadge.custom(
                                  label: 'Resolved',
                                  color: AppColors.success,
                                  dense: true,
                                ),
                              if (c.lastType == SupportMessageType.report)
                                const Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: Icon(
                                    Icons.bug_report_rounded,
                                    size: 16,
                                    color: AppColors.accent,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: AnimatedContainer(
                  duration: d,
                  width: widget.selected ? 3 : 0,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// WEB middle pane: user header + resolve button + the chat.
class _ChatPane extends StatelessWidget {
  const _ChatPane({super.key, required this.chat});
  final SupportChat chat;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              AppAvatar(
                imageUrl: chat.userPhoto,
                name: chat.userName,
                size: 40,
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chat.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      chat.userEmail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.h8,
              ResolveButton(chat: chat),
            ],
          ),
        ),
        Divider(height: 1, color: p.border),
        Expanded(child: SupportChatView(chatId: chat.id)),
      ],
    ).animate().fadeIn(duration: 220.ms);
  }
}

/// Resolve ⇄ Reopen. ✨ Morphs colour + icon.
class ResolveButton extends StatefulWidget {
  const ResolveButton({super.key, required this.chat, this.compact = false});
  final SupportChat chat;

  /// App-bar icon button (phone).
  final bool compact;

  @override
  State<ResolveButton> createState() => _ResolveButtonState();
}

class _ResolveButtonState extends State<ResolveButton> {
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    final resolve = widget.chat.isOpen;
    setState(() => _busy = true);
    try {
      await context.read<SupportProvider>().setStatus(
        widget.chat,
        resolve ? SupportChatStatus.resolved : SupportChatStatus.open,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      context.showToast(
        resolve ? 'Marked as resolved' : 'Conversation reopened',
        type: ToastType.success,
      );
    } catch (e, st) {
      if (mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.chat.isOpen;
    final color = open ? AppColors.success : AppColors.primary;
    final icon = open ? Icons.check_circle_outline_rounded : Icons.restart_alt;
    final label = open ? 'Resolve' : 'Reopen';
    if (widget.compact) {
      return IconButton(
        tooltip: open ? 'Mark as resolved' : 'Reopen',
        onPressed: _busy ? null : _toggle,
        icon: AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          transitionBuilder: (c, a) => RotationTransition(
            turns: Tween(begin: 0.75, end: 1.0).animate(a),
            child: ScaleTransition(scale: a, child: c),
          ),
          child: Icon(icon, key: ValueKey(open), color: color),
        ),
      );
    }
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      child: OutlinedButton.icon(
        key: ValueKey(open),
        onPressed: _busy ? null : _toggle,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.5)),
          shape: const StadiumBorder(),
        ),
        icon: _busy
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
            : Icon(icon, size: 18),
        label: Text(label),
      ),
    );
  }
}

/// WEB right pane: who is this user.
class _UserPane extends StatelessWidget {
  const _UserPane({required this.chat});
  final SupportChat chat;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: AppTextStyles.micro.copyWith(
              color: p.textHint,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: AppTextStyles.body.copyWith(color: p.textPrimary),
          ),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: AppAvatar(
              imageUrl: chat.userPhoto,
              name: chat.userName,
              size: 72,
            ),
          ),
          AppSpacing.v12,
          Text(
            chat.userName,
            textAlign: TextAlign.center,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          Center(child: RoleBadge(role: chat.userRole)),
          AppSpacing.v24,
          row('Email', chat.userEmail),
          row('Status', chat.status.label),
          if (chat.createdAt != null)
            row('First contact', Formatters.date(chat.createdAt!)),
          if (chat.lastMessageAt != null)
            row('Last message', Formatters.relative(chat.lastMessageAt!)),
          if (chat.staffName != null) row('Last agent', chat.staffName!),
        ],
      ),
    ).animate().fadeIn(delay: 100.ms).slideX(begin: 0.06, end: 0);
  }
}
