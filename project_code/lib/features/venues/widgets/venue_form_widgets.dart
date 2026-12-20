import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/venue_form_provider.dart';
import '../../maps/widgets/mini_map_preview.dart';
import '../logic/venue_logic.dart';
import 'venue_widgets.dart';

/// "BASIC INFO" block. Phone: flat with a divider under it (design).
/// [card] (web): a bordered panel.
class VenueFormSection extends StatelessWidget {
  const VenueFormSection({
    super.key,
    required this.title,
    required this.child,
    this.note,
    this.card = false,
    this.divider = true,
  });

  final String title;
  final String? note;
  final Widget child;
  final bool card;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: title.toUpperCase(),
            children: [
              if (note != null)
                TextSpan(
                  text: '  $note',
                  style: AppTextStyles.caption.copyWith(
                    color: p.textSecondary,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          style: AppTextStyles.label.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        AppSpacing.v12,
        child,
      ],
    );
    if (card) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brLg,
          border: Border.all(color: p.border.withValues(alpha: 0.8)),
        ),
        child: content,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.page,
            vertical: AppSpacing.lg,
          ),
          child: content,
        ),
        if (divider) Divider(height: 1, thickness: 1, color: p.border),
      ],
    );
  }
}

/// Field label with a red " *" (same style as [AppTextField]'s label).
class RequiredLabel extends StatelessWidget {
  const RequiredLabel(this.text, {super.key, this.required = true});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: AppColors.error),
              ),
          ],
        ),
        style: AppTextStyles.bodyMedium.copyWith(
          color: context.palette.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// Two fields side by side; stacked when narrow.
class FormPair extends StatelessWidget {
  const FormPair({super.key, required this.left, required this.right});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 330) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, AppSpacing.v16, right],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            AppSpacing.h12,
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

/// Capacity number with ▲ / ▼ (hold to repeat).
class CapacityField extends StatefulWidget {
  const CapacityField({super.key, required this.controller});
  final TextEditingController controller;

  @override
  State<CapacityField> createState() => _CapacityFieldState();
}

class _CapacityFieldState extends State<CapacityField> {
  Timer? _repeat;

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  void _step(int delta) {
    final next = VenueLogic.stepCapacity(
      int.tryParse(widget.controller.text.trim()),
      delta,
    );
    widget.controller.value = TextEditingValue(
      text: '$next',
      selection: TextSelection.collapsed(offset: '$next'.length),
    );
    HapticFeedback.selectionClick();
  }

