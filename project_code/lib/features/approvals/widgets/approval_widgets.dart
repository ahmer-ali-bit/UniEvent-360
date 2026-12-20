import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../auth/widgets/morph_submit_button.dart' show ShakeOnTrigger;
import '../../users/widgets/overview_widgets.dart' show RecentAuditCard;
import '../logic/approval_logic.dart';

/// Rounded cover thumbnail (category icon when there is no cover).
class EventThumb extends StatelessWidget {
  const EventThumb({super.key, required this.event, this.size = 72});

  final EventModel event;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: event.coverUrl.isEmpty
          ? DecoratedBox(
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: AppRadius.brMd,
              ),
              child: Icon(
                EventCategories.byId(event.category).icon,
                color: Colors.white,
              ),
            )
          : AppNetworkImage(
              url: event.coverUrl,
              borderRadius: AppRadius.brMd,
              memCacheWidth: (size * 3).round(),
            ),
    );
  }
}

/// "Starts in ~5 hr" / "Start passed" chip, or nothing.
class _TimeAlert extends StatelessWidget {
  const _TimeAlert({required this.event, required this.now});

  final EventModel event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final left = event.startAt.difference(now);
    if (left > ApprovalLogic.soonWindow) return const SizedBox.shrink();
    final passed = !event.startAt.isAfter(now);
    return AppChip(
      dense: true,
      icon: passed ? Icons.error_outline_rounded : Icons.schedule_rounded,
      color: passed ? AppColors.error : AppColors.warning,
      label: passed ? 'Start passed' : 'In ${Formatters.duration(left)}',
    );
  }
}

/// Phone card of one submission or change request.
class ApprovalEventCard extends StatelessWidget {
  const ApprovalEventCard({
    super.key,
    required this.event,
    required this.now,
    required this.onTap,
  });

  final EventModel event;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final change = e.pendingChange;
    final small = AppTextStyles.caption.copyWith(color: p.textSecondary);
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Icon(icon, size: 14, color: p.textHint),
          AppSpacing.h4,
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: small,
            ),
          ),
        ],
      ),
    );
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EventThumb(event: e, size: 76),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    line(Icons.person_outline_rounded, e.organizerName),
                    line(
                      Icons.calendar_today_outlined,
                      '${Formatters.date(e.startAt)} • '
                      '${Formatters.time(e.startAt)}',
                    ),
                    line(
                      e.venueId.isEmpty
                          ? Icons.travel_explore_rounded
                          : Icons.location_on_outlined,
                      e.venueName,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.textHint),
            ],
          ),
          if (change != null) ...[AppSpacing.v8, _ChangeLine(event: e)],
          AppSpacing.v8,
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                change == null
                    ? 'Submitted '
                          '${Formatters.relative(ApprovalLogic.submittedAt(e), now: now)}'
                    : 'Requested '
                          '${Formatters.relative(change.requestedAt, now: now)}',
                style: AppTextStyles.micro.copyWith(color: p.textHint),
              ),
              if (e.venueId.isEmpty)
                const AppChip(
                  dense: true,
                  icon: Icons.travel_explore_rounded,
                  label: 'Other place',
                  color: AppColors.info,
                ),
              if (change == null) _TimeAlert(event: e, now: now),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Postpone · 24 May → 2 Jun" + reason.
