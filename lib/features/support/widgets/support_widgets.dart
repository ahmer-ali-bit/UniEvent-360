import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../logic/support_logic.dart';

// ═════════════════════════ Help screen pieces ═════════════════════════

/// One "Still need help?" / Contact Support row: coloured icon chip,
/// title, subtitle, optional unread badge, chevron.
/// ✨ Press-scale, badge pops in, icon chip tilts on hover (web).
class SupportOptionTile extends StatefulWidget {
  const SupportOptionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color = AppColors.primary,
    this.badge = 0,
    this.large = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color color;

  /// Unread count (0 = no badge).
  final int badge;

  /// Contact Support style (taller card, bigger icon).
  final bool large;

  @override
  State<SupportOptionTile> createState() => _SupportOptionTileState();
}

class _SupportOptionTileState extends State<SupportOptionTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final chip = widget.large ? 44.0 : 38.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AppPressable(
        onTap: widget.onTap,
        borderRadius: AppRadius.brLg,
        semanticLabel: widget.title,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: widget.large ? AppSpacing.lg : AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: AppRadius.brLg,
            border: Border.all(
              color: _hover
                  ? widget.color.withValues(alpha: 0.45)
                  : p.border.withValues(alpha: 0.8),
            ),
            boxShadow: _hover
                ? AppShadows.card(Theme.of(context).brightness)
                : null,
          ),
          child: Row(
            children: [
              AnimatedRotation(
                turns: _hover ? -0.02 : 0,
                duration: AppMotion.of(context, AppMotion.fast),
                child: Container(
                  width: chip,
                  height: chip,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    widget.icon,
                    color: widget.color,
                    size: widget.large ? 22 : 20,
                  ),
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.badge > 0) ...[
                AppSpacing.h8,
                UnreadBadge(count: widget.badge),
              ],
              AppSpacing.h4,
              AnimatedSlide(
                offset: Offset(_hover ? 0.2 : 0, 0),
                duration: AppMotion.of(context, AppMotion.fast),
                child: Icon(Icons.chevron_right_rounded, color: p.textHint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Red pill with an unread count. ✨ Pops in with a bounce.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count, this.color});
  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
          constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color ?? AppColors.error,
            borderRadius: AppRadius.brPill,
          ),
          child: Text(
            SupportLogic.unreadLabel(count),
            style: AppTextStyles.micro.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        )
        .animate(key: ValueKey(count))
        .scale(
          begin: const Offset(0.4, 0.4),
          duration: AppMotion.of(context, AppMotion.slow),
          curve: Curves.elasticOut,
        );
  }
}

/// One FAQ row. Tap → the answer unfolds below.
/// ✨ Chevron rotates, answer grows + fades in, border turns indigo.
class FaqTile extends StatefulWidget {
  const FaqTile({
    super.key,
    required this.faq,
    this.onContact,
    this.flat = false,
  });

  final Faq faq;

  /// "Still stuck? Contact us" link inside the answer.
  final VoidCallback? onContact;

  /// Web panel style (no own border — the panel draws dividers).
  final bool flat;

  @override
  State<FaqTile> createState() => _FaqTileState();
}

class _FaqTileState extends State<FaqTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final header = InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _open = !_open);
      },
      borderRadius: widget.flat ? null : AppRadius.brMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            if (widget.flat) ...[
              Icon(widget.faq.icon, size: 20, color: AppColors.primary),
              AppSpacing.h12,
            ],
            Expanded(
              child: Text(
                widget.faq.question,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: _open ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            AnimatedRotation(
              turns: _open ? 0.25 : 0,
              duration: d,
              curve: AppMotion.emphasized,
              child: Icon(
                Icons.chevron_right_rounded,
                color: _open ? AppColors.primary : p.textHint,
              ),
            ),
          ],
        ),
      ),
    );

    final answer = AnimatedSize(
      duration: d,
      curve: AppMotion.emphasized,
      alignment: Alignment.topCenter,
      child: !_open
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: EdgeInsets.fromLTRB(
                widget.flat ? 44 : AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.faq.answer,
                    style: AppTextStyles.body.copyWith(
                      color: p.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  if (widget.onContact != null) ...[
                    AppSpacing.v8,
                    TextButton.icon(
                      onPressed: widget.onContact,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.support_agent_rounded, size: 18),
                      label: const Text('Still stuck? Contact us'),
                    ),
                  ],
                ],
              ).animate().fadeIn(duration: d).moveY(begin: -6, end: 0),
            ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, answer],
    );
    if (widget.flat) return body;
    return AnimatedContainer(
      duration: d,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(
          color: _open
              ? AppColors.primary.withValues(alpha: 0.4)
              : p.border.withValues(alpha: 0.8),
        ),
      ),
      child: Material(type: MaterialType.transparency, child: body),
    );
  }
}

