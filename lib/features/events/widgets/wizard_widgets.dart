import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/interest_tags.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/venue_slot.dart';
import '../../../providers/event_form_provider.dart';
import '../logic/event_form_logic.dart';

/// "Saving…" / "Draft saved" / "Not saved · Retry" next to the step title.
class DraftSaveIndicator extends StatelessWidget {
  const DraftSaveIndicator({super.key, required this.state, this.onRetry});

  final DraftSaveState state;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (IconData? icon, String text, Color color) = switch (state) {
      DraftSaveState.idle => (null, '', p.textHint),
      DraftSaveState.saving => (
        Icons.cloud_upload_outlined,
        'Saving…',
        p.textHint,
      ),
      DraftSaveState.saved => (
        Icons.cloud_done_outlined,
        'Draft saved',
        AppColors.success,
      ),
      DraftSaveState.failed => (
        Icons.cloud_off_outlined,
        'Not saved · Retry',
        AppColors.error,
      ),
    };
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SizeTransition(
          sizeFactor: a,
          axis: Axis.horizontal,
          child: child,
        ),
      ),
      child: icon == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : InkWell(
              key: ValueKey(state),
              onTap: state == DraftSaveState.failed ? onRetry : null,
              borderRadius: AppRadius.brPill,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: color),
                    const SizedBox(width: 4),
                    Text(
                      text,
                      style: AppTextStyles.micro.copyWith(color: color),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Phone header (design): progress bar + "25%", step title and hint.
class WizardHeader extends StatelessWidget {
  const WizardHeader({
    super.key,
    required this.step,
    this.draftState = DraftSaveState.idle,
    this.onRetrySave,
    this.showBar = true,
  });

  final int step;
  final DraftSaveState draftState;
  final VoidCallback? onRetrySave;

  /// Web shows the progress in the step rail instead.
  final bool showBar;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = (step + 1) / EventFormLogic.stepCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBar) ...[
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: AppRadius.brPill,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: value),
                    duration: AppMotion.of(context, AppMotion.slow),
                    curve: AppMotion.emphasized,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      backgroundColor: p.primarySoft,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              AppSpacing.h12,
              Text(
                '${(value * 100).round()}%',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ),
          AppSpacing.v20,
        ],
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0.06, 0),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey(step),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Step ${step + 1}: ${EventFormLogic.stepTitles[step]}',
                      style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DraftSaveIndicator(state: draftState, onRetry: onRetrySave),
                ],
              ),
              AppSpacing.v4,
              Text(
                EventFormLogic.stepHints[step],
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "1 of 4" pill in the app bar.
class StepCountChip extends StatelessWidget {
  const StepCountChip({super.key, required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: AppRadius.brPill,
        border: Border.all(color: p.border),
      ),
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.fast),
        transitionBuilder: (child, a) =>
            ScaleTransition(scale: a, child: child),
        child: Text(
          '${step + 1} of ${EventFormLogic.stepCount}',
          key: ValueKey(step),
          style: AppTextStyles.caption.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Web: vertical list of the 4 steps (done ✓ / current / locked).
class WizardStepRail extends StatelessWidget {
  const WizardStepRail({
    super.key,
    required this.step,
    required this.stepsDone,
    required this.canOpen,
    required this.onOpen,
  });

  final int step;
  final int stepsDone;
  final bool Function(int step) canOpen;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = (step + 1) / EventFormLogic.stepCount;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Progress',
                  style: AppTextStyles.label.copyWith(color: p.textSecondary),
                ),
              ),
              Text(
                '${(value * 100).round()}%',
                style: AppTextStyles.label.copyWith(color: AppColors.primary),
              ),
            ],
          ),
          AppSpacing.v8,
          ClipRRect(
            borderRadius: AppRadius.brPill,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: AppMotion.of(context, AppMotion.slow),
              curve: AppMotion.emphasized,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                backgroundColor: p.primarySoft,
                color: AppColors.primary,
              ),
            ),
          ),
          AppSpacing.v16,
          for (var i = 0; i < EventFormLogic.stepCount; i++)
            _StepRow(
              index: i,
              current: i == step,
              done: i < stepsDone && i != step,
              enabled: canOpen(i),
              onTap: () => onOpen(i),
            ),
        ],
      ),
    );
  }
}

class _StepRow extends StatefulWidget {
  const _StepRow({
    required this.index,
    required this.current,
    required this.done,
    required this.enabled,
    required this.onTap,
  });

  final int index;
  final bool current;
  final bool done;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_StepRow> createState() => _StepRowState();
}

