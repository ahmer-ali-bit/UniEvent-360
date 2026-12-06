import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/search_filter_state.dart';

/// The filter controls (Price, Date, Department, Level, Venue, Category).
/// Phone: inside [showFilterSheet]. Web: the left panel of Search.
class FilterPanel extends StatelessWidget {
  const FilterPanel({
    super.key,
    required this.value,
    required this.onChanged,
    required this.venues,
  });

  final SearchFilterState value;
  final ValueChanged<SearchFilterState> onChanged;

  /// Venue names that have events.
  final List<String> venues;

  static final DateFormat _day = DateFormat('MMM d, y');

  void _set(SearchFilterState f) {
    HapticFeedback.selectionClick();
    onChanged(f);
  }

  Future<void> _pickRange(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = value.from, to = value.to;
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: from != null && to != null && !from.isBefore(today)
          ? DateTimeRange(start: from, end: to)
          : null,
      helpText: 'Select dates',
      saveText: 'Done',
    );
    if (range == null) return;
    _set(
      value.copyWith(date: DateFilter.custom, from: range.start, to: range.end),
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Text(
      text,
      style: AppTextStyles.label.copyWith(
        color: context.palette.textSecondary,
        letterSpacing: 1.2,
      ),
    ),
  );

  Widget _chips(List<Widget> children) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: children,
  );

  Widget _rangeField(BuildContext context) {
    final p = context.palette;
    final from = value.from, to = value.to;
    final style = AppTextStyles.body.copyWith(color: p.textPrimary);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Custom Date Range',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v8,
          AppPressable(
            onTap: () => _pickRange(context),
            scale: 0.98,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: p.surfaceVariant,
                borderRadius: AppRadius.brPill,
              ),
              child: Row(
                children: [
                  Icon(Icons.calendar_month_outlined, color: p.textSecondary),
                  AppSpacing.h12,
                  Expanded(
                    child: Text(
                      from == null ? 'Start date' : _day.format(from),
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: p.textHint,
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: Text(
                      to == null ? 'End date' : _day.format(to),
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Clear dates',
                    icon: Icon(Icons.close_rounded, color: p.textSecondary),
                    onPressed: () => _set(value.withoutDate()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = value;
    final divider = Divider(color: p.border, height: AppSpacing.xxl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _title(context, 'PRICE'),
        _chips([
          for (final o in PriceFilter.values)
            SelectableChip(
              label: o.label,
              selected: f.price == o,
              onSelected: (_) => _set(f.copyWith(price: o)),
            ),
        ]),
        divider,
        _title(context, 'DATE'),
        _chips([
          for (final o in DateFilter.values.skip(1))
            SelectableChip(
              label: o.label,
              selected: f.date == o,
              onSelected: (_) {
                if (o == DateFilter.custom) {
                  _pickRange(context);
                } else {
                  _set(f.copyWith(date: f.date == o ? DateFilter.any : o));
                }
              },
            ),
        ]),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          alignment: Alignment.topCenter,
          child: f.date == DateFilter.custom
              ? _rangeField(context)
              : const SizedBox(width: double.infinity),
        ),
        divider,
        _title(context, 'DEPARTMENT'),
        _chips([
          for (final d in IubDirectory.departments)
            Tooltip(
              message: d.name,
              child: SelectableChip(
                label: d.code,
                selected: f.departments.contains(d.code),
                showCheck: true,
                onSelected: (_) => _set(
                  f.copyWith(
                    departments: SearchFilterState.toggle(
                      f.departments,
                      d.code,
                    ),
                  ),
                ),
              ),
            ),
        ]),
        divider,
        _title(context, 'LEVEL'),
        _chips([
          for (final l in EventLevel.values)
            SelectableChip(
              label: l.label,
              selected: f.levels.contains(l),
              onSelected: (_) => _set(
                f.copyWith(levels: SearchFilterState.toggle(f.levels, l)),
              ),
            ),
        ]),
        divider,
        _title(context, 'VENUE'),
        AppDropdown<String>(
          items: ['', ...venues],
          value: f.venue ?? '',
          itemLabel: (v) => v.isEmpty ? 'All Venues' : v,
          prefixIcon: Icons.location_on_outlined,
          onChanged: (v) => _set(
            v == null || v.isEmpty
                ? f.copyWith(clearVenue: true)
                : f.copyWith(venue: v),
          ),
        ),
        divider,
        _title(context, 'CATEGORY'),
        _chips([
          for (final c in EventCategories.all)
            SelectableChip(
              label: c.label,
              icon: c.icon,
              selected: f.categories.contains(c.id),
              onSelected: (_) => _set(
                f.copyWith(
                  categories: SearchFilterState.toggle(f.categories, c.id),
                ),
              ),
            ),
        ]),
      ],
    );
  }
}

/// Phone Filters sheet: scrollable panel + sticky "Apply Filters (N)".
/// Returns the new filters, or null when dismissed.
Future<SearchFilterState?> showFilterSheet(
  BuildContext context, {
  required SearchFilterState initial,
  required List<String> venues,
  required int Function(SearchFilterState f) countFor,
}) => showModalBottomSheet<SearchFilterState>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  useRootNavigator: true,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
  constraints: BoxConstraints(
    maxHeight: MediaQuery.sizeOf(context).height * 0.92,
    maxWidth: 640,
  ),
  builder: (_) =>
      _FilterSheet(initial: initial, venues: venues, countFor: countFor),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.venues,
    required this.countFor,
  });

  final SearchFilterState initial;
  final List<String> venues;
  final int Function(SearchFilterState f) countFor;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late SearchFilterState _draft = widget.initial;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = widget.countFor(_draft);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            0,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Filters',
                  style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                ),
              ),
              TextButton(
                onPressed: _draft.activeCount == 0
                    ? null
                    : () => setState(
                        () => _draft = SearchFilterState(preset: _draft.preset),
                      ),
                child: const Text('Reset'),
              ),
            ],
          ),
        ),
        Divider(color: p.border, height: 1),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: FilterPanel(
              value: _draft,
              venues: widget.venues,
              onChanged: (f) => setState(() => _draft = f),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(top: BorderSide(color: p.border)),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.all(AppSpacing.page),
            child: AppButton(
              label: 'Apply Filters ($n ${n == 1 ? 'event' : 'events'})',
              onPressed: () => Navigator.of(context).pop(_draft),
            ),
          ),
        ),
      ],
    );
  }
}
