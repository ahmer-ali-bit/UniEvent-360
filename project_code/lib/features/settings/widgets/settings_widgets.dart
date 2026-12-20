import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/settings_logic.dart';

Color _modeColor(PaymentMode m) =>
    m == PaymentMode.live ? AppColors.success : AppColors.info;

IconData _modeIcon(PaymentMode m) => m == PaymentMode.live
    ? Icons.settings_input_antenna_rounded
    : Icons.science_outlined;

// ───────────────────────── Sections ─────────────────────────

/// A white settings card: an icon badge, a plain-language title and an
/// optional one-line summary. [critical] = red frame with a CRITICAL chip.
/// [icon] and [subtitle] are optional, so the card also works bare.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.child,
    this.critical = false,
    this.icon,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final Widget child;
  final bool critical;
  final IconData? icon;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = critical ? AppColors.error : AppColors.primary;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: critical ? p.errorSoft.withValues(alpha: 0.35) : p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(
          color: critical ? AppColors.error.withValues(alpha: 0.45) : p.border,
          width: critical ? 1.5 : 1,
        ),
        boxShadow: AppShadows.card(Theme.of(context).brightness),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    borderRadius: AppRadius.brSm,
                  ),
                  child: Icon(icon, size: 20, color: accent),
                ),
                AppSpacing.h12,
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Uppercase, the same heading style the rest of the
                        // app uses for card titles.
                        Text(
                          title.toUpperCase(),
                          style: AppTextStyles.label.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            fontSize: 11,
                          ),
                        ),
                        if (critical)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.error,
                              borderRadius: AppRadius.brPill,
                            ),
                            child: Text(
                              'CRITICAL',
                              style: AppTextStyles.micro.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (subtitle != null) ...[
                      AppSpacing.v4,
                      Text(
                        subtitle!,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          AppSpacing.v16,
          child,
        ],
      ),
    );
  }
}

/// Equal-width columns on wide cards, one column on phones, with thin
/// dividers between the columns (as in the design).
class SettingsGrid extends StatelessWidget {
  const SettingsGrid({super.key, required this.children, this.columns = 3});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) {
        final n = c.maxWidth >= 720
            ? columns
            : c.maxWidth >= 480
            ? 2
            : 1;
        if (n == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: AppSpacing.xxl, color: p.border),
                children[i],
              ],
            ],
          );
        }
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += n) {
          final row = children.sublist(
            i,
            i + n > children.length ? children.length : i + n,
          );
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < n; j++) ...[
                    if (j > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: VerticalDivider(width: 1, color: p.border),
                      ),
                    Expanded(child: j < row.length ? row[j] : const SizedBox()),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) AppSpacing.v24,
              rows[i],
            ],
          ],
        );
      },
    );
  }
}

// ───────────────────────── Payment mode ─────────────────────────

/// "● LIVE MODE" / "● SANDBOX MODE" pill with a pulsing dot.
class ModePill extends StatelessWidget {
  const ModePill({super.key, required this.mode});

  final PaymentMode mode;

  @override
  Widget build(BuildContext context) {
    final c = _modeColor(mode);
    return AnimatedContainer(
      duration: AppMotion.normal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: AppRadius.brSm,
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PulseDot(color: c),
          AppSpacing.h12,
          Flexible(
            child: Text(
              '${SettingsLogic.confirmWord(mode)} MODE',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.title.copyWith(
                color: c,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color});

  final Color color;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 8 + 10 * _c.value,
              height: 8 + 10 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.35 * (1 - _c.value)),
              ),
            ),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live ↔ Sandbox switch: a sliding coloured thumb behind two labels.
class ModeSwitch extends StatelessWidget {
  const ModeSwitch({super.key, required this.value, required this.onChanged});