class _ChangeLine extends StatelessWidget {
  const _ChangeLine({required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = event.pendingChange;
    if (c == null) return const SizedBox.shrink();
    final cancel = c.type == PendingChangeType.cancel;
    final color = cancel ? AppColors.error : AppColors.accent;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: AppRadius.brSm,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                cancel ? Icons.event_busy_rounded : Icons.update_rounded,
                size: 16,
                color: color,
              ),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  '${c.type.label} request',
                  style: AppTextStyles.caption.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.v4,
          Text(
            ApprovalLogic.changeSummary(event) ?? '',
            style: AppTextStyles.caption.copyWith(color: p.textPrimary),
          ),
          Text(
            c.reason,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Icon + colour of an audit action (event decisions, venues, users).
(IconData, Color) activityStyle(AuditAction a) => switch (a) {
  AuditAction.eventApproved => (Icons.check_circle_rounded, AppColors.success),
  AuditAction.eventRejected => (Icons.cancel_rounded, AppColors.error),
  AuditAction.postponeApproved => (Icons.update_rounded, AppColors.accent),
  AuditAction.cancelApproved => (Icons.event_busy_rounded, AppColors.error),
  AuditAction.changeDeclined => (
    Icons.do_not_disturb_on_outlined,
    AppColors.warning,
  ),
  AuditAction.venueCreated ||
  AuditAction.venueUpdated => (Icons.location_city_rounded, AppColors.info),
  AuditAction.venueDeactivated => (Icons.location_off_rounded, AppColors.error),
  _ => RecentAuditCard.styleOf(a),
};

/// Phone History row.
class HistoryTile extends StatelessWidget {
  const HistoryTile({
    super.key,
    required this.log,
    required this.now,
    required this.onTap,
  });

  final AuditLogModel log;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = activityStyle(log.action);
    final reason = log.reason;
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.targetName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${log.action.label} by ${log.actorName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: color),
                ),
                if (reason != null && reason.isNotEmpty)
                  Text(
                    reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          AppSpacing.h8,
          Text(
            Formatters.relative(log.createdAt, now: now),
            style: AppTextStyles.micro.copyWith(color: p.textHint),
          ),
        ],
      ),
    );
  }
}