class _StepRowState extends State<_StepRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final i = widget.index;
    final active = widget.current;
    final color = active || widget.done ? AppColors.primary : p.textHint;
    return MouseRegion(
      cursor: widget.enabled && !active
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.enabled && !active ? widget.onTap : null,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          margin: const EdgeInsets.only(bottom: AppSpacing.xs),
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: active
                ? p.primarySoft
                : (_hover && widget.enabled ? p.surfaceVariant : null),
            borderRadius: AppRadius.brMd,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.normal),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.done || active ? AppColors.primary : p.surface,
                  border: Border.all(color: color, width: 1.5),
                ),
                child: widget.done
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: Colors.white,
                      )
                    : Text(
                        '${i + 1}',
                        style: AppTextStyles.label.copyWith(
                          color: active ? Colors.white : color,
                        ),
                      ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      EventFormLogic.stepTitles[i],
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: widget.enabled || active
                            ? p.textPrimary
                            : p.textHint,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      EventFormLogic.stepHints[i],
                      style: AppTextStyles.micro.copyWith(
                        color: p.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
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

/// Live anti-clash result under the venue.
class ClashStatusView extends StatelessWidget {
  const ClashStatusView({
    super.key,
    required this.status,
    required this.slot,
    required this.eventStart,
  });

  final ClashStatus status;
  final VenueSlot? slot;
  final DateTime eventStart;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = slot;
    final (
      IconData? icon,
      String text,
      Color color,
      Color bg,
    ) = switch (status) {
      ClashStatus.idle => (null, '', p.textHint, p.surface),
      ClashStatus.checking => (
        null,
        'Checking venue availability…',
        p.textSecondary,
        p.surfaceVariant,
      ),
      ClashStatus.free => (
        Icons.check_circle_rounded,
        'Venue available for this time',
        AppColors.success,
        p.successSoft,
      ),
      ClashStatus.clash => (
        Icons.event_busy_rounded,
        s == null ? 'Time clash' : EventFormLogic.clashMessage(s, eventStart),
        AppColors.error,
        p.errorSoft,
      ),
      ClashStatus.failed => (
        Icons.wifi_off_rounded,
        "Couldn't check now — it is checked again on submit",
        AppColors.warning,
        p.warningSoft,
      ),
    };
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
      alignment: Alignment.topCenter,
      child: status == ClashStatus.idle
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.normal),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: AppRadius.brMd,
                ),
                child: Row(
                  children: [
                    if (icon == null)
                      SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.textSecondary,
                        ),
                      )
                    else
                      Icon(icon, size: 18, color: color)
                          .animate(key: ValueKey(status))
                          .scale(
                            begin: const Offset(0.4, 0.4),
                            duration: AppMotion.of(context, AppMotion.normal),
                            curve: Curves.easeOutBack,
                          ),
                    AppSpacing.h8,
                    Expanded(
                      child: Text(
                        text,
                        style: AppTextStyles.caption.copyWith(
                          color: color,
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

/// Design: a date box and a time box under one label (values in PKT).
class DateTimeBoxes extends StatelessWidget {
  const DateTimeBoxes({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.error,
  });

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;
  final String? error;

  Future<void> _pickDate(BuildContext context) async {
    final now = DateUtilsX.toPkt(DateTime.now());
    final v = DateUtilsX.toPkt(value);
    final first = DateTime(now.year, now.month, now.day);
    final init = DateTime(v.year, v.month, v.day);
    final d = await showDatePicker(
      context: context,
      initialDate: init.isBefore(first) ? first : init,
      firstDate: first,
      lastDate: first.add(const Duration(days: 730)),
    );
    if (d == null) return;
    onChanged(DateUtilsX.fromPkt(d.year, d.month, d.day, v.hour, v.minute));
  }

  Future<void> _pickTime(BuildContext context) async {
    final v = DateUtilsX.toPkt(value);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: v.hour, minute: v.minute),
    );
    if (t == null) return;
    onChanged(DateUtilsX.fromPkt(v.year, v.month, v.day, t.hour, t.minute));
  }

  Widget _box(
    BuildContext context, {
    required IconData icon,
    required String text,
    required VoidCallback onTap,
    required String semantics,
  }) {
    final p = context.palette;
    final bad = error != null;
    return Semantics(
      button: true,
      label: '$semantics, $text',
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: AppRadius.brMd,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: enabled ? p.surface : p.surfaceVariant,
            borderRadius: AppRadius.brMd,
            border: Border.all(
              color: bad ? AppColors.error : p.border,
              width: bad ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: p.textSecondary),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  text,
                  style: AppTextStyles.body.copyWith(
                    color: enabled ? p.textPrimary : p.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                enabled
                    ? Icons.unfold_more_rounded
                    : Icons.lock_outline_rounded,
                size: 16,
                color: p.textHint,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final err = error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RequiredLabelText(label),
        _box(
          context,
          icon: Icons.calendar_today_outlined,
          text: Formatters.date(value),
          onTap: () => _pickDate(context),
          semantics: '$label date',
        ),
        AppSpacing.v8,
        _box(
          context,
          icon: Icons.access_time_rounded,
          text: Formatters.time(value),
          onTap: () => _pickTime(context),
          semantics: '$label time',
        ),
        if (err != null) FieldErrorText(err),
      ],
    );
  }
}

/// Label with a red " *".
class RequiredLabelText extends StatelessWidget {
  const RequiredLabelText(
    this.text, {
    super.key,
    this.required = true,
    this.note,
  });

  final String text;
  final bool required;

  /// Grey text after the label, e.g. "(Select up to 5)".
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (note != null)
              TextSpan(
                text: ' $note',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: AppColors.error),
              ),
          ],
        ),
        style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// Red helper text under a custom field.