// ═════════════════════════ Chat header ═════════════════════════

/// Support agent avatar with a live status dot.
/// ✨ Online: a soft ring pulses out of the green dot.
class SupportAgentAvatar extends StatelessWidget {
  const SupportAgentAvatar({super.key, required this.online, this.size = 40});
  final bool online;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dot = size * 0.3;
    final dotColor = online ? AppColors.success : AppColors.warning;
    Widget statusDot = Container(
      width: dot,
      height: dot,
      decoration: BoxDecoration(
        color: dotColor,
        shape: BoxShape.circle,
        border: Border.all(color: p.surface, width: 2),
      ),
    );
    if (online && !AppMotion.reduced(context)) {
      statusDot = Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
                width: dot,
                height: dot,
                decoration: BoxDecoration(
                  color: dotColor.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
              )
              .animate(onPlay: (c) => c.repeat())
              .scale(
                begin: const Offset(1, 1),
                end: const Offset(2.2, 2.2),
                duration: 1600.ms,
                curve: Curves.easeOut,
              )
              .fadeOut(duration: 1600.ms),
          statusDot,
        ],
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.support_agent_rounded,
              color: Colors.white,
              size: size * 0.55,
            ),
          ),
          Positioned(right: -1, bottom: -1, child: statusDot),
        ],
      ),
    );
  }
}

/// "We're Online · Replying in a few minutes" strip (design) + info.
class SupportStatusHeader extends StatelessWidget {
  const SupportStatusHeader({
    super.key,
    required this.availability,
    this.onInfo,
    this.agentName,
  });

  final SupportAvailability availability;
  final VoidCallback? onInfo;

