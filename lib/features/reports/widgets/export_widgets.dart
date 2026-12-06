import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../shell/brand_mark.dart';
import '../logic/export_logic.dart';

/// Icon + colour of each report type card.
(IconData, Color) exportTypeStyle(ExportType t) => switch (t) {
  ExportType.financial => (Icons.attach_money_rounded, AppColors.success),
  ExportType.events => (Icons.event_note_rounded, AppColors.roleSuperAdmin),
  ExportType.users => (Icons.groups_rounded, AppColors.info),
  ExportType.departments => (Icons.account_balance_rounded, AppColors.primary),
  ExportType.volunteers => (Icons.track_changes_rounded, AppColors.accent),
  ExportType.audit => (Icons.assignment_rounded, AppColors.roleSuperAdmin),
};

// ───────────────────────── Sections ─────────────────────────

/// Grey uppercase label + body. Phones: flat block split by dividers (as in
/// the design); wide: a white card.
class ExportSection extends StatelessWidget {
  const ExportSection({
    super.key,
    required this.label,
    required this.child,
    this.optional = false,
    this.card = false,
  });

  final String label;
  final Widget child;
  final bool optional;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: label.toUpperCase(),
            children: [
              if (optional)
                TextSpan(
                  text: '  (optional)',
                  style: AppTextStyles.caption.copyWith(
                    color: p.textHint,
                    letterSpacing: 0,
                  ),
                ),
            ],
          ),
          style: AppTextStyles.label.copyWith(
            color: p.textSecondary,
            letterSpacing: 0.6,
          ),
        ),
        AppSpacing.v12,
        child,
      ],
    );
    if (!card) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: body,
      );
    }
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0 : 0.03),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: body,
    );
  }
}

// ───────────────────────── Report type ─────────────────────────

