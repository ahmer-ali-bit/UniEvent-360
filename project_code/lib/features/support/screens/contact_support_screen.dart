import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../providers/support_provider.dart';
import '../../profile/widgets/account_web_kit.dart';
import '../logic/support_logic.dart';
import '../widgets/support_actions.dart';
import '../widgets/support_widgets.dart';

/// M02 — Contact Support (design: column 4, bottom).
///
/// Four big options (Live Chat / Email / Call / Report) + the desk status
/// and "We typically reply within a few hours".
/// Phone: centred list like the design. Web: 2×2 cards + hours panel.
class ContactSupportScreen extends StatefulWidget {
  const ContactSupportScreen({super.key});

  @override
  State<ContactSupportScreen> createState() => _ContactSupportScreenState();
}

class _ContactSupportScreenState extends State<ContactSupportScreen> {
  late final SupportProvider _support = context.read<SupportProvider>();
  Stream<SupportChat?>? _chat;

  @override
  void initState() {
    super.initState();
    final id = _support.myChatId;
    if (id != null && !(_support.me?.isStaff ?? false)) {
      _chat = _support.watchChat(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final staff = _support.me?.isStaff ?? false;
    final availability = SupportLogic.availability(DateTime.now());
    return StreamBuilder<SupportChat?>(
      stream: _chat,
      builder: (context, snap) {
        final options = SupportActions.options(
          context,
          staff: staff,
          unread: snap.data?.unreadForUser ?? 0,
          detailed: true,
        );
        return Scaffold(
          appBar: const AppAppBar(title: 'Contact Support', centerTitle: true),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, c) {
                if (c.maxWidth < 900 && !WebFrameScope.active(context)) {
                  return _phone(options, availability);
                }
                return _web(options, availability);
              },
            ),
          ),
        );
      },
    );
  }

  Widget _phone(
    List<SupportContactOption> options,
    SupportAvailability availability,
  ) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        child: ConstrainedBox(
          // Footer sits at the bottom on tall phones, scrolls on small ones.
          constraints: BoxConstraints(
            minHeight: c.maxHeight - AppSpacing.sm - AppSpacing.xxl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        "Choose how you'd like to reach us",
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body.copyWith(
                          color: p.textSecondary,
                        ),
                      ).fadeInUp(),
                      AppSpacing.v20,
                      for (var i = 0; i < options.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: SupportOptionTile(
                            icon: options[i].icon,
                            color: options[i].color,
                            title: options[i].title,
                            subtitle: options[i].subtitle,
                            badge: options[i].badge,
                            onTap: options[i].onTap,
                            large: true,
                          ).staggered(i + 1),
                        ),
                    ],
                  ),
                  AppSpacing.v24,
                  _ReplyNote(availability: availability),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _web(
    List<SupportContactOption> options,
    SupportAvailability availability,
  ) {
    return AccountWebLayout(
      current: AccountPage.help,
      title: 'Contact support',
      description: "Choose how you'd like to reach us.",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 560 ? 2 : 1;
              final w = (c.maxWidth - AppSpacing.lg * (cols - 1)) / cols;
              return Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.lg,
                children: [
                  for (var i = 0; i < options.length; i++)
                    SizedBox(
                      width: w,
                      child: _BigContactCard(option: options[i]).staggered(i),
                    ),
                ],
              );
            },
          ),
          AppSpacing.v32,
          AccountSection(
            index: 1,
            title: 'Support hours',
            description:
                'A real person from the UniEvent 360 team answers every '
                'message.',
            child: WebPanel(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: SupportHoursCard(availability: availability),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "🕒 We typically reply within a few hours" (+ live desk status).
class _ReplyNote extends StatelessWidget {
  const _ReplyNote({required this.availability});
  final SupportAvailability availability;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule_rounded, size: 16, color: p.textHint),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'We typically reply within a few hours',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          availability.online
              ? 'Support is online now'
              : 'Support desk: Mon – Sat, 9 AM – 5 PM',
          textAlign: TextAlign.center,
          style: AppTextStyles.micro.copyWith(color: p.textHint),
        ),
      ],
    ).animate().fadeIn(delay: 500.ms, duration: 400.ms);
  }
}

/// WEB: tall contact card — icon tile, title, subtitle, action link.
/// ✨ Lifts with a coloured glow on hover; arrow slides.
class _BigContactCard extends StatefulWidget {
  const _BigContactCard({required this.option});
  final SupportContactOption option;

  @override
  State<_BigContactCard> createState() => _BigContactCardState();
}

class _BigContactCardState extends State<_BigContactCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final o = widget.option;
    final d = AppMotion.of(context, AppMotion.fast);
    final action = switch (o.title) {
      'Email Support' => 'Write an email',
      'Call Support' => 'Call now',
      'Report an Issue' => 'Open the form',
      'Support Inbox' => 'Open inbox',
      _ => 'Start chatting',
    };
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: o.onTap,
        child: AnimatedContainer(
          duration: d,
          transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: AppRadius.brXl,
            border: Border.all(
              color: _hover
                  ? o.color.withValues(alpha: 0.5)
                  : p.border.withValues(alpha: 0.8),
            ),
            boxShadow: _hover
                ? [
                    BoxShadow(
                      color: o.color.withValues(alpha: 0.18),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: o.color.withValues(alpha: 0.12),
                      borderRadius: AppRadius.brMd,
                    ),
                    child: Icon(o.icon, color: o.color),
                  ),
                  const Spacer(),
                  if (o.badge > 0) UnreadBadge(count: o.badge),
                ],
              ),
              AppSpacing.v16,
              Text(
                o.title,
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(
                o.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
              AppSpacing.v12,
              Row(
                children: [
                  Text(
                    action,
                    style: AppTextStyles.label.copyWith(color: o.color),
                  ),
                  AnimatedPadding(
                    duration: d,
                    padding: EdgeInsets.only(left: _hover ? 8 : 4),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: o.color,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