  Widget _arrow(IconData icon, int delta, String tip) {
    return Expanded(
      child: Tooltip(
        message: tip,
        child: GestureDetector(
          onLongPressStart: (_) {
            _repeat = Timer.periodic(
              const Duration(milliseconds: 70),
              (_) => _step(delta * 10),
            );
          },
          onLongPressEnd: (_) => _repeat?.cancel(),
          child: InkWell(
            onTap: () => _step(delta),
            child: Center(child: Icon(icon, size: 18)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppTextField(
      controller: widget.controller,
      hint: 'Enter capacity',
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(5),
      ],
      validator: VenueLogic.capacityError,
      suffix: Container(
        width: 36,
        height: 48,
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: p.border)),
        ),
        child: Column(
          children: [
            _arrow(Icons.keyboard_arrow_up_rounded, 1, 'Increase'),
            Divider(height: 1, color: p.border),
            _arrow(Icons.keyboard_arrow_down_rounded, -1, 'Decrease'),
          ],
        ),
      ),
    );
  }
}

/// Facility multi-select chips with icons.
class FacilityPicker extends StatelessWidget {
  const FacilityPicker({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  final List<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final f in VenueCatalog.facilities)
          Builder(
            builder: (context) {
              final on = selected.contains(f);
              return Semantics(
                button: true,
                selected: on,
                label: f,
                child: AppPressable(
                  onTap: () => onToggle(f),
                  child: AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.fast),
                    curve: AppMotion.enter,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: on ? p.primarySoft : p.surface,
                      borderRadius: AppRadius.brSm,
                      border: Border.all(
                        color: on ? AppColors.primary : p.border,
                        width: on ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: AppMotion.of(context, AppMotion.fast),
                          transitionBuilder: (child, a) =>
                              ScaleTransition(scale: a, child: child),
                          child: Icon(
                            on ? Icons.check_rounded : facilityIcon(f),
                            key: ValueKey(on),
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          f,
                          style: AppTextStyles.caption.copyWith(
                            color: on ? AppColors.primary : p.textPrimary,
                            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// 5 photo slots in one row (design): photos, then "Add Photo", then
/// empty frames. Long-press a photo → make it the cover.
class VenuePhotoSlots extends StatelessWidget {
  const VenuePhotoSlots({
    super.key,
    required this.photos,
    required this.onAdd,
    required this.onRemove,
    required this.onMakeCover,
    this.uploading = false,
  });

  final List<VenuePhoto> photos;
  final VoidCallback? onAdd;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onMakeCover;

  /// Local photos show a spinner while the save uploads them.
  final bool uploading;

  static const int _slots = AppConstants.maxVenuePhotos;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) {
        const gap = AppSpacing.sm;
        final size = ((c.maxWidth - gap * (_slots - 1)) / _slots).clamp(
          40.0,
          120.0,
        );
        Widget frame(Widget child) =>
            SizedBox(width: size, height: size, child: child);
        return Row(
          children: [
            for (var i = 0; i < _slots; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              if (i < photos.length)
                frame(_photo(context, i, size))
              else if (i == photos.length && onAdd != null)
                frame(
                  Semantics(
                    button: true,
                    label: 'Add photo',
                    child: AppPressable(
                      onTap: onAdd,
                      child: DottedTile(
                        color: AppColors.primary,
                        background: p.primarySoft,
                        icon: Icons.add_rounded,
                        label: size < 64 ? '' : 'Add Photo',
                      ),
                    ),
                  ),
                )
              else
                frame(
                  Container(
                    decoration: BoxDecoration(
                      color: p.surfaceVariant,
                      borderRadius: AppRadius.brMd,
                      border: Border.all(color: p.border),
                    ),
                    child: Icon(
                      Icons.image_outlined,
                      color: p.textHint,
                      size: size * 0.32,
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _photo(BuildContext context, int i, double size) {
    final ph = photos[i];
    final src = ph.source;
    final local = ph.url == null;
    final img = !local
        ? AppNetworkImage(url: src, memCacheWidth: 300)
        : kIsWeb
        ? Image.network(src, fit: BoxFit.cover, cacheWidth: 300)
        : Image.file(File(src), fit: BoxFit.cover, cacheWidth: 300);
    return Tooltip(
      message: i == 0 ? 'Cover photo' : 'Long-press to make cover',
      child: GestureDetector(
        onLongPress: i == 0
            ? null
            : () {
                HapticFeedback.mediumImpact();
                onMakeCover(i);
              },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: AppRadius.brMd, child: img),
            if (uploading && local)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: AppRadius.brMd,
                ),
                child: const Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 3,
              right: 3,
              child: Semantics(
                button: true,
                label: 'Remove photo ${i + 1}',
                child: GestureDetector(
                  onTap: uploading ? null : () => onRemove(i),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            if (i == 0 && size >= 56)
              Positioned(
                left: 4,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'Cover',
                    style: AppTextStyles.micro.copyWith(color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Map preview + "Pick on Map". No pin yet → a dashed placeholder.
class VenueLocationPicker extends StatelessWidget {
  const VenueLocationPicker({
    super.key,
    required this.location,
    required this.onPick,
    this.error = false,
    this.mapHeight = 120,
    this.stacked = false,
  });

  final LatLng? location;
  final VoidCallback onPick;
  final bool error;
  final double mapHeight;

  /// Map on top, button under it (web side panel).
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final loc = location;
    final map = AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      child: loc != null
          ? MiniMapPreview(
              key: ValueKey(loc),
              point: loc,
              height: mapHeight,
              onTap: onPick,
            )
          : AppPressable(
              key: const ValueKey('empty'),
              onTap: onPick,
              child: Container(
                height: mapHeight,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: error ? p.errorSoft : p.surfaceVariant,
                  borderRadius: AppRadius.brLg,
                  border: Border.all(color: error ? AppColors.error : p.border),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_location_alt_outlined,
                      color: error ? AppColors.error : AppColors.primary,
                      size: 28,
                    ),
                    AppSpacing.v4,
                    Text(
                      error ? 'Location is required' : 'No location yet',
                      style: AppTextStyles.caption.copyWith(
                        color: error ? AppColors.error : p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
    final button = AppButton(
      label: 'Pick on Map',
      size: AppButtonSize.sm,
      onPressed: onPick,
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (stacked || c.maxWidth < 300) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [map, AppSpacing.v12, button],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: map),
            AppSpacing.h16,
            Expanded(flex: 2, child: button),
          ],
        );
      },
    );
  }
}

/// "Active" + "Maintenance mode" switches.
class VenueStatusToggles extends StatelessWidget {
  const VenueStatusToggles({
    super.key,
    required this.active,
    required this.maintenance,
    required this.onActive,
    required this.onMaintenance,
  });

  final bool active;
  final bool maintenance;
  final ValueChanged<bool> onActive;
  final ValueChanged<bool> onMaintenance;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.body.copyWith(color: p.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Switch.adaptive(
              value: value,
              activeTrackColor: label == 'Active'
                  ? AppColors.primary
                  : AppColors.accent,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                onChanged(v);
              },
            ),
          ],
        );
    final on = toggle('Active', active, onActive);
    final repair = toggle('Maintenance mode', maintenance, onMaintenance);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 330
          ? Column(children: [on, repair])
          : Row(
              children: [
                Expanded(flex: 2, child: on),
                AppSpacing.h16,
                Expanded(flex: 3, child: repair),
              ],
            ),
    );
  }
}

/// "Uploading photos 1/3…" / "Checking name…" / "Saving…" + bar.
class VenueSaveProgress extends StatelessWidget {
  const VenueSaveProgress({
    super.key,
    required this.step,
    required this.done,
    required this.total,
  });

  final VenueSaveStep step;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = switch (step) {
      VenueSaveStep.idle => '',
      VenueSaveStep.checking => 'Checking the name…',
      VenueSaveStep.uploading => 'Uploading photos $done/$total…',
      VenueSaveStep.saving => 'Saving venue…',
    };
    final value = step == VenueSaveStep.uploading && total > 0
        ? done / total
        : null;
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
      child: step == VenueSaveStep.idle
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    text,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                  AppSpacing.v8,
                  ClipRRect(
                    borderRadius: AppRadius.brPill,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: value ?? 0),
                      duration: AppMotion.of(context, AppMotion.normal),
                      builder: (context, v, _) => LinearProgressIndicator(
                        value: value == null ? null : v,
                        minHeight: 6,
                        backgroundColor: p.primarySoft,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
