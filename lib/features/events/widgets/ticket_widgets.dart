import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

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
import '../../../data/models/event_model.dart';
import '../logic/event_form_logic.dart';
import '../logic/refund_policy.dart';
import 'wizard_widgets.dart';

Color tierColor(String id) => switch (id) {
  EventFormLogic.vip => AppColors.gold,
  EventFormLogic.frontRow => AppColors.accent,
  _ => AppColors.primary,
};

IconData tierIcon(String id) => switch (id) {
  EventFormLogic.vip => Icons.workspace_premium_rounded,
  EventFormLogic.frontRow => Icons.event_seat_rounded,
  _ => Icons.confirmation_number_outlined,
};

/// Icon + title + subtitle + switch, inside a bordered card.
class SettingSwitchTile extends StatelessWidget {
  const SettingSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.color = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;

  /// Null = disabled.
  final ValueChanged<bool>? onChanged;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onChanged != null;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      decoration: BoxDecoration(
        color: value && enabled ? color.withValues(alpha: 0.06) : p.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(
          color: value && enabled ? color.withValues(alpha: 0.4) : p.border,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile.adaptive(
          value: value,
          onChanged: onChanged == null
              ? null
              : (v) {
                  HapticFeedback.selectionClick();
                  onChanged!(v);
                },
          activeTrackColor: color,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brMd),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 2,
          ),
          secondary: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: enabled ? 0.12 : 0.05),
              borderRadius: AppRadius.brMd,
            ),
            child: Icon(icon, color: enabled ? color : p.textHint, size: 22),
          ),
          title: Text(
            title,
            style: AppTextStyles.bodyMedium.copyWith(
              color: enabled ? p.textPrimary : p.textHint,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ),
    );
  }
}

