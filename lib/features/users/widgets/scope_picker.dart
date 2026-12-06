import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/scope_logic.dart';

/// Department / faculty picker for an Admin. Phone → bottom sheet,
/// wide → dialog. Returns null when cancelled.
Future<StaffScope?> showScopePicker(
  BuildContext context, {
  required String adminName,
  required bool wide,
  StaffScope? initial,
}) {
  final form = _ScopeForm(adminName: adminName, initial: initial);
  if (!wide) {
    return AppBottomSheet.show<StaffScope>(
      context,
      title: 'Admin scope',
      child: form,
    );
  }
  return showDialog<StaffScope>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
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
                      'Admin scope',
                      style: AppTextStyles.h3.copyWith(
                        color: c.palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(c),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              AppSpacing.v8,
              form,
            ],
          ),
        ),
      ),
    ),
  );
}

class _ScopeForm extends StatefulWidget {
  const _ScopeForm({required this.adminName, this.initial});

  final String adminName;
  final StaffScope? initial;

  @override
  State<_ScopeForm> createState() => _ScopeFormState();
}

class _ScopeFormState extends State<_ScopeForm> {
  late EventLevel _level = switch (widget.initial?.level) {
    final l? when ScopeLogic.adminLevels.contains(l) => l,
    _ => EventLevel.department,
  };
  late String? _code = widget.initial?.code;

  StaffScope? get _scope => switch (StaffScope(_level, _code)) {
    final s when s.isValid => s,
    _ => null,
  };

  void _setLevel(EventLevel l) {
    if (l == _level) return;
    HapticFeedback.selectionClick();
    setState(() {
      _level = l;
      _code = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final codes = ScopeLogic.codesFor(_level);
    final scope = _scope;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.adminName} will approve the events of the organizers '
          'they create, at this level.',
          style: AppTextStyles.body.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v16,
        SegmentedTabs(
          tabs: [for (final l in ScopeLogic.adminLevels) l.label],
          selectedIndex: ScopeLogic.adminLevels.indexOf(_level),
          onChanged: (i) => _setLevel(ScopeLogic.adminLevels[i]),
        ),
        AppSpacing.v16,
        AppDropdown<String>(
          key: ValueKey(_level),
          label: _level.label,
          hint: 'Select ${_level.label.toLowerCase()}',
          prefixIcon: _level == EventLevel.department
              ? Icons.apartment_rounded
              : Icons.account_balance_rounded,
          items: [for (final (code, _) in codes) code],
          itemLabel: (c) => codes.firstWhere((e) => e.$1 == c).$2,
          value: _code,
          onChanged: (c) => setState(() => _code = c),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          child: scope == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: InfoBanner(
                    type: BannerType.success,
                    title: scope.adminTitle,
                    message:
                        'Organizers made by ${widget.adminName} create '
                        '${_level.label.toLowerCase()}-level events for '
                        '${scope.name}.',
                  ).fadeInUp(),
                ),
        ),
        AppSpacing.v20,
        AppButton(
          label: 'Save scope',
          icon: Icons.check_rounded,
          color: AppColors.primary,
          onPressed: scope == null || scope == widget.initial
              ? null
              : () => Navigator.pop(context, scope),
        ),
      ],
    );
  }
}