class ReportTypeCard extends StatelessWidget {
  const ReportTypeCard({
    super.key,
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ExportType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = exportTypeStyle(type);
    return Semantics(
      selected: selected,
      button: true,
      label: type.label,
      child: AppPressable(
        onTap: onTap,
        scale: 0.97,
        borderRadius: AppRadius.brMd,
        child: AnimatedContainer(
          duration: AppMotion.normal,
          curve: AppMotion.enter,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft.withValues(alpha: 0.18) : p.surface,
            borderRadius: AppRadius.brMd,
            border: Border.all(
              color: selected ? AppColors.accent : p.border,
              width: selected ? 1.6 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.16),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.08 : 1,
                    duration: AppMotion.normal,
                    curve: AppMotion.emphasized,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: color, size: 26),
                    ),
                  ),
                  AppSpacing.v12,
                  Text(
                    type.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  if (type.blurb case final b?) ...[
                    AppSpacing.v4,
                    Text(
                      b,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
              Positioned(
                top: -AppSpacing.sm,
                right: -AppSpacing.xxs,
                child: AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: AppMotion.normal,
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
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

/// Six cards: 3 per row (2 below 330 px), equal height per row.
class ReportTypeGrid extends StatelessWidget {
  const ReportTypeGrid({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ExportType value;
  final ValueChanged<ExportType> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth < 330 ? 2 : 3;
        const types = ExportType.values;
        return Column(
          children: [
            for (var i = 0; i < types.length; i += cols) ...[
              if (i > 0) AppSpacing.v12,
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + cols; j++) ...[
                      if (j > i) AppSpacing.h12,
                      Expanded(
                        child: j >= types.length
                            ? const SizedBox.shrink()
                            : ReportTypeCard(
                                type: types[j],
                                selected: types[j] == value,
                                onTap: () => onChanged(types[j]),
                              ).staggered(j),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ───────────────────────── Date range ─────────────────────────

/// Outlined pill; selected = orange frame.
class ExportPill extends StatelessWidget {
  const ExportPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      selected: selected,
      button: true,
      child: AppPressable(
        onTap: onTap,
        borderRadius: AppRadius.brSm,
        child: AnimatedContainer(
          duration: AppMotion.normal,
          curve: AppMotion.enter,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft.withValues(alpha: 0.5) : p.surface,
            borderRadius: AppRadius.brSm,
            border: Border.all(
              color: selected ? AppColors.accent : p.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyMedium.copyWith(
              color: selected ? AppColors.accent : p.textPrimary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class RangeChips extends StatelessWidget {
  const RangeChips({super.key, required this.value, required this.onChanged});

  final ExportRange value;
  final ValueChanged<ExportRange> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final r in ExportRange.values)
          ExportPill(
            label: r.label,
            selected: r == value,
            onTap: () => onChanged(r),
          ),
      ],
    );
  }
}

/// Outlined date box: calendar icon, date, chevron.
class ExportDateButton extends StatelessWidget {
  const ExportDateButton({
    super.key,
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime? date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v8,
        Semantics(
          button: true,
          label: '$label date',
          child: AppPressable(
            onTap: onTap,
            scale: 0.98,
            borderRadius: AppRadius.brSm,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 2,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: AppRadius.brSm,
                border: Border.all(color: p.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: p.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      date == null ? 'Select' : Formatters.date(date!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                      ),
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

/// From → To box (stacked below 360 px).
class CustomRangeBox extends StatelessWidget {
  const CustomRangeBox({
    super.key,
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
    this.error,
  });

  final DateTime? from;
  final DateTime? to;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = ExportDateButton(label: 'From', date: from, onTap: onFrom);
    final b = ExportDateButton(label: 'To', date: to, onTap: onTo);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: error == null ? p.border : AppColors.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) => c.maxWidth < 260
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [a, AppSpacing.v12, b],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: a),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          0,
                          AppSpacing.sm,
                          AppSpacing.md,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: p.textSecondary,
                        ),
                      ),
                      Expanded(child: b),
                    ],
                  ),
          ),
          if (error case final e?) ...[
            AppSpacing.v8,
            Text(
              e,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────────────────── Format ─────────────────────────

class FormatOption extends StatelessWidget {
  const FormatOption({
    super.key,
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final ExportFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: AppPressable(
        onTap: onTap,
        scale: 0.98,
        borderRadius: AppRadius.brSm,
        child: AnimatedContainer(
          duration: AppMotion.normal,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: AppRadius.brSm,
            border: Border.all(
              color: selected
                  ? AppColors.accent.withValues(alpha: 0.6)
                  : p.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: AppMotion.normal,
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? AppColors.accent : p.textHint,
                    width: selected ? 6 : 1.5,
                  ),
                ),
              ),
              AppSpacing.h8,
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: format.label,
                    children: [
                      if (format.hint case final h?)
                        TextSpan(
                          text: ' $h',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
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

class FormatChoice extends StatelessWidget {
  const FormatChoice({super.key, required this.value, required this.onChanged});

  final ExportFormat value;
  final ValueChanged<ExportFormat> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final items = [
          for (final f in ExportFormat.values)
            FormatOption(
              format: f,
              selected: f == value,
              onTap: () => onChanged(f),
            ),
        ];
        // Phones: options keep their natural width and wrap.
        if (c.maxWidth < 480) {
          return Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: items,
          );
        }
        return Row(
          children: [
            for (final (i, w) in items.indexed) ...[
              if (i > 0) AppSpacing.h12,
              Expanded(child: w),
            ],
          ],
        );
      },
    );
  }
}

// ───────────────────────── Filters ─────────────────────────

/// "▽ Department | [IT ×] [CS ×] ⌄". Disabled when the report ignores it.
class FilterRow extends StatelessWidget {
  const FilterRow({
    super.key,
    required this.label,
    required this.hint,
    required this.chips,
    required this.onTap,
    required this.onRemove,
    this.enabled = true,
  });

  final String label;
  final String hint;

  /// (id, label).
  final List<(String, String)> chips;
  final VoidCallback onTap;
  final ValueChanged<String> onRemove;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final field = AnimatedOpacity(
      duration: AppMotion.normal,
      opacity: enabled ? 1 : 0.5,
      child: AppPressable(
        onTap: enabled ? onTap : null,
        enabled: enabled,
        scale: 0.99,
        borderRadius: AppRadius.brSm,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: enabled ? p.surface : p.surfaceVariant,
            borderRadius: AppRadius.brSm,
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: AnimatedSize(
                  duration: AppMotion.normal,
                  curve: AppMotion.enter,
                  alignment: Alignment.topLeft,
                  child: chips.isEmpty || !enabled
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: AppSpacing.sm,
                          ),
                          child: Text(
                            enabled ? hint : 'Not used in this report',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(
                              color: p.textHint,
                            ),
                          ),
                        )
                      : Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final (id, text) in chips)
                              _FilterChip(
                                key: ValueKey(id),
                                label: text,
                                onRemove: () => onRemove(id),
                              ),
                          ],
                        ),
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
    final name = Row(
      children: [
        Icon(Icons.filter_alt_outlined, size: 20, color: p.textSecondary),
        AppSpacing.h8,
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body.copyWith(color: p.textPrimary),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 340) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [name, AppSpacing.v8, field],
          );
        }
        return Row(
          children: [
            SizedBox(width: c.maxWidth < 420 ? 118 : 140, child: name),
            Expanded(child: field),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({super.key, required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.sm),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
          ),
          InkResponse(
            onTap: onRemove,
            radius: 16,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs + 2),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      ),
    ).fadeInUp();
  }
}

/// Multi-select list (departments / event types) → `Set` of ids.
class MultiPickList extends StatefulWidget {
  const MultiPickList({
    super.key,
    required this.options,
    required this.selected,
  });

  /// (id, label, subtitle).
  final List<(String, String, String?)> options;
  final Set<String> selected;

  @override
  State<MultiPickList> createState() => _MultiPickListState();
}

class _MultiPickListState extends State<MultiPickList> {
  late final Set<String> _picked = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PickScroll(
          children: [
            for (final (i, (id, label, sub)) in widget.options.indexed)
              CheckboxListTile(
                value: _picked.contains(id),
                onChanged: (v) => setState(
                  () => v == true ? _picked.add(id) : _picked.remove(id),
                ),
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.accent,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
                subtitle: sub == null
                    ? null
                    : Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
              ).staggered(math.min(i, 8)),
          ],
        ),
        AppSpacing.v12,
        _PickActions(
          onClear: _picked.isEmpty ? null : () => setState(_picked.clear),
          onApply: () => Navigator.of(context).pop(_picked),
          count: _picked.length,
        ),
      ],
    );
  }
}

/// Organizer search with checkboxes (max [ExportLogic.maxOrganizers]).
class OrganizerPickList extends StatefulWidget {
  const OrganizerPickList({
    super.key,
    required this.search,
    required this.selected,
  });

  final Future<List<UserModel>> Function(String query) search;
  final Map<String, String> selected;

  @override
  State<OrganizerPickList> createState() => _OrganizerPickListState();
}

class _OrganizerPickListState extends State<OrganizerPickList> {
  late final Map<String, String> _picked = {...widget.selected};
  late Future<List<UserModel>> _results = widget.search('');

  bool get _full => _picked.length >= ExportLogic.maxOrganizers;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchBar(
          hint: 'Search by name',
          onChanged: (q) => setState(() => _results = widget.search(q)),
        ),
        AppSpacing.v8,
        Text(
          'Up to ${ExportLogic.maxOrganizers} people',
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
        AppSpacing.v4,
        FutureBuilder<List<UserModel>>(
          future: _results,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: ShimmerList(
                  itemCount: 3,
                  layout: ShimmerLayout.compact,
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                ),
              );
            }
            if (s.hasError) {
              return const ErrorState(
                compact: true,
                message: 'Could not load organizers. Try again.',
              );
            }
            final users = s.data ?? const [];
            if (users.isEmpty) {
              return const EmptyState(
                compact: true,
                icon: Icons.person_search_outlined,
                title: 'No one found',
                message: 'Only organizers and admins appear here.',
              );
            }
            return _PickScroll(
              children: [
                for (final (i, u) in users.indexed)
                  CheckboxListTile(
                    value: _picked.containsKey(u.uid),
                    onChanged: !_picked.containsKey(u.uid) && _full
                        ? null
                        : (v) => setState(
                            () => v == true
                                ? _picked[u.uid] = u.name
                                : _picked.remove(u.uid),
                          ),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.accent,
                    controlAffinity: ListTileControlAffinity.leading,
                    secondary: AppAvatar(name: u.name, size: 36),
                    title: Text(
                      u.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      '${u.role.label} · ${u.email}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ).staggered(math.min(i, 8)),
              ],
            );
          },
        ),
        AppSpacing.v12,
        _PickActions(
          onClear: _picked.isEmpty ? null : () => setState(_picked.clear),
          onApply: () => Navigator.of(context).pop(_picked),
          count: _picked.length,
        ),
      ],
    );
  }
}

/// Picker rows in their own scroll (max half the screen), so Clear /
/// Apply stay visible in the sheet and the dialog.
class _PickScroll extends StatelessWidget {
  const _PickScroll({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: children,
        ),
      ),
    );
  }
}

class _PickActions extends StatelessWidget {
  const _PickActions({
    required this.onClear,
    required this.onApply,
    required this.count,
  });

  final VoidCallback? onClear;
  final VoidCallback onApply;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AppButton.outline(
            label: 'Clear',
            size: AppButtonSize.md,
            onPressed: onClear,
          ),
        ),
        AppSpacing.h12,
        Expanded(
          child: AppButton(
            label: count == 0 ? 'Apply' : 'Apply ($count)',
            size: AppButtonSize.md,
            color: AppColors.accent,
            onPressed: onApply,
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Preview ─────────────────────────

/// KPI labels shown on the mini page.
List<String> previewRows(ExportType t) => switch (t) {
  ExportType.financial => ['Total Revenue', 'Total Refunds', 'Net Revenue'],
  ExportType.events => ['Events', 'Seats Booked', 'Attendance'],
  ExportType.users => ['New Users', 'Bookings', 'Check-ins'],
  ExportType.departments => ['Departments', 'Events', 'Revenue'],
  ExportType.volunteers => [
    'Volunteers',
    'Duty Assignments',
    'Tickets Scanned',
  ],
  ExportType.audit => ['Audit Logs', 'Actors', 'Most Common'],
};

/// Page 1 drawn at 240×250 and scaled to fit (never overflows).
class MiniReportPage extends StatelessWidget {
  const MiniReportPage({super.key, required this.type, required this.range});

  final ExportType type;
  final String range;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = p.border;
    Widget bar(double w, {Color? color, double h = 5}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: color ?? p.shimmerBase,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final rows = previewRows(type);
    return AspectRatio(
      aspectRatio: 240 / 250,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brSm,
          border: Border.all(color: line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: context.isDark ? 0.2 : 0.06,
              ),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 240,
            height: 250,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandMark(size: 18),
                      const SizedBox(width: 5),
                      Text(
                        'UNIEVENT\n360',
                        style: TextStyle(
                          fontSize: 6,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              type.label,
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              range,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 6,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Summary',
                    style: TextStyle(
                      fontSize: 6.5,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: line),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Column(
                      children: [
                        for (final (i, r) in rows.indexed)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              border: i == 0
                                  ? null
                                  : Border(top: BorderSide(color: line)),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  r,
                                  style: TextStyle(
                                    fontSize: 5.5,
                                    fontWeight: i == rows.length - 1
                                        ? FontWeight.w800
                                        : FontWeight.w400,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const Spacer(),
                                bar(28.0 + i * 6),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Trend',
                    style: TextStyle(
                      fontSize: 6.5,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _TrendPainter(seed: type.index, grid: line),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Top rows',
                    style: TextStyle(
                      fontSize: 6.5,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  for (final w in const [150.0, 100.0])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        children: [
                          bar(
                            w,
                            color: AppColors.info.withValues(alpha: 0.75),
                            h: 3,
                          ),
                          const Spacer(),
                          bar(24),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sample line (shape only — the real numbers are in the file).
class _TrendPainter extends CustomPainter {
  const _TrendPainter({required this.seed, required this.grid});

  final int seed;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final g = Paint()
      ..color = grid
      ..strokeWidth = 0.5;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }
    final r = math.Random(seed + 7);
    const n = 22;
    final pts = [
      for (var i = 0; i < n; i++)
        Offset(
          size.width * i / (n - 1),
          size.height * (0.25 + 0.5 * r.nextDouble()),
        ),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final o in pts.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = AppColors.info.withValues(alpha: 0.12),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.info
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final dot = Paint()..color = AppColors.info;
    for (final o in pts) {
      canvas.drawCircle(o, 1.3, dot);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.seed != seed || old.grid != grid;
}

/// Right side of the preview: title, range, estimates, includes.
class PreviewInfo extends StatelessWidget {
  const PreviewInfo({
    super.key,
    required this.type,
    required this.range,
    required this.estimate,
    required this.count,
    required this.counting,
    required this.truncate,
  });

  final ExportType type;
  final String range;
  final ExportEstimate estimate;
  final int? count;
  final bool counting;
  final bool truncate;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget fact(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 18, color: p.textSecondary),
          AppSpacing.h8,
          Flexible(
            child: AnimatedSwitcher(
              duration: AppMotion.normal,
              child: Text(
                '$label  $value',
                key: ValueKey(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          type.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.h3.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v4,
        Text(range, style: AppTextStyles.body.copyWith(color: p.textSecondary)),
        Divider(height: AppSpacing.xxl, color: p.border),
        fact(
          Icons.description_outlined,
          'Estimated size:',
          ExportLogic.size(estimate.bytes),
        ),
        fact(
          Icons.insert_drive_file_outlined,
          'Estimated pages:',
          '${estimate.pages}',
        ),
        AnimatedSwitcher(
          duration: AppMotion.normal,
          child: counting
              ? const SkeletonBox(key: ValueKey('c'), width: 120, height: 12)
              : Text(
                  switch (count) {
                    null => 'Live estimate unavailable',
                    1 =>
                      'Based on 1 ${type.unit.replaceFirst(RegExp(r's$'), '')}',
                    final n => 'Based on ${Formatters.number(n)} ${type.unit}',
                  },
                  key: ValueKey(count),
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
        ),
        Divider(height: AppSpacing.xxl, color: p.border),
        Text(
          'Includes:',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v8,
        for (final (i, s) in type.includes.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs + 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    s,
                    style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                  ),
                ),
              ],
            ),
          ).staggered(i),
        if (truncate) ...[
          AppSpacing.v8,
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: p.warningSoft,
              borderRadius: AppRadius.brSm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppColors.warning,
                ),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    'More than ${Formatters.number(ExportLogic.cap)} ${type.unit}: the report will be truncated. Narrow the date range.',
                    style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                  ),
                ),
              ],
            ),
          ).fadeInUp(),
        ],
      ],
    );
  }
}

/// Mini page + info, side by side (stacked below 330 px).
class ReportPreview extends StatelessWidget {
  const ReportPreview({super.key, required this.page, required this.info});

  final Widget page;
  final Widget info;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 330) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: SizedBox(width: 220, child: page)),
              AppSpacing.v16,
              info,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 10, child: page),
            AppSpacing.h16,
            Expanded(flex: 11, child: info),
          ],
        );
      },
    );
  }
}

// ───────────────────────── Progress ─────────────────────────

/// "Fetching data 40%…" with an animated bar (cannot be dismissed).
class ExportProgressView extends StatelessWidget {
  const ExportProgressView({
    super.key,
    required this.stage,
    required this.progress,
    required this.title,
  });

  final String stage;
  final double progress;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pct = (progress * 100).clamp(0, 100).round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: p.accentSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.file_download_rounded,
            color: AppColors.accent,
            size: 32,
          ),
        ).fadeInUp(),
        AppSpacing.v16,
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppTextStyles.h3.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v8,
        AnimatedSwitcher(
          duration: AppMotion.fast,
          child: Text(
            '$stage $pct%…',
            key: ValueKey(stage),
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        ),
        AppSpacing.v16,
        TweenAnimationBuilder<double>(
          tween: Tween(end: progress.clamp(0, 1)),
          duration: AppMotion.normal,
          curve: AppMotion.enter,
          builder: (context, v, _) => ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: AppColors.accent,
              backgroundColor: p.surfaceVariant,
            ),
          ),
        ),
        AppSpacing.v12,
        Text(
          'Please keep the app open.',
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ],
    );
  }
}