/// One option card with an icon (ticket mode / booking mode).
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      selected: selected,
      button: true,
      label: title,
      child: AppPressable(
        onTap: onTap,
        enabled: onTap != null,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.emphasized,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: selected ? p.primarySoft : p.surface,
            borderRadius: AppRadius.brMd,
            border: Border.all(
              color: selected ? AppColors.primary : p.border,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: selected ? AppColors.primary : p.textSecondary,
                size: 22,
              ),
              AppSpacing.h12,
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
                    Text(
                      subtitle,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.fast),
                transitionBuilder: (c, a) =>
                    ScaleTransition(scale: a, child: c),
                child: Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  key: ValueKey(selected),
                  color: selected ? AppColors.primary : p.textHint,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Price / seats / perks of one tier. Keeps its own text controllers and
/// syncs them when the provider changes a value (e.g. venue capacity).
class TierEditorCard extends StatefulWidget {
  const TierEditorCard({
    super.key,
    required this.tier,
    required this.isFree,
    required this.onChanged,
    required this.mainLabel,
    this.otherLabel,
    this.enabled = true,
    this.onToggle,
    this.error,
    this.readOnly = false,
  });

  final TicketTier tier;
  final bool isFree;

  /// Price field labels. [otherLabel] null = one price for everyone.
  final String mainLabel;
  final String? otherLabel;

  /// Tier switch is on (Tiers mode).
  final bool enabled;

  /// Null in Simple mode (General is always on).
  final ValueChanged<bool>? onToggle;
  final void Function({
    int? studentPrice,
    int? outsiderPrice,
    int? capacity,
    List<String>? perks,
  })
  onChanged;
  final String? error;
  final bool readOnly;

  @override
  State<TierEditorCard> createState() => _TierEditorCardState();
}

class _TierEditorCardState extends State<TierEditorCard> {
  late final _student = TextEditingController(
    text: _num(widget.tier.studentPrice),
  );
  late final _outsider = TextEditingController(
    text: _num(widget.tier.outsiderPrice),
  );
  late final _capacity = TextEditingController(
    text: _num(widget.tier.capacity),
  );
  final _perk = TextEditingController();

  static String _num(int v) => v == 0 ? '' : '$v';
  static int _parse(String v) => int.tryParse(v.trim()) ?? 0;

  @override
  void didUpdateWidget(TierEditorCard old) {
    super.didUpdateWidget(old);
    final t = widget.tier;
    void sync(TextEditingController c, int v) {
      if (_parse(c.text) != v) c.text = _num(v);
    }

    sync(_student, t.studentPrice);
    sync(_outsider, t.outsiderPrice);
    sync(_capacity, t.capacity);
  }

  @override
  void dispose() {
    _student.dispose();
    _outsider.dispose();
    _capacity.dispose();
    _perk.dispose();
    super.dispose();
  }

  void _addPerk() {
    final t = _perk.text.trim();
    final perks = widget.tier.perks;
    if (t.isEmpty) return;
    if (perks.length >= EventFormLogic.maxPerks) {
      context.showToast(
        'At most ${EventFormLogic.maxPerks} perks',
        type: ToastType.warning,
      );
      return;
    }
    if (perks.any((x) => x.toLowerCase() == t.toLowerCase())) {
      _perk.clear();
      return;
    }
    widget.onChanged(perks: [...perks, t]);
    _perk.clear();
  }

  Widget _numberField({
    required String label,
    required TextEditingController controller,
    required ValueChanged<int> onChanged,
    String? prefix,
    int digits = 6,
  }) {
    final p = context.palette;
    return TextField(
      controller: controller,
      enabled: !widget.readOnly,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(digits),
      ],
      onChanged: (v) => onChanged(_parse(v)),
      style: AppTextStyles.body.copyWith(color: p.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        hintText: '0',
        prefixText: prefix,
        isDense: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = widget.tier;
    final color = tierColor(t.id);
    final on = widget.enabled;
    final err = widget.error;
    final toggle = widget.onToggle;
    final other = widget.otherLabel;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(
          color: err != null
              ? AppColors.error
              : on
              ? color.withValues(alpha: 0.5)
              : p.border,
          width: on ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: on ? color.withValues(alpha: 0.08) : null,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg),
              ),
            ),
            child: Row(
              children: [
                Icon(tierIcon(t.id), color: on ? color : p.textHint, size: 22),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    t.name,
                    style: AppTextStyles.title.copyWith(
                      color: on ? p.textPrimary : p.textHint,
                    ),
                  ),
                ),
                if (on && t.capacity > 0)
                  Text(
                    widget.isFree
                        ? 'Free'
                        : Formatters.currency(t.studentPrice, freeLabel: true),
                    style: AppTextStyles.label.copyWith(color: color),
                  ),
                if (toggle != null)
                  Switch.adaptive(
                    value: on,
                    activeTrackColor: color,
                    onChanged: widget.readOnly ? null : toggle,
                  )
                else
                  AppSpacing.h8,
              ],
            ),
          ),
          AnimatedSize(
            duration: AppMotion.of(context, AppMotion.normal),
            curve: AppMotion.emphasized,
            alignment: Alignment.topCenter,
            child: !on
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!widget.isFree) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _numberField(
                                  label: widget.mainLabel,
                                  prefix: 'Rs. ',
                                  controller: _student,
                                  onChanged: (v) =>
                                      widget.onChanged(studentPrice: v),
                                ),
                              ),
                              if (other != null) ...[
                                AppSpacing.h12,
                                Expanded(
                                  child: _numberField(
                                    label: other,
                                    prefix: 'Rs. ',
                                    controller: _outsider,
                                    onChanged: (v) =>
                                        widget.onChanged(outsiderPrice: v),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          AppSpacing.v12,
                        ],
                        _numberField(
                          label: 'Seats',
                          controller: _capacity,
                          digits: 5,
                          onChanged: (v) => widget.onChanged(capacity: v),
                        ),
                        if (err != null) FieldErrorText(err),
                        AppSpacing.v12,
                        _perks(color),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _perks(Color color) {
    final p = context.palette;
    final perks = widget.tier.perks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Perks (optional)',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v8,
        if (perks.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final perk in perks)
                InputChip(
                  key: ValueKey(perk),
                  label: Text(perk),
                  labelStyle: AppTextStyles.caption.copyWith(
                    color: p.textPrimary,
                  ),
                  backgroundColor: color.withValues(alpha: 0.08),
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                  onDeleted: widget.readOnly
                      ? null
                      : () => widget.onChanged(
                          perks: [
                            for (final x in perks)
                              if (x != perk) x,
                          ],
                        ),
                ),
            ],
          ),
          AppSpacing.v8,
        ],
        if (!widget.readOnly && perks.length < EventFormLogic.maxPerks)
          TextField(
            controller: _perk,
            maxLength: EventFormLogic.perkMax,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addPerk(),
            style: AppTextStyles.body.copyWith(color: p.textPrimary),
            decoration: InputDecoration(
              hintText: 'e.g. Free lunch',
              isDense: true,
              counterText: '',
              suffixIcon: IconButton(
                tooltip: 'Add perk',
                onPressed: _addPerk,
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ),
          ),
      ],
    );
  }
}

/// Total seats vs venue capacity + warnings.
class CapacitySummary extends StatelessWidget {
  const CapacitySummary({
    super.key,
    required this.check,
    required this.venueCapacity,
  });