  final PaymentMode value;
  final ValueChanged<PaymentMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final live = value == PaymentMode.live;
    Widget side(PaymentMode m) {
      final on = m == value;
      final label = m == PaymentMode.live ? 'Live Mode' : 'Sandbox Mode';
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          child: InkWell(
            borderRadius: AppRadius.brMd,
            onTap: on || onChanged == null ? null : () => onChanged!(m),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: AppMotion.normal,
                    child: Icon(
                      _modeIcon(m),
                      key: ValueKey(on),
                      size: 20,
                      color: on ? Colors.white : p.textPrimary,
                    ),
                  ),
                  AppSpacing.h8,
                  Flexible(
                    child: AnimatedDefaultTextStyle(
                      duration: AppMotion.normal,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: on ? Colors.white : p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 60,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: AppMotion.slow,
            curve: AppMotion.emphasized,
            alignment: live ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: AnimatedContainer(
                duration: AppMotion.normal,
                decoration: BoxDecoration(
                  color: _modeColor(value),
                  borderRadius: BorderRadius.circular(AppRadius.md - 4),
                  boxShadow: [
                    BoxShadow(
                      color: _modeColor(value).withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: Row(
                children: [side(PaymentMode.live), side(PaymentMode.sandbox)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status line under the switch (active mode, or the pending switch).
class ModeStatus extends StatelessWidget {
  const ModeStatus({super.key, required this.saved, required this.draft});

  final PaymentMode saved;
  final PaymentMode draft;

  @override
  Widget build(BuildContext context) {
    final pending = saved != draft;
    final c = pending ? AppColors.warning : _modeColor(saved);
    final word = SettingsLogic.confirmWord(pending ? draft : saved);
    final text = pending
        ? ' will start after you save. Students keep the current mode '
              'until then.'
        : saved == PaymentMode.live
        ? ' is active. Students pay organizers directly and each payment '
              'is verified.'
        : ' is active. Test payments only, no real money.';
    final fg = context.isDark ? Color.lerp(c, Colors.white, 0.35)! : c;
    return AnimatedSwitcher(
      duration: AppMotion.normal,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SizeTransition(sizeFactor: a, child: child),
      ),
      child: Container(
        key: ValueKey('$saved-$draft'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: AppRadius.brSm,
          border: Border.all(color: c.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              pending ? Icons.schedule_rounded : Icons.check_circle_rounded,
              size: 20,
              color: fg,
            ),
            AppSpacing.h8,
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$word MODE',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(text: text),
                  ],
                ),
                style: AppTextStyles.caption.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Fields ─────────────────────────

/// Title + description + switch (the whole tile is tappable).
class SettingToggle extends StatelessWidget {
  const SettingToggle({
    super.key,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: InkWell(
        borderRadius: AppRadius.brSm,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    AppSpacing.v8,
                    Text(
                      description,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.h12,
              Switch.adaptive(
                value: value,
                onChanged: onChanged,
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.success,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Number field with its unit, allowed range and help text.
class SettingNumberField extends StatelessWidget {
  const SettingNumberField({
    super.key,
    required this.field,
    required this.controller,
    required this.onChanged,
    this.enabled = true,
  });

  final SettingField field;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          label: field.label,
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter('${field.max}'.length),
          ],
          validator: (v) => SettingsLogic.numberError(field, v ?? ''),
          onChanged: onChanged,
          suffix: Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Text(
              field.unit,
              style: AppTextStyles.caption.copyWith(color: p.textHint),
            ),
          ),
        ),
        AppSpacing.v8,
        Text(
          field.help,
          style: AppTextStyles.caption.copyWith(
            color: p.textSecondary,
            height: 1.5,
          ),
        ),
        AppSpacing.v4,
        Text(
          'Allowed: ${field.min}–${field.max} ${field.unit}',
          style: AppTextStyles.micro.copyWith(color: p.textHint),
        ),
      ],
    );
  }
}

// ───────────────────────── Save bar ─────────────────────────

/// Sticky bottom bar: change count, Discard and Save All Changes.
class SettingsSaveBar extends StatelessWidget {
  const SettingsSaveBar({
    super.key,
    required this.changes,
    required this.saving,
    required this.onSave,
    required this.onDiscard,
  });

  final int changes;
  final bool saving;
  final VoidCallback? onSave;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.sm,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        AnimatedSize(
                          duration: AppMotion.normal,
                          curve: AppMotion.enter,
                          child: changes == 0
                              ? const SizedBox(height: 48)
                              : Padding(
                                  padding: const EdgeInsets.only(
                                    right: AppSpacing.sm,
                                  ),
                                  child: AppButton.outline(
                                    label: 'Discard',
                                    size: AppButtonSize.md,
                                    fullWidth: false,
                                    onPressed: saving ? null : onDiscard,
                                  ),
                                ),
                        ),
                        Expanded(
                          child: AppButton(
                            label: changes == 0
                                ? 'Save All Changes'
                                : 'Save $changes change${changes == 1 ? '' : 's'}',
                            icon: Icons.save_rounded,
                            size: AppButtonSize.md,
                            isLoading: saving,
                            onPressed: onSave,
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.v8,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 13,
                          color: p.textHint,
                        ),
                        AppSpacing.h4,
                        Flexible(
                          child: Text(
                            'All changes are saved and logged in the audit trail',
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.micro.copyWith(
                              color: p.textHint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Dialogs ─────────────────────────

class _DialogFrame extends StatelessWidget {
  const _DialogFrame({
    required this.icon,
    required this.color,
    required this.title,
    required this.children,
    required this.confirmLabel,
    required this.onConfirm,
  });

  final IconData icon;
  final Color color;
  final String title;
  final List<Widget> children;
  final String confirmLabel;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 30),
                ),
              ),
              AppSpacing.v16,
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyles.h3.copyWith(color: p.textPrimary),
              ),
              AppSpacing.v12,
              ...children,
              AppSpacing.v24,
              Row(
                children: [
                  Expanded(
                    child: AppButton.outline(
                      label: 'Cancel',
                      size: AppButtonSize.md,
                      color: p.textSecondary,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: AppButton(
                      label: confirmLabel,
                      size: AppButtonSize.md,
                      color: color,
                      onPressed: onConfirm,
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

/// Type `LIVE` / `SANDBOX` + a reason. Returns the reason, or null.
class ModeSwitchDialog extends StatefulWidget {
  const ModeSwitchDialog({super.key, required this.to});

  final PaymentMode to;

  static Future<String?> show(BuildContext context, PaymentMode to) =>
      showDialog<String>(
        context: context,
        builder: (_) => ModeSwitchDialog(to: to),
      );

  @override
  State<ModeSwitchDialog> createState() => _ModeSwitchDialogState();
}

class _ModeSwitchDialogState extends State<ModeSwitchDialog> {
  final _word = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _ok =>
      _word.text.trim() == SettingsLogic.confirmWord(widget.to) &&
      SettingsLogic.reasonError(_reason.text) == null;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final live = widget.to == PaymentMode.live;
    final word = SettingsLogic.confirmWord(widget.to);
    return _DialogFrame(
      icon: _modeIcon(widget.to),
      color: live ? AppColors.success : AppColors.info,
      title: live ? 'Switch to Live payments?' : 'Switch to Sandbox?',
      confirmLabel: 'Switch',
      onConfirm: _ok
          ? () => Navigator.of(context).pop(_reason.text.trim())
          : null,
      children: [
        Text(
          live
              ? 'Real money: students pay the organizer directly (JazzCash / '
                    'EasyPaisa / bank) and the organizer verifies each TID.'
              : 'New bookings will use test payments only (no real money). '
                    'Proofs already sent stay in the organizers\' queue.',
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: p.textSecondary),
        ),
        if (live) ...[
          AppSpacing.v12,
          const InfoBanner(
            type: BannerType.warning,
            title: 'Payout accounts needed',
            message:
                'Organizers without a payout account cannot take Live '
                "payments. Their students will see 'Online payment "
                "unavailable'.",
          ),
        ],
        AppSpacing.v16,
        AppTextField(
          controller: _word,
          label: 'Type $word to confirm',
          hint: word,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
        ),
        AppSpacing.v12,
        AppTextField(
          controller: _reason,
          label: 'Reason',
          hint: live ? 'e.g. Final demo with real payments' : 'e.g. Testing',
          isRequired: true,
          maxLength: SettingsLogic.reasonMax,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          validator: (v) => SettingsLogic.reasonError(v ?? ''),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }
}

/// "Review changes": old → new for every change + the audit reason.
/// Returns the reason, or null.
class ReviewChangesDialog extends StatefulWidget {
  const ReviewChangesDialog({
    super.key,
    required this.changes,
    required this.reason,
  });

  final List<SettingChange> changes;
  final String reason;

  static Future<String?> show(
    BuildContext context,
    List<SettingChange> changes, {
    String reason = '',
  }) => showDialog<String>(
    context: context,
    builder: (_) => ReviewChangesDialog(changes: changes, reason: reason),
  );

  @override
  State<ReviewChangesDialog> createState() => _ReviewChangesDialogState();
}

class _ReviewChangesDialogState extends State<ReviewChangesDialog> {
  late final _reason = TextEditingController(text: widget.reason);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = SettingsLogic.reasonError(_reason.text) == null;
    return _DialogFrame(
      icon: Icons.fact_check_outlined,
      color: AppColors.primary,
      title: 'Review changes',
      confirmLabel: 'Save',
      onConfirm: ok
          ? () => Navigator.of(context).pop(_reason.text.trim())
          : null,
      children: [
        Container(
          decoration: BoxDecoration(
            color: p.surfaceVariant,
            borderRadius: AppRadius.brMd,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            children: [
              for (final (i, c) in widget.changes.indexed) ...[
                if (i > 0) Divider(height: 1, color: p.border),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.label,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      AppSpacing.v4,
                      Wrap(
                        spacing: AppSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            c.from,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textHint,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          Text(
                            c.to,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        AppSpacing.v16,
        AppTextField(
          controller: _reason,
          label: 'Reason for change',
          hint: 'e.g. Exam week: smaller hold time',
          helperText: 'Saved in the audit log',
          isRequired: true,
          maxLength: SettingsLogic.reasonMax,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          validator: (v) => SettingsLogic.reasonError(v ?? ''),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }
}

// ───────────────────────── Hero ─────────────────────────

/// ✨ The Settings header card: what the platform is doing right now
/// (payment mode, maintenance, registration) and when it was last saved.
/// Same indigo surface as the Overview hero, so the two super-admin pages
/// look like one product.
class SettingsHero extends StatelessWidget {
  const SettingsHero({
    super.key,
    required this.mode,
    required this.maintenance,
    required this.registrationOpen,
    this.savedAt,
    this.unsaved = 0,
    this.compact = false,
  });

  final PaymentMode mode;
  final bool maintenance;
  final bool registrationOpen;
  final DateTime? savedAt;
  final int unsaved;
  final bool compact;

  static const Color _live = Color(0xFF4ADE80);
  static const Color _sandbox = Color(0xFF7DD3FC);
  static const Color _warn = Color(0xFFFBBF24);

  @override
  Widget build(BuildContext context) {
    final live = mode == PaymentMode.live;
    final modeColor = live ? _live : _sandbox;
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF312E81), AppColors.primaryDark, AppColors.primary],
          stops: [0, 0.55, 1],
        ),
        borderRadius: AppRadius.brXl,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.brXl,
        child: Stack(
          children: [
            Positioned(
              top: -70,
              right: -40,
              child: _HeroGlow(
                size: 200,
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            Positioned(
              bottom: -90,
              left: -30,
              child: _HeroGlow(
                size: 180,
                color: const Color(0xFF22D3EE).withValues(alpha: 0.16),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? AppSpacing.lg : AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: AppRadius.brMd,
                        ),
                        child: const Icon(
                          Icons.tune_rounded,
                          color: Colors.white,
                        ),
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'System Settings',
                              style: AppTextStyles.h1.copyWith(
                                color: Colors.white,
                                fontSize: compact ? 22 : 24,
                              ),
                            ),
                            AppSpacing.v4,
                            Text(
                              'Payment mode, platform controls, limits and alerts',
                              style: AppTextStyles.caption.copyWith(
                                color: Colors.white.withValues(alpha: 0.78),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.v20,
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      _HeroChip(
                        label: live ? 'LIVE MODE' : 'SANDBOX MODE',
                        color: modeColor,
                        icon: live
                            ? Icons.settings_input_antenna_rounded
                            : Icons.science_outlined,
                      ),
                      _HeroChip(
                        label: maintenance
                            ? 'Maintenance ON'
                            : 'Registration ${registrationOpen ? 'open' : 'closed'}',
                        color: maintenance || !registrationOpen
                            ? _warn
                            : Colors.white.withValues(alpha: 0.92),
                        icon: maintenance
                            ? Icons.construction_rounded
                            : registrationOpen
                            ? Icons.how_to_reg_rounded
                            : Icons.lock_outline_rounded,
                        filled: false,
                      ),
                    ],
                  ),
                  if (!compact) ...[
                    AppSpacing.v20,
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            unsaved == 0
                                ? 'No unsaved changes'
                                : '$unsaved unsaved change${unsaved == 1 ? '' : 's'}',
                            style: AppTextStyles.caption.copyWith(
                              color: unsaved == 0
                                  ? Colors.white.withValues(alpha: 0.7)
                                  : _warn,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (savedAt != null)
                          Text(
                            'Last saved ${Formatters.friendlyDateTime(savedAt!)}',
                            style: AppTextStyles.caption.copyWith(
                              color: Colors.white.withValues(alpha: 0.7),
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
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({
    required this.label,
    required this.color,
    required this.icon,
    this.filled = true,
  });

  final String label;
  final Color color;
  final IconData icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: filled
            ? color.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: AppRadius.brPill,
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          AppSpacing.h8,
          Text(
            label,
            style: AppTextStyles.micro.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroGlow extends StatelessWidget {
  const _HeroGlow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}