  /// Last agent who answered (e.g. "Sara is helping you").
  final String? agentName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          SupportAgentAvatar(online: availability.online),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  availability.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  child: Text(
                    agentName == null
                        ? availability.subtitle
                        : '${SupportLogic.firstName(agentName!)} from support '
                              'is helping you',
                    key: ValueKey(agentName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (onInfo != null)
            IconButton(
              tooltip: 'Support hours',
              onPressed: onInfo,
              icon: const Icon(
                Icons.info_outline_rounded,
                color: AppColors.primary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Desk hours + response times (info sheet / web side panel).
class SupportHoursCard extends StatelessWidget {
  const SupportHoursCard({super.key, required this.availability});
  final SupportAvailability availability;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(String day, String hours, {bool closed = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              day,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
          ),
          Text(
            hours,
            style: AppTextStyles.bodyMedium.copyWith(
              color: closed ? AppColors.error : p.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            SupportAgentAvatar(online: availability.online, size: 34),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    availability.title,
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ),
                  Text(
                    availability.subtitle,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        AppSpacing.v16,
        row('Monday – Saturday', '9:00 AM – 5:00 PM'),
        row('Sunday', 'Closed', closed: true),
        AppSpacing.v8,
        Text(
          'Pakistan time (PKT). Messages sent after hours are answered '
          'first thing on the next working day.',
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ],
    );
  }
}

// ═════════════════════════ Chat timeline ═════════════════════════

/// "Today" / "Yesterday" pill between messages.
class ChatDaySeparator extends StatelessWidget {
  const ChatDaySeparator({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: p.surfaceVariant,
            borderRadius: AppRadius.brPill,
          ),
          child: Text(
            label,
            style: AppTextStyles.micro.copyWith(
              color: p.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// One chat bubble (text / photo / location / issue report / system).
///
/// Mine = indigo gradient on the right; theirs = soft grey on the left.
/// Grouped bubbles share a side, so only the last one gets the "tail"
/// corner. ✨ New bubbles fly in from their own side with a little scale.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.mine,
    this.firstInGroup = true,
    this.seen = false,
    this.animate = false,
    this.showSender = false,
    this.onImageTap,
    this.onOpenMap,
  });

  final SupportMessage message;
  final bool mine;
  final bool firstInGroup;

  /// Other side has read it (✓✓). Only for my own messages.
  final bool seen;
  final bool animate;

  /// Show the sender name above the first bubble (staff view).
  final bool showSender;
  final void Function(String url, String heroTag)? onImageTap;
  final void Function(double lat, double lng)? onOpenMap;

  static String heroTagOf(SupportMessage m) => 'support-photo-${m.id}';

  @override
  Widget build(BuildContext context) {
    if (message.type == SupportMessageType.system) {
      return _SystemLine(text: message.text);
    }
    final p = context.palette;
    final maxW = math.min(MediaQuery.sizeOf(context).width * 0.76, 440.0);
    const r = Radius.circular(18);
    const tail = Radius.circular(6);
    final radius = BorderRadius.only(
      topLeft: !mine && !firstInGroup ? tail : r,
      topRight: mine && !firstInGroup ? tail : r,
      bottomLeft: mine ? r : tail,
      bottomRight: mine ? tail : r,
    );
    final fg = mine ? Colors.white : p.textPrimary;
    final metaColor = mine ? Colors.white.withValues(alpha: 0.78) : p.textHint;

    final content = switch (message.type) {
      SupportMessageType.image => _ImageContent(
        message: message,
        fg: fg,
        onTap: onImageTap,
      ),
      SupportMessageType.location => _LocationContent(
        message: message,
        mine: mine,
        onOpen: onOpenMap,
      ),
      SupportMessageType.report => _ReportContent(message: message, fg: fg),
      _ => Text(
        message.text,
        style: AppTextStyles.body.copyWith(color: fg, height: 1.4),
      ),
    };
    final media =
        message.type == SupportMessageType.image ||
        message.type == SupportMessageType.location;

    final bubble = GestureDetector(
      onLongPress: message.text.isEmpty
          ? null
          : () {
              HapticFeedback.mediumImpact();
              Clipboard.setData(ClipboardData(text: message.text));
              context.showToast('Message copied', type: ToastType.info);
            },
      child: Container(
        constraints: BoxConstraints(maxWidth: maxW),
        padding: media
            ? const EdgeInsets.all(4)
            : const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          gradient: mine
              ? const LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: mine ? null : p.surfaceVariant,
          borderRadius: radius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            content,
            Padding(
              padding: media
                  ? const EdgeInsets.fromLTRB(8, 4, 8, 4)
                  : const EdgeInsets.only(top: 4),
              child: _Meta(
                message: message,
                mine: mine,
                seen: seen,
                color: metaColor,
              ),
            ),
          ],
        ),
      ),
    );

    Widget row = Padding(
      padding: EdgeInsets.only(
        top: firstInGroup ? AppSpacing.sm : 2,
        left: mine ? 48 : 0,
        right: mine ? 0 : 48,
      ),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (showSender && firstInGroup && message.senderName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 6, right: 6, bottom: 3),
              child: Text(
                message.senderName,
                style: AppTextStyles.micro.copyWith(
                  color: p.textHint,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          bubble,
        ],
      ),
    );

    if (animate && !AppMotion.reduced(context)) {
      row = row
          .animate()
          .fadeIn(duration: 220.ms)
          .slideX(
            begin: mine ? 0.18 : -0.18,
            end: 0,
            duration: 320.ms,
            curve: Curves.easeOutBack,
          )
          .scale(
            begin: const Offset(0.92, 0.92),
            alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft,
            duration: 320.ms,
            curve: Curves.easeOutBack,
          );
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: row,
    );
  }
}

/// Time + delivery ticks (clock → ✓ sent → ✓✓ seen).
class _Meta extends StatelessWidget {
  const _Meta({
    required this.message,
    required this.mine,
    required this.seen,
    required this.color,
  });

  final SupportMessage message;
  final bool mine;
  final bool seen;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final icon = message.pending
        ? Icons.schedule_rounded
        : seen
        ? Icons.done_all_rounded
        : Icons.done_rounded;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          SupportLogic.timeLabel(message.createdAt),
          style: AppTextStyles.micro.copyWith(color: color, fontSize: 10.5),
        ),
        if (mine) ...[
          const SizedBox(width: 3),
          AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              icon,
              key: ValueKey(icon),
              size: 14,
              color: seen ? const Color(0xFF7DD3FC) : color,
            ),
          ),
        ],
      ],
    );
  }
}