  final TierCheck check;
  final int venueCapacity;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final over = venueCapacity > 0 && check.total > venueCapacity;
    final ratio = venueCapacity == 0
        ? 0.0
        : (check.total / venueCapacity).clamp(0.0, 1.0);
    final color = over ? AppColors.error : AppColors.success;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.event_seat_outlined, size: 18, color: p.textSecondary),
              AppSpacing.h8,
              Expanded(
                child: Text(
                  'Total seats',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
              Text(
                venueCapacity > 0
                    ? '${Formatters.number(check.total)} / '
                          '${Formatters.number(venueCapacity)}'
                    : Formatters.number(check.total),
                style: AppTextStyles.label.copyWith(
                  color: over ? AppColors.error : p.textPrimary,
                ),
              ),
            ],
          ),
          if (venueCapacity > 0) ...[
            AppSpacing.v8,
            ClipRRect(
              borderRadius: AppRadius.brPill,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: ratio),
                duration: AppMotion.of(context, AppMotion.normal),
                builder: (context, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  color: color,
                  backgroundColor: p.border,
                ),
              ),
            ),
          ],
          for (final w in check.warnings)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  AppSpacing.h8,
                  Expanded(
                    child: Text(
                      w,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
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

/// Step 4 / web side panel: everything the admin will review.
class EventSummaryCard extends StatelessWidget {
  const EventSummaryCard({
    super.key,
    required this.event,
    this.compact = false,
  });

  final EventModel event;

  /// Web live panel (no settings rows).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cat = EventCategories.all
        .where((c) => c.id == e.category)
        .firstOrNull;
    Widget row(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: p.textSecondary),
          AppSpacing.h8,
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
          ),
        ],
      ),
    );
    final tiers = e.sortedTiers;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 16 / 7,
            child: e.coverUrl.isEmpty
                ? Container(
                    color: p.primarySoft,
                    child: const Icon(
                      Icons.image_outlined,
                      color: AppColors.primary,
                      size: 36,
                    ),
                  )
                : AppNetworkImage(url: e.coverUrl, memCacheWidth: 700),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  e.title.trim().isEmpty ? 'Untitled event' : e.title,
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                row(
                  Icons.calendar_today_outlined,
                  '${Formatters.dateWithDay(e.startAt)} · '
                  '${Formatters.timeRange(e.startAt, e.endAt)}',
                ),
                row(
                  Icons.location_on_outlined,
                  e.venueName.isEmpty ? 'Venue not chosen' : e.venueName,
                ),
                row(
                  Icons.category_outlined,
                  '${cat?.label ?? 'No category'} · '
                  '${EventFormLogic.levelLabel(e)}',
                ),
                row(
                  Icons.confirmation_number_outlined,
                  e.isFree
                      ? 'Free · ${Formatters.number(e.totalCapacity)} seats'
                      : '${e.priceLabel} · '
                            '${Formatters.number(e.totalCapacity)} seats',
                ),
                if (!compact) ...[
                  if (tiers.length > 1) ...[
                    AppSpacing.v8,
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in tiers)
                          AppChip(
                            label:
                                '${t.name} · ${e.isFree ? 'Free' : Formatters.currency(t.studentPrice, freeLabel: true)}',
                            color: tierColor(t.id),
                            dense: true,
                          ),
                      ],
                    ),
                  ],
                  row(Icons.storefront_outlined, e.bookingMode.label),
                  row(Icons.groups_2_outlined, EventFormLogic.audienceLine(e)),
                  row(
                    Icons.undo_rounded,
                    e.refundAllowed
                        ? 'Refunds until ${RefundPolicy.window(e.refundCutoffHours)} before'
                        : 'No refunds',
                  ),
                  row(
                    Icons.mic_none_rounded,
                    '${e.speakers.length} speaker'
                    '${e.speakers.length == 1 ? '' : 's'} · '
                    '${e.galleryUrls.length + (e.coverUrl.isEmpty ? 0 : 1)} '
                    'images',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: AppMotion.of(context, AppMotion.normal));
  }
}

/// Small header used inside the steps ("Speakers", "Ticket tiers"…).
class FormBlockTitle extends StatelessWidget {
  const FormBlockTitle(this.title, {super.key, this.note, this.trailing});

  final String title;
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: title,
                children: [
                  if (note != null)
                    TextSpan(
                      text: '  $note',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
              style: AppTextStyles.title.copyWith(color: p.textPrimary),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Booking mode as 3 choice cards.
class BookingModePicker extends StatelessWidget {
  const BookingModePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final BookingMode value;
  final ValueChanged<BookingMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cb = onChanged;
    (IconData, String) info(BookingMode m) => switch (m) {
      BookingMode.online => (
        Icons.phone_iphone_rounded,
        'Students book in the app only',
      ),
      BookingMode.physical => (
        Icons.storefront_outlined,
        'Tickets sold at the venue (walk-in)',
      ),
      BookingMode.both => (
        Icons.sync_alt_rounded,
        'In the app and at the venue',
      ),
    };
    return Column(
      children: [
        for (final m in BookingMode.values)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ChoiceCard(
              icon: info(m).$1,
              title: m.label,
              subtitle: info(m).$2,
              selected: value == m,
              onTap: cb == null ? null : () => cb(m),
            ),
          ),
      ],
    );
  }
}
