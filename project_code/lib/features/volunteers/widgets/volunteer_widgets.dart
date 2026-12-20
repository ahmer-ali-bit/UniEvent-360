import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/models/volunteer_models.dart';
import '../../inventory/widgets/inventory_widgets.dart';
import '../logic/volunteer_logic.dart';

const List<Color> _gateColors = [
  AppColors.primary,
  AppColors.info,
  AppColors.accent,
  AppColors.success,
  AppColors.roleSuperAdmin,
  AppColors.roleOrganizer,
  AppColors.warning,
];

/// Gate 1 indigo, Gate 2 blue, Gate 3 orange, … (repeats).
Color gateColor(String gate) {
  final n = VolunteerLogic.gateNumber(gate);
  return _gateColors[(n <= 0 ? 0 : n - 1) % _gateColors.length];
}

/// Filled pill in the gate's colour.
class GateChip extends StatelessWidget {
  const GateChip({super.key, required this.gate});

  final String gate;

  @override
  Widget build(BuildContext context) =>
      SoftPill(label: gate, color: Colors.white, background: gateColor(gate));
}

/// Avatar with the green "on duty" dot.
class VolunteerAvatar extends StatelessWidget {
  const VolunteerAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.online = false,
    this.size = 46,
  });

  final String name;
  final String? photoUrl;
  final bool online;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dot = size * 0.26;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AppAvatar(name: name, imageUrl: photoUrl, size: size),
          Positioned(
            right: 0,
            bottom: 0,
            child: AnimatedScale(
              scale: online ? 1 : 0,
              duration: AppMotion.normal,
              curve: AppMotion.bounce,
              child: Container(
                width: dot,
                height: dot,
                decoration: BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "● On Duty" / "● Off Duty".
class DutyDot extends StatelessWidget {
  const DutyDot({super.key, required this.onDuty});

  final bool onDuty;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = onDuty ? AppColors.success : p.textHint;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: AppMotion.normal,
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        AppSpacing.h4,
        Text(
          onDuty ? 'On Duty' : 'Off Duty',
          style: AppTextStyles.micro.copyWith(
            color: onDuty ? AppColors.success : p.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// One card of "Current Volunteers".
class VolunteerCard extends StatelessWidget {
  const VolunteerCard({
    super.key,
    required this.assignment,
    required this.onDuty,
    required this.scansToday,
    required this.onTap,
    this.onEdit,
    this.onRemove,
    this.busy = false,
  });

  final VolunteerAssignment assignment;
  final bool onDuty;
  final int scansToday;
  final VoidCallback onTap;

  /// Null = the team can't change (ended event).
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assignment;
    return CleanCard(
      onTap: onTap,
      semanticLabel: '${a.volunteerName}, ${a.gate}',
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          VolunteerAvatar(name: a.volunteerName, online: onDuty),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.volunteerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (a.rollNumber.isNotEmpty)
                  Text(
                    a.rollNumber,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                  ),
                AppSpacing.v4,
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GateChip(gate: a.gate),
                    Text(
                      '$scansToday scans today',
                      style: AppTextStyles.micro.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              DutyDot(onDuty: onDuty),
              AppSpacing.v8,
              if (busy)
                const SizedBox.square(
                  dimension: 28,
                  child: Padding(
                    padding: EdgeInsets.all(5),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (onEdit != null || onRemove != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RoundAction(
                      icon: Icons.edit_outlined,
                      tooltip: 'Change gate',
                      color: AppColors.primary,
                      onTap: onEdit,
                    ),
                    AppSpacing.h8,
                    _RoundAction(
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Remove volunteer',
                      color: AppColors.error,
                      onTap: onRemove,
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: AppPressable(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }
}

/// One search result of "Add New Volunteer".
class CandidateTile extends StatelessWidget {
  const CandidateTile({
    super.key,
    required this.user,
    required this.kind,
    required this.onAction,
    this.busy = false,
  });

  final UserModel user;
  final VolunteerCandidate kind;

  /// Null = the team can't change.
  final VoidCallback? onAction;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final status = switch (kind) {
      VolunteerCandidate.makeVolunteer => 'Not a volunteer',
      VolunteerCandidate.assign => 'Already a volunteer',
      VolunteerCandidate.assigned => 'On this team',
      VolunteerCandidate.notAllowed => 'Can’t volunteer',
    };
    final Widget action = switch (kind) {
      VolunteerCandidate.makeVolunteer => PillButton(
        label: 'Make Volunteer',
        style: PillButtonStyle.soft,
        color: AppColors.accent,
        height: 36,
        onPressed: busy ? null : onAction,
      ),
      VolunteerCandidate.assign => PillButton(
        label: 'Assign to Event',
        style: PillButtonStyle.soft,
        height: 36,
        onPressed: busy ? null : onAction,
      ),
      VolunteerCandidate.assigned => const SoftPill(
        label: 'Added',
        icon: Icons.check_rounded,
        color: AppColors.success,
      ),
      VolunteerCandidate.notAllowed => const SizedBox.shrink(),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          AppAvatar(name: user.name, imageUrl: user.photoUrl, size: 42),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (user.rollNumber case final r? when r.isNotEmpty)
                  Text(
                    r,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                  ),
                Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.micro.copyWith(color: p.textHint),
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          if (busy)
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            action,
        ],
      ),
    );
  }
}

/// Gate chips + "+ Gate".
class GatePicker extends StatelessWidget {
  const GatePicker({
    super.key,
    required this.gates,
    required this.selected,
    required this.onSelected,
    this.onAdd,
    this.canRemove,
    this.onRemove,
  });

  final List<String> gates;
  final String selected;
  final ValueChanged<String> onSelected;
  final VoidCallback? onAdd;

  /// Gates showing a small × (null = none).
  final bool Function(String gate)? canRemove;
  final ValueChanged<String>? onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final g in gates)
          Semantics(
            button: true,
            selected: g == selected,
            child: AppPressable(
              onTap: () => onSelected(g),
              child: AnimatedContainer(
                duration: AppMotion.fast,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: g == selected
                      ? gateColor(g)
                      : gateColor(g).withValues(alpha: 0.12),
                  borderRadius: AppRadius.brPill,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      g,
                      style: AppTextStyles.caption.copyWith(
                        color: g == selected ? Colors.white : gateColor(g),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (onRemove != null && (canRemove?.call(g) ?? false)) ...[
                      AppSpacing.h4,
                      Tooltip(
                        message: 'Delete $g',
                        child: InkResponse(
                          onTap: () => onRemove!(g),
                          radius: 14,
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: g == selected ? Colors.white : gateColor(g),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (onAdd case final add?)
          Tooltip(
            message: 'Add another gate',
            child: AppPressable(
              onTap: add,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  borderRadius: AppRadius.brPill,
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 14, color: p.textSecondary),
                    AppSpacing.h4,
                    Text(
                      'Gate',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Animated ring with a number inside (Total / Valid / Rejected / %).
class ScanRing extends StatelessWidget {
  const ScanRing({
    super.key,
    required this.value,
    required this.ratio,
    required this.label,
    required this.color,
    this.size = 70,
  });

  final String value;
  final double ratio;
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio.clamp(0, 1)),
            duration: AppMotion.slow * 2,
            curve: AppMotion.enter,
            builder: (context, v, _) => SizedBox.square(
              dimension: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: v,
                    strokeWidth: 5,
                    strokeCap: StrokeCap.round,
                    color: color,
                    backgroundColor: p.surfaceVariant,
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: FittedBox(
                        child: Text(
                          value,
                          style: AppTextStyles.title.copyWith(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppSpacing.v8,
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: AppTextStyles.micro.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Gradient header: avatar, name, roll, gate.
class VolunteerHeroCard extends StatelessWidget {
  const VolunteerHeroCard({
    super.key,
    required this.assignment,
    required this.onDuty,
    this.photoUrl,
  });

  final VolunteerAssignment assignment;
  final bool onDuty;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final a = assignment;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: AppRadius.brLg,
      ),
      child: Row(
        children: [
          VolunteerAvatar(
            name: a.volunteerName,
            photoUrl: photoUrl,
            online: onDuty,
            size: 60,
          ),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.volunteerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.h3.copyWith(color: Colors.white),
                ),
                if (a.rollNumber.isNotEmpty)
                  Text(
                    a.rollNumber,
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                AppSpacing.v8,
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    SoftPill(
                      label: a.gate,
                      color: Colors.white,
                      background: Colors.white.withValues(alpha: 0.2),
                    ),
                    if (!a.isActive)
                      SoftPill(
                        label: 'Removed',
                        color: Colors.white,
                        background: AppColors.error.withValues(alpha: 0.7),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "On Duty · Since 02:00 PM" + "02:34 hrs Total Today".
class DutyStatusCard extends StatelessWidget {
  const DutyStatusCard({
    super.key,
    required this.open,
    required this.minutesToday,
  });

  final DutyLog? open;
  final int minutesToday;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = open != null;
    final color = on ? AppColors.success : p.textHint;
    final status = Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(
            on ? Icons.person_rounded : Icons.person_off_outlined,
            color: color,
          ),
        ),
        AppSpacing.h12,
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                on ? 'On Duty' : 'Off Duty',
                style: AppTextStyles.title.copyWith(
                  color: on ? AppColors.success : p.textPrimary,
                ),
              ),
              Text(switch (open) {
                final l? => 'Since ${Formatters.time(l.checkInAt)}',
                null => 'Not checked in',
              }, style: AppTextStyles.caption.copyWith(color: p.textSecondary)),
            ],
          ),
        ),
      ],
    );
    final total = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule_rounded, size: 20, color: p.textSecondary),
        AppSpacing.h8,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                text: VolunteerLogic.clock(minutesToday),
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
                children: [
                  TextSpan(
                    text: ' hrs',
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Total Today',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      ],
    );
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < 300
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [status, AppSpacing.v12, total],
              )
            : Row(
                children: [
                  Expanded(child: status),
                  AppSpacing.h12,
                  total,
                ],
              ),
      ),
    );
  }
}

/// One check-in → check-out session.
class DutyLogTile extends StatelessWidget {
  const DutyLogTile({super.key, required this.log, required this.now});

  final DutyLog log;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = log;
    final today = DateUtilsX.isToday(l.checkInAt, now: now);
    Widget time(String label, String value, Color dot) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            AppSpacing.h4,
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      ],
    );
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${Formatters.date(l.checkInAt)}${today ? ' (Today)' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                VolunteerLogic.hoursLabel(
                  VolunteerLogic.sessionMinutes(l, now),
                ),
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          AppSpacing.v8,
          Row(
            children: [
              Expanded(
                child: time(
                  'Check-in',
                  Formatters.time(l.checkInAt),
                  AppColors.success,
                ),
              ),
              Icon(Icons.arrow_right_alt_rounded, color: p.textHint),
              AppSpacing.h8,
              Expanded(
                child: time('Check-out', switch (l.checkOutAt) {
                  final o? => Formatters.time(o),
                  null => 'On duty now',
                }, l.checkOutAt == null ? AppColors.warning : AppColors.error),
              ),
            ],
          ),
          AppSpacing.v8,
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              if (l.locationVerified)
                const SoftPill(
                  label: 'GPS verified',
                  color: AppColors.success,
                  icon: Icons.verified_user_outlined,
                )
              else
                SoftPill(
                  label: switch (l.distanceMeters) {
                    final m? =>
                      'Not verified · ${Formatters.distance(m.toDouble())}',
                    null => 'Not verified · no GPS',
                  },
                  color: AppColors.warning,
                  icon: Icons.wrong_location_outlined,
                ),
              if (l.autoClosed)
                const SoftPill(
                  label: 'Auto-closed',
                  color: AppColors.info,
                  icon: Icons.history_toggle_off_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet (phone) / dialog (web): choose a new gate.
Future<String?> showGatePicker(
  BuildContext context, {
  required bool wide,
  required String name,
  required List<String> gates,
  required String current,
}) {
  var options = gates;
  var selected = current;
  return showInventoryPanel<String>(
    context,
    wide: wide,
    title: 'Change gate',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Where should $name scan tickets?',
            style: AppTextStyles.body.copyWith(
              color: ctx.palette.textSecondary,
            ),
          ),
          AppSpacing.v16,
          GatePicker(
            gates: options,
            selected: selected,
            onSelected: (g) => set(() => selected = g),
            onAdd: options.length < VolunteerLogic.maxGates
                ? () => set(() {
                    options = VolunteerLogic.gates(options, 1);
                    selected = options.last;
                  })
                : null,
          ),
          AppSpacing.v24,
          AppButton(
            label: selected == current ? 'Keep $current' : 'Move to $selected',
            icon: Icons.check_rounded,
            onPressed: () => Navigator.of(ctx).pop(selected),
          ),
        ],
      ),
    ),
  );
}

/// Bottom sheet (phone) / dialog (web): write a message.
Future<String?> showMessageComposer(
  BuildContext context, {
  required bool wide,
  required String name,
}) {
  return showInventoryPanel<String>(
    context,
    wide: wide,
    title: 'Message $name',
    builder: (ctx) => _MessageForm(name: name),
  );
}

class _MessageForm extends StatefulWidget {
  const _MessageForm({required this.name});

  final String name;

  @override
  State<_MessageForm> createState() => _MessageFormState();
}

class _MessageFormState extends State<_MessageForm> {
  final _text = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    if (_form.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_text.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Message',
            hint: 'e.g. Please move to Gate 2 at 3 PM',
            controller: _text,
            maxLines: 4,
            minLines: 3,
            maxLength: VolunteerLogic.messageMax,
            showCounter: true,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            validator: (v) => VolunteerLogic.messageError(v ?? ''),
          ),
          AppSpacing.v8,
          Text(
            '${widget.name} gets it as an in-app notification.',
            style: AppTextStyles.caption.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
          AppSpacing.v16,
          AppButton(label: 'Send', icon: Icons.send_rounded, onPressed: _send),
        ],
      ),
    );
  }
}