class FieldErrorText extends StatelessWidget {
  const FieldErrorText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: AppSpacing.md),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(color: AppColors.error),
      ),
    ).fadeInUp();
  }
}

/// Selected tags as chips (×) in a box; tap → pick up to 5.
class TagPickerField extends StatelessWidget {
  const TagPickerField({
    super.key,
    required this.selected,
    required this.onToggle,
    this.wide = false,
  });

  final List<String> selected;

  /// Returns false when the limit is reached.
  final bool Function(String id) onToggle;
  final bool wide;

  Future<void> _open(BuildContext context) async {
    final body = _TagSheet(initial: selected, onToggle: onToggle);
    if (wide) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(AppSpacing.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: SingleChildScrollView(child: body),
            ),
          ),
        ),
      );
    } else {
      await AppBottomSheet.show<void>(
        context,
        title: 'Interest Tags',
        child: body,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Choose interest tags',
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: AppRadius.brMd,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: AppRadius.brMd,
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: selected.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.xs),
                        child: Text(
                          'Add tags so the right students find it',
                          style: AppTextStyles.body.copyWith(color: p.textHint),
                        ),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final id in selected)
                            _TagChip(
                              key: ValueKey(id),
                              label: InterestTags.labelOf(id),
                              onRemove: () {
                                HapticFeedback.selectionClick();
                                onToggle(id);
                              },
                            ),
                        ],
                      ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({super.key, required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.only(left: 8, top: 3, bottom: 3, right: 2),
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: AppRadius.brSm,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          InkWell(
            onTap: onRemove,
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    ).animate().scale(
      begin: const Offset(0.7, 0.7),
      duration: AppMotion.of(context, AppMotion.fast),
      curve: Curves.easeOutBack,
    );
  }
}

class _TagSheet extends StatefulWidget {
  const _TagSheet({required this.initial, required this.onToggle});
  final List<String> initial;
  final bool Function(String id) onToggle;

  @override
  State<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<_TagSheet> {
  late final Set<String> _picked = {...widget.initial};

  void _toggle(String id) {
    if (!widget.onToggle(id)) {
      HapticFeedback.mediumImpact();
      context.showToast(
        'You can pick up to ${AppConstants.maxInterestTags} tags',
        type: ToastType.warning,
      );
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_picked.length} of ${AppConstants.maxInterestTags} selected',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v12,
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final t in InterestTags.all)
              SelectableChip(
                label: t.label,
                icon: t.icon,
                selected: _picked.contains(t.id),
                showCheck: true,
                onSelected: (_) => _toggle(t.id),
              ),
          ],
        ),
        AppSpacing.v20,
        AppButton(label: 'Done', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

enum LeaveChoice { save, discard }

/// Leaving the wizard with changes: Save draft / Discard / Keep editing.
Future<LeaveChoice?> showLeaveWizardDialog(BuildContext context) {
  return showDialog<LeaveChoice>(
    context: context,
    builder: (ctx) {
      final p = ctx.palette;
      return Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.drafts_outlined,
                    color: AppColors.primary,
                    size: 28,
                  ),
                ).animate().scale(
                  begin: const Offset(0.6, 0.6),
                  duration: AppMotion.of(ctx, AppMotion.normal),
                  curve: Curves.easeOutBack,
                ),
                AppSpacing.v16,
                Text(
                  'Save as draft?',
                  style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                ),
                AppSpacing.v8,
                Text(
                  'Keep your progress and finish this event later from My '
                  'Drafts.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v24,
                AppButton(
                  label: 'Save Draft',
                  icon: Icons.save_outlined,
                  onPressed: () => Navigator.of(ctx).pop(LeaveChoice.save),
                ),
                AppSpacing.v8,
                AppButton(
                  label: 'Discard',
                  variant: AppButtonVariant.outline,
                  color: AppColors.error,
                  onPressed: () => Navigator.of(ctx).pop(LeaveChoice.discard),
                ),
                AppSpacing.v4,
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Keep editing'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