/// ✨ Web table row: tints on hover, whole row clickable.
class _HoverRow extends StatefulWidget {
  const _HoverRow({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: _hover ? p.primarySoft.withValues(alpha: 0.5) : p.surface,
            border: Border(
              bottom: BorderSide(color: p.border.withValues(alpha: 0.6)),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Web table for the Approvals tabs. [columns] = (title, flex); width 0
/// flex = the fixed action column.
class ApprovalTable extends StatelessWidget {
  const ApprovalTable({super.key, required this.columns, required this.rows});

  final List<(String, int)> columns;
  final List<({Key key, VoidCallback onTap, List<Widget> cells})> rows;

  static const double actionWidth = 120;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final head = AppTextStyles.caption.copyWith(
      color: p.textSecondary,
      fontWeight: FontWeight.w600,
    );
    Widget cell((String, int) c, Widget child) => c.$2 == 0
        ? SizedBox(width: actionWidth, child: child)
        : Expanded(flex: c.$2, child: child);
    return Column(
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          decoration: BoxDecoration(
            color: p.surfaceVariant.withValues(alpha: 0.6),
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: Row(
            children: [
              for (final c in columns) cell(c, Text(c.$1, style: head)),
            ],
          ),
        ),
        for (var i = 0; i < rows.length; i++)
          _HoverRow(
            key: rows[i].key,
            onTap: rows[i].onTap,
            child: Row(
              children: [
                for (var j = 0; j < columns.length; j++)
                  cell(
                    columns[j],
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: rows[i].cells[j],
                    ),
                  ),
              ],
            ),
          ).staggered(i),
      ],
    );
  }

  /// Title + sub line cell.
  static Widget text(
    BuildContext context,
    String title, [
    String? sub,
    Color? color,
  ]) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.body.copyWith(color: color ?? p.textPrimary),
        ),
        if (sub != null && sub.isNotEmpty)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
      ],
    );
  }

  /// Thumbnail + title + category cell.
  static Widget event(BuildContext context, EventModel e, DateTime now) {
    final p = context.palette;
    return Row(
      children: [
        EventThumb(event: e, size: 48),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      EventCategories.byId(e.category).label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                  AppSpacing.h8,
                  if (e.pendingChange == null) _TimeAlert(event: e, now: now),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Widget decision(AuditAction a) {
    final (icon, color) = activityStyle(a);
    return Align(
      alignment: Alignment.centerLeft,
      child: AppChip(dense: true, icon: icon, color: color, label: a.label),
    );
  }

  static Widget reviewButton(VoidCallback onTap, {String label = 'Review'}) =>
      AppButton(
        label: label,
        size: AppButtonSize.sm,
        variant: AppButtonVariant.outline,
        onPressed: onTap,
      );
}

/// "Validation Checks" panel with live results.
class ValidationChecksCard extends StatelessWidget {
  const ValidationChecksCard({
    super.key,
    required this.checks,
    required this.loading,
  });

  final List<ReviewCheck> checks;
  final bool loading;

  static (IconData, Color) styleOf(CheckLevel l) => switch (l) {
    CheckLevel.ok => (Icons.check_circle_rounded, AppColors.success),
    CheckLevel.info => (Icons.info_rounded, AppColors.info),
    CheckLevel.warning => (Icons.warning_amber_rounded, AppColors.warning),
    CheckLevel.blocker => (Icons.cancel_rounded, AppColors.error),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final blockers = checks.where((c) => c.level == CheckLevel.blocker).length;
    final warnings = checks.where((c) => c.level == CheckLevel.warning).length;
    final (String summary, Color color) = blockers > 0
        ? ('$blockers blocking', AppColors.error)
        : warnings > 0
        ? ('$warnings to note', AppColors.warning)
        : ('All clear', AppColors.success);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Validation Checks',
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
              ),
              if (!loading)
                AppChip(
                  dense: true,
                  label: summary,
                  color: color,
                ).animate().fadeIn().scale(begin: const Offset(0.8, 0.8)),
            ],
          ),
          AppSpacing.v12,
          if (loading)
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.md),
                child: Row(
                  children: [
                    SkeletonBox(width: 22, height: 22, radius: 11),
                    AppSpacing.h12,
                    Expanded(child: SkeletonBox(height: 14)),
                  ],
                ),
              )
          else
            for (final (i, c) in checks.indexed)
              _CheckRow(check: c).staggered(i),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.check});
  final ReviewCheck check;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = ValidationChecksCard.styleOf(check.level);
    final detail = check.detail;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22).animate().scale(
            begin: const Offset(0.4, 0.4),
            curve: Curves.elasticOut,
            duration: 700.ms,
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  check.label,
                  style: AppTextStyles.body.copyWith(
                    color: check.level == CheckLevel.blocker
                        ? AppColors.error
                        : p.textPrimary,
                    fontWeight: check.level == CheckLevel.ok
                        ? FontWeight.w400
                        : FontWeight.w600,
                  ),
                ),
                if (detail != null && detail.isNotEmpty)
                  Text(
                    detail,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Organizer Information": photo, name ✓, past events, rating, email and
/// phone (call / WhatsApp / copy).
class OrganizerInfoCard extends StatelessWidget {
  const OrganizerInfoCard({
    super.key,
    required this.organizer,
    required this.fallbackName,
    required this.loading,
  });

  final UserModel? organizer;
  final String fallbackName;
  final bool loading;

  /// `+923001234567` → `+92 300 1234567`.
  static String prettyPhone(String e164) {
    final m = RegExp(r'^\+92(\d{3})(\d{7})$').firstMatch(e164);
    return m == null ? e164 : '+92 ${m[1]} ${m[2]}';
  }

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      context.showToast('Could not open the app', type: ToastType.error);
    }
  }

  Future<void> _copy(BuildContext context, String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.selectionClick();
    if (context.mounted) {
      context.showToast('$what copied', type: ToastType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final u = organizer;
    final avg = u?.avgRating;
    final verified = ApprovalLogic.isActiveOrganizer(u);
    Widget action(IconData icon, String tip, VoidCallback onTap) => IconButton(
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      color: p.textSecondary,
      onPressed: onTap,
      icon: Icon(icon),
    );
    Widget contact(
      IconData icon,
      String text, {
      VoidCallback? onTap,
      List<Widget> actions = const [],
    }) => InkWell(
      borderRadius: AppRadius.brSm,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            Icon(icon, size: 18, color: p.textSecondary),
            AppSpacing.h12,
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(
                  color: onTap == null ? p.textHint : AppColors.primary,
                  fontStyle: onTap == null ? FontStyle.italic : null,
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Organizer Information',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v12,
          Row(
            children: [
              AppAvatar(
                imageUrl: u?.photoUrl,
                name: u?.name ?? fallbackName,
                size: 64,
                borderColor: verified ? AppColors.primary : null,
              ),
              AppSpacing.h16,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            u?.name ?? fallbackName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (verified) ...[
                          AppSpacing.h4,
                          const Tooltip(
                            message: 'Active organizer',
                            child: Icon(
                              Icons.verified_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.only(top: AppSpacing.xs),
                        child: SkeletonBox(width: 120, height: 12),
                      )
                    else ...[
                      Text(
                        'Past events: ${u?.eventsOrganized ?? 0}',
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      AppSpacing.v4,
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 18,
                            color: AppColors.gold,
                          ),
                          AppSpacing.h4,
                          Flexible(
                            child: Text(
                              avg == null
                                  ? 'No ratings yet'
                                  : '${avg.toStringAsFixed(1)} / 5 '
                                        '(${u?.ratingCount} reviews)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (u != null) ...[
            AppSpacing.v12,
            if (u.email.isNotEmpty)
              contact(
                Icons.mail_outline_rounded,
                u.email,
                onTap: () =>
                    _open(context, Uri(scheme: 'mailto', path: u.email)),
                actions: [
                  action(
                    Icons.copy_rounded,
                    'Copy email',
                    () => _copy(context, u.email, 'Email'),
                  ),
                ],
              ),
            if (u.phone.isEmpty)
              contact(Icons.phone_outlined, 'Phone number not added')
            else
              contact(
                Icons.phone_outlined,
                prettyPhone(u.phone),
                onTap: () => _open(context, Uri(scheme: 'tel', path: u.phone)),
                actions: [
                  action(
                    Icons.chat_outlined,
                    'WhatsApp',
                    () => _open(
                      context,
                      Uri.https('wa.me', '/${u.phone.replaceAll('+', '')}'),
                    ),
                  ),
                  action(
                    Icons.copy_rounded,
                    'Copy number',
                    () => _copy(context, u.phone, 'Number'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// The Postpone / Cancel request being reviewed.
class ChangeRequestCard extends StatelessWidget {
  const ChangeRequestCard({super.key, required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = event.pendingChange;
    if (c == null) return const SizedBox.shrink();
    final notes = c.notes;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Change Request',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v12,
          _ChangeLine(event: event),
          if (notes != null && notes.isNotEmpty) ...[
            AppSpacing.v8,
            Text(
              notes,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ],
          AppSpacing.v8,
          Text(
            'Requested ${Formatters.relative(c.requestedAt)}',
            style: AppTextStyles.micro.copyWith(color: p.textHint),
          ),
        ],
      ),
    );
  }
}

/// Read-only review: who decided and why.
class DecisionBanner extends StatelessWidget {
  const DecisionBanner({super.key, required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final last = e.statusHistory.isEmpty ? null : e.statusHistory.last;
    final by = last == null
        ? ''
        : ' by ${last.byName} · ${Formatters.relative(last.at)}';
    final (BannerType type, String title) = switch (e.status) {
      EventStatus.approved => (BannerType.success, 'Approved$by'),
      EventStatus.rejected => (BannerType.error, 'Rejected$by'),
      EventStatus.postponed => (BannerType.warning, 'Postponed$by'),
      EventStatus.cancelled => (BannerType.error, 'Cancelled$by'),
      EventStatus.completed => (BannerType.info, 'Completed'),
      _ => (BannerType.info, e.status.label),
    };
    final note = e.rejectionReason ?? e.adminFeedback;
    return InfoBanner(
      type: type,
      title: title,
      message: note == null || note.isEmpty
          ? 'This event is no longer waiting for review.'
          : note,
    );
  }
}

/// What the admin typed in the Reject / Decline form.
typedef RejectInput = ({String reason, String? feedback});

/// Reject Event form: reason* + quick chips + optional feedback.
/// Phone → bottom sheet, wide → dialog.
Future<RejectInput?> showRejectForm(
  BuildContext context, {
  required bool wide,
  String title = 'Reject Event',
  String confirmLabel = 'Submit Rejection',
  bool quickReasons = true,
  bool feedback = true,
}) {
  final form = _RejectForm(
    confirmLabel: confirmLabel,
    quickReasons: quickReasons,
    feedback: feedback,
  );
  if (!wide) {
    return AppBottomSheet.show<RejectInput>(
      context,
      title: title,
      trailing: IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded, color: AppColors.error),
      ),
      child: form,
    );
  }
  return showDialog<RejectInput>(
    context: context,
    builder: (ctx) => Dialog(
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: AppTextStyles.h3.copyWith(
                        color: ctx.palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
              AppSpacing.v12,
              form,
            ],
          ),
        ),
      ),
    ),
  );
}

class _RejectForm extends StatefulWidget {
  const _RejectForm({
    required this.confirmLabel,
    required this.quickReasons,
    required this.feedback,
  });

  final String confirmLabel;
  final bool quickReasons;
  final bool feedback;

  @override
  State<_RejectForm> createState() => _RejectFormState();
}

class _RejectFormState extends State<_RejectForm> {
  final _reason = TextEditingController();
  final _feedback = TextEditingController();
  String? _chip;
  String? _error;
  int _shake = 0;

  @override
  void dispose() {
    _reason.dispose();
    _feedback.dispose();
    super.dispose();
  }

  void _pick(String label, String text) {
    HapticFeedback.selectionClick();
    setState(() {
      _chip = label;
      _error = null;
      _reason.text = text;
    });
  }

  void _submit() {
    final err = ApprovalLogic.reasonError(_reason.text);
    if (err != null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _error = err;
        _shake++;
      });
      return;
    }
    final fb = _feedback.text.trim();
    Navigator.of(context).pop<RejectInput>((
      reason: _reason.text.trim(),
      feedback: fb.isEmpty ? null : fb,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShakeOnTrigger(
          trigger: _shake,
          child: AppTextField(
            label: 'Reason',
            isRequired: true,
            hint: 'Please provide a clear reason…',
            controller: _reason,
            maxLines: 4,
            minLines: 3,
            maxLength: ApprovalLogic.reasonMax,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.fast),
          child: switch (_error) {
            null => const SizedBox(width: double.infinity),
            final err => Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                err,
                style: AppTextStyles.caption.copyWith(color: AppColors.error),
              ),
            ),
          },
        ),
        if (widget.quickReasons) ...[
          AppSpacing.v8,
          Text.rich(
            TextSpan(
              text: 'Common reasons ',
              style: AppTextStyles.caption.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              children: [
                TextSpan(
                  text: '(tap to select)',
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
              ],
            ),
          ),
          AppSpacing.v8,
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (label, text) in ApprovalLogic.quickReasons)
                SelectableChip(
                  label: label,
                  selected: _chip == label,
                  selectedColor: AppColors.error,
                  onSelected: (_) => _pick(label, text),
                ),
            ],
          ),
        ],
        if (widget.feedback) ...[
          AppSpacing.v16,
          AppTextField(
            label: 'Feedback for the organizer (optional)',
            hint: 'Tips to improve and resubmit',
            controller: _feedback,
            maxLines: 3,
            minLines: 2,
            maxLength: ApprovalLogic.feedbackMax,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
        AppSpacing.v16,
        AppButton.danger(
          label: widget.confirmLabel,
          icon: Icons.close_rounded,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// "1 of 5  ‹ ›" queue navigation.
class QueueNavigator extends StatelessWidget {
  const QueueNavigator({
    super.key,
    required this.label,
    required this.onPrev,
    required this.onNext,
  });

  final String label;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget btn(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      style: IconButton.styleFrom(
        side: BorderSide(color: p.border),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brSm),
      ),
      icon: Icon(icon, size: 20),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.fast),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.4),
                end: Offset.zero,
              ).animate(a),
              child: c,
            ),
          ),
          child: Text(
            label,
            key: ValueKey(label),
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ),
        ),
        AppSpacing.h8,
        btn(Icons.chevron_left_rounded, 'Previous (←)', onPrev),
        AppSpacing.h4,
        btn(Icons.chevron_right_rounded, 'Next (→)', onNext),
      ],
    );
  }
}