class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final resolved = text.toLowerCase().contains('resolved');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: resolved ? p.successSoft : p.primarySoft,
            borderRadius: AppRadius.brPill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                resolved
                    ? Icons.check_circle_rounded
                    : Icons.restart_alt_rounded,
                size: 14,
                color: resolved ? AppColors.success : AppColors.primary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.micro.copyWith(
                    color: resolved ? AppColors.success : AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImageContent extends StatelessWidget {
  const _ImageContent({required this.message, required this.fg, this.onTap});
  final SupportMessage message;
  final Color fg;
  final void Function(String url, String heroTag)? onTap;

  @override
  Widget build(BuildContext context) {
    final url = message.imageUrl;
    final tag = ChatBubble.heroTagOf(message);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: url == null ? null : () => onTap?.call(url, tag),
          child: MouseRegion(
            cursor: SystemMouseCursors.zoomIn,
            child: Hero(
              tag: tag,
              child: AppNetworkImage(
                url: url,
                width: 230,
                height: 230,
                borderRadius: BorderRadius.circular(15),
                memCacheWidth: 600,
              ),
            ),
          ),
        ),
        if (message.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Text(
              message.text,
              style: AppTextStyles.body.copyWith(color: fg),
            ),
          ),
      ],
    );
  }
}

/// Location bubble: a drawn mini-map (no paid Maps API) with a dropping
/// pin, the coordinates and "Open in Maps".
class _LocationContent extends StatelessWidget {
  const _LocationContent({
    required this.message,
    required this.mine,
    this.onOpen,
  });
  final SupportMessage message;
  final bool mine;
  final void Function(double lat, double lng)? onOpen;

  @override
  Widget build(BuildContext context) {
    final lat = message.lat ?? 0, lng = message.lng ?? 0;
    final fg = mine ? Colors.white : context.palette.textPrimary;
    return GestureDetector(
      onTap: () => onOpen?.call(lat, lng),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SizedBox(
          width: 230,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: SizedBox(
                  height: 120,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _MiniMapPainter(
                          dark: context.isDark,
                          seed: (lat * 1000 + lng * 1000).round(),
                        ),
                      ),
                      Center(
                        child:
                            const Icon(
                                  Icons.location_on_rounded,
                                  color: AppColors.error,
                                  size: 40,
                                )
                                .animate()
                                .moveY(
                                  begin: -26,
                                  end: -12,
                                  duration: 600.ms,
                                  curve: Curves.bounceOut,
                                )
                                .fadeIn(duration: 200.ms),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Row(
                  children: [
                    Icon(Icons.near_me_rounded, size: 16, color: fg),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Shared location',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            SupportLogic.coordsLabel(lat, lng),
                            style: AppTextStyles.micro.copyWith(
                              color: fg.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.open_in_new_rounded, size: 16, color: fg),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Simple street-map look: blocks, two roads, a park.
class _MiniMapPainter extends CustomPainter {
  _MiniMapPainter({required this.dark, required this.seed});
  final bool dark;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final bg = dark ? const Color(0xFF1E293B) : const Color(0xFFE8EEF5);
    final block = dark ? const Color(0xFF273449) : const Color(0xFFF8FAFC);
    final road = dark ? const Color(0xFF475569) : Colors.white;
    final park = dark ? const Color(0xFF14532D) : const Color(0xFFBBF7D0);
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final rnd = math.Random(seed);
    const cell = 34.0;
    for (var x = 0.0; x < size.width; x += cell) {
      for (var y = 0.0; y < size.height; y += cell) {
        final paint = Paint()..color = rnd.nextInt(9) == 0 ? park : block;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 3, y + 3, cell - 6, cell - 6),
            const Radius.circular(4),
          ),
          paint,
        );
      }
    }
    final roadPaint = Paint()
      ..color = road
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, size.height * 0.62),
      Offset(size.width, size.height * 0.38),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.35, 0),
      Offset(size.width * 0.55, size.height),
      roadPaint..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniMapPainter old) =>
      old.dark != dark || old.seed != seed;
}

class _ReportContent extends StatelessWidget {
  const _ReportContent({required this.message, required this.fg});
  final SupportMessage message;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final cat = message.category ?? IssueCategory.other;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: fg.withValues(alpha: 0.14),
            borderRadius: AppRadius.brPill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bug_report_rounded, size: 14, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Issue report · ${cat.label}',
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.micro.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        AppSpacing.v8,
        Text(
          message.text,
          style: AppTextStyles.body.copyWith(color: fg, height: 1.4),
        ),
      ],
    );
  }
}

/// "Support is typing…" — three dots bouncing one after another. ✨
class TypingBubble extends StatelessWidget {
  const TypingBubble({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    Widget dot(int i) {
      final d = Container(
        width: 8,
        height: 8,
        margin: const EdgeInsets.symmetric(horizontal: 2.5),
        decoration: BoxDecoration(color: p.textHint, shape: BoxShape.circle),
      );
      if (reduced) return d;
      return d
          .animate(onPlay: (c) => c.repeat())
          .moveY(
            begin: 0,
            end: -5,
            delay: (i * 160).ms,
            duration: 300.ms,
            curve: Curves.easeOut,
          )
          .then()
          .moveY(begin: 0, end: 5, duration: 300.ms, curve: Curves.easeIn)
          .then(delay: ((2 - i) * 160 + 200).ms);
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: AppSpacing.sm),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: p.surfaceVariant,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(6),
          ),
        ),
        child: Semantics(
          label: 'Support is typing',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [dot(0), dot(1), dot(2)],
          ),
        ),
      ).animate().fadeIn(duration: 200.ms).scale(begin: const Offset(0.8, 0.8)),
    );
  }
}

/// Grey placeholder bubbles while the chat loads (shimmer).
class ChatSkeleton extends StatelessWidget {
  const ChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final widths = [180.0, 120.0, 220.0, 150.0, 200.0];
    return ListView.builder(
      reverse: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.page),
      itemCount: widths.length,
      itemBuilder: (context, i) => Align(
        alignment: i.isEven ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: SkeletonBox(width: widths[i], height: 44, radius: 18),
        ),
      ),
    );
  }
}

// ═════════════════════════ Photo viewer ═════════════════════════

/// Full-screen photo: pinch / scroll to zoom, Hero from the bubble. ✨
class SupportPhotoViewer extends StatelessWidget {
  const SupportPhotoViewer({
    super.key,
    required this.url,
    required this.heroTag,
  });
  final String url;
  final String heroTag;

  static Future<void> open(BuildContext context, String url, String tag) =>
      Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black,
          transitionDuration: AppMotion.of(context, AppMotion.normal),
          pageBuilder: (_, _, _) => SupportPhotoViewer(url: url, heroTag: tag),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Hero(
                    tag: heroTag,
                    child: AppNetworkImage(url: url, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: IconButton.filledTonal(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.15),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
