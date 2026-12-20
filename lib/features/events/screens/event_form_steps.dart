import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../providers/event_form_provider.dart';
import '../../../providers/map_picker_provider.dart';
import '../../maps/logic/map_logic.dart';
import '../../users/logic/scope_logic.dart';
import '../../venues/widgets/venue_form_widgets.dart' show VenueLocationPicker;
import '../logic/event_form_logic.dart';
import '../logic/refund_policy.dart';
import '../widgets/media_widgets.dart';
import '../widgets/ticket_widgets.dart';
import '../widgets/wizard_widgets.dart';

/// Wraps a step: validation shows once Next was pressed on it.
class _StepForm extends StatelessWidget {
  const _StepForm({required this.step, required this.children});

  final int step;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tried = context.select<EventFormProvider, bool>((p) => p.tried(step));
    return Form(
      autovalidateMode: tried
          ? AutovalidateMode.always
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) children[i].staggered(i),
        ],
      ),
    );
  }
}

/// Step 1 — title, description, category, audience, schedule, venue, tags.
class BasicInfoStep extends StatefulWidget {
  const BasicInfoStep({super.key, required this.wide});
  final bool wide;

  @override
  State<BasicInfoStep> createState() => _BasicInfoStepState();
}

class _BasicInfoStepState extends State<BasicInfoStep> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _placeName;
  late final TextEditingController _placeAddress;

  @override
  void initState() {
    super.initState();
    final p = context.read<EventFormProvider>();
    _title = TextEditingController(text: p.title);
    _description = TextEditingController(text: p.description);
    _placeName = TextEditingController(text: p.placeName);
    _placeAddress = TextEditingController(text: p.placeAddress);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _placeName.dispose();
    _placeAddress.dispose();
    super.dispose();
  }

  /// Map picker (search, drag the pin, my location) → name + address.
  Future<void> _pickPlace(EventFormProvider p) async {
    context.unfocus();
    final point = p.placePoint;
    final picked = await context.push<PickedLocation>(
      RouteNames.mapPicker,
      extra: point == null
          ? null
          : PickedLocation(point: point, address: p.placeAddress),
    );
    if (picked == null || !mounted) return;
    p.setPlace(picked);
    if (_placeName.text != p.placeName) _placeName.text = p.placeName;
    if (_placeAddress.text != p.placeAddress) {
      _placeAddress.text = p.placeAddress;
    }
    HapticFeedback.lightImpact();
  }

  Widget _otherPlace(EventFormProvider p) {
    final point = p.placePoint;
    final pal = context.palette;
    return Column(
      key: const ValueKey('other'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          label: 'Venue name',
          hint: 'e.g. Sports Complex, Hotel One Banquet Hall',
          controller: _placeName,
          isRequired: true,
          prefixIcon: Icons.storefront_outlined,
          maxLength: EventFormLogic.placeNameMax,
          showCounter: false,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: p.setPlaceName,
          validator: (v) => EventFormLogic.placeNameError(v ?? ''),
        ),
        AppSpacing.v12,
        VenueLocationPicker(
          location: point,
          onPick: () => _pickPlace(p),
          mapHeight: widget.wide ? 150 : 120,
        ),
        if (point != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Row(
              children: [
                Icon(Icons.near_me_outlined, size: 16, color: pal.textHint),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    EventFormLogic.campusDistanceLabel(
                      GeoMath.haversineKm(MapDefaults.iubCampus, point),
                    ),
                    style: AppTextStyles.caption.copyWith(
                      color: pal.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        AppSpacing.v12,
        AppTextField(
          label: 'Address',
          hint: 'Filled from the map — edit if needed',
          controller: _placeAddress,
          prefixIcon: Icons.place_outlined,
          maxLength: EventFormLogic.placeAddressMax,
          showCounter: false,
          maxLines: 2,
          minLines: 1,
          onChanged: p.setPlaceAddress,
        ),
        AppSpacing.v8,
        Text(
          'Typed venues are not checked for time clashes. Pin the map so '
          'students get directions.',
          style: AppTextStyles.caption.copyWith(color: pal.textHint),
        ),
      ],
    );
  }

  Widget _labelled(String label, Widget field, {String? note}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      RequiredLabelText(label, note: note),
      field,
    ],
  );

  Widget _venue(EventFormProvider p) {
    if (p.minorOnly) {
      return AppTextField(
        label: 'Venue',
        initialValue: p.initial?.venueName ?? '',
        locked: true,
      );
    }
    final custom = p.customVenue;
    final onCampusMap = custom &&
        p.placePoint != null &&
        GeoMath.haversineKm(MapDefaults.iubCampus, p.placePoint!) < 1.5;
    final Widget field;
    if (p.venuesError != null) {
      field = InfoBanner(
        type: BannerType.error,
        message: "Couldn't load venues. Check your internet.",
        actionLabel: 'Retry',
        onAction: p.loadVenues,
      );
    } else if (!p.venuesLoaded) {
      field = const SkeletonBox(height: 52, radius: 12);
    } else if (p.venues.isEmpty) {
      field = const InfoBanner(
        type: BannerType.warning,
        message: 'No bookable venues yet. Ask an admin to add one.',
      );
    } else {
      field = AppDropdown<String>(
        items: [for (final v in p.venues) v.id],
        itemLabel: (id) {
          final v = p.venues.firstWhere((x) => x.id == id);
          return '${v.name} · ${Formatters.number(v.capacity)} seats';
        },
        value: p.venueId,
        hint: 'Choose a venue',
        prefixIcon: Icons.location_on_outlined,
        onChanged: (id) {
          HapticFeedback.selectionClick();
          p.setVenue(id);
        },
        validator: (_) => p.venueError,
      );
    }
    final campus = Column(
      key: const ValueKey('campus'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (p.venueUnavailable) ...[
          const InfoBanner(
            type: BannerType.warning,
            message:
                'The saved venue is no longer available. Please choose '
                'another one.',
          ),
          AppSpacing.v8,
        ],
        field,
        AppSpacing.v8,
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              p.setCustomVenue(true);
              await _pickPlace(p);
            },
            icon: const Icon(Icons.map_outlined),
            label: const Text('Choose a campus location from map'),
          ),
        ),
        ClashStatusView(
          status: p.clash,
          slot: p.clashSlot,
          eventStart: p.start,
        ),
      ],
    );
    void choose(bool v) {
      HapticFeedback.selectionClick();
      p.setCustomVenue(v);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const RequiredLabelText(
          'Event location',
          note: 'Choose inside the university or outside the university.',
        ),
        _Pair(
          left: ChoiceCard(
            icon: Icons.account_balance_outlined,
            title: 'Inside university',
            subtitle: 'Venue list or choose a map location',
            selected: !custom || onCampusMap,
            onTap: () => choose(false),
          ),
          right: ChoiceCard(
            icon: Icons.travel_explore_rounded,
            title: 'Outside university',
            subtitle: 'Enter a place and choose it on the map',
            selected: custom && !onCampusMap,
            onTap: () => choose(true),
          ),
        ),
        AppSpacing.v12,
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.emphasized,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            child: custom ? _otherPlace(p) : campus,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventFormProvider>();
    final tried = p.tried(0);
    final locked = p.minorOnly;
    final startErr = tried && !locked
        ? EventFormLogic.startError(p.start, p.now)
        : null;
    final endErr = tried && !locked
        ? EventFormLogic.endError(p.start, p.end)
        : null;
    return _StepForm(
      step: 0,
      children: [
        AppTextField(
          label: 'Event Title',
          hint: 'e.g. AI & The Future of Work',
          controller: _title,
          isRequired: true,
          locked: locked,
          maxLength: EventFormLogic.titleMax,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: p.setTitle,
          validator: (v) => EventFormLogic.titleError(v ?? ''),
        ),
        AppSpacing.v16,
        AppTextField(
          label:
              'Description (Max ${EventFormLogic.descriptionMax} characters)',
          hint: 'What is the event about, and who should come?',
          controller: _description,
          isRequired: true,
          maxLength: EventFormLogic.descriptionMax,
          showCounter: true,
          maxLines: 6,
          minLines: 4,
          textCapitalization: TextCapitalization.sentences,
          onChanged: p.setDescription,
          validator: (v) => EventFormLogic.descriptionError(v ?? ''),
        ),
        AppSpacing.v16,
        _Pair(
          left: _labelled(
            'Category',
            AppDropdown<String>(
              items: [for (final c in EventCategories.all) c.id],
              itemLabel: (id) =>
                  EventCategories.all.firstWhere((c) => c.id == id).label,
              value: p.category,
              hint: 'Select',
              enabled: !locked,
              onChanged: p.setCategory,
              validator: (v) => tried && v == null ? 'Choose a category' : null,
            ),
          ),
          right: _labelled(
            'Event level / audience',
            locked || p.audienceOptions.length < 2
                ? _AudienceCard(
                    level: p.level,
                    name: p.audience.name,
                    approver: p.approverName,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppDropdown<StaffScope>(
                        items: p.audienceOptions,
                        itemLabel: (s) =>
                            '${s.level.label} Level · ${s.name}',
                        value: p.audience,
                        prefixIcon: Icons.groups_2_outlined,
                        onChanged: (s) {
                          if (s != null) p.setAudience(s);
                        },
                      ),
                      if (p.approverName case final who?) ...[
                        AppSpacing.v4,
                        Text(
                          'Reviewed by $who',
                          style: AppTextStyles.caption.copyWith(
                            color: context.palette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
            note: 'Clearly identifies University, Faculty or Department scope.',
          ),
        ),
        AppSpacing.v16,
        _Pair(
          left: DateTimeBoxes(
            label: 'Start Date & Time',
            value: p.start,
            enabled: !locked,
            error: startErr,
            onChanged: p.setStart,
          ),
          right: DateTimeBoxes(
            label: 'End Date & Time',
            value: p.end,
            enabled: !locked,
            error: endErr,
            onChanged: p.setEnd,
          ),
        ),
        AppSpacing.v16,
        _venue(p),
        AppSpacing.v16,
        RequiredLabelText(
          'Interest Tags',
          required: false,
          note: '(Select up to ${AppConstants.maxInterestTags})',
        ),
        TagPickerField(
          selected: p.tags,
          onToggle: p.toggleTag,
          wide: widget.wide,
        ),
      ],
    );
  }
}

/// Read-only level + department / faculty (set by the organizer's admin).
class _AudienceCard extends StatelessWidget {
  const _AudienceCard({
    required this.level,
    required this.name,
    required this.approver,
  });

  final EventLevel level;
  final String name;
  final String? approver;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final icon = switch (level) {
      EventLevel.university => Icons.school_rounded,
      EventLevel.faculty => Icons.account_balance_rounded,
      EventLevel.department => Icons.apartment_rounded,
    };
    final who = approver;
    return Tooltip(
      message: 'Who can book this event. Your admin reviews it.',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: pal.primarySoft.withValues(alpha: context.isDark ? 0.4 : 0.6),
          borderRadius: AppRadius.brMd,
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.accent],
                ),
                borderRadius: AppRadius.brSm,
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: pal.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    who == null
                        ? '${level.label} level'
                        : '${level.label} level · Reviewed by $who',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: pal.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.lock_outline_rounded, size: 18, color: pal.textHint),
          ],
        ),
      ),
    );
  }
}

/// Two fields side by side; stacked when narrow.
class _Pair extends StatelessWidget {
  const _Pair({required this.left, required this.right});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 330
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, AppSpacing.v16, right],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              AppSpacing.h12,
              Expanded(child: right),
            ],
          ),
  );
}

/// Step 2 — images (cover first) and speakers.
class MediaStep extends StatelessWidget {
  const MediaStep({super.key, required this.wide});
  final bool wide;

  Future<void> _addImages(BuildContext context, EventFormProvider p) async {
    final room = AppConstants.maxGalleryImages - p.images.length;
    final files = await pickEventImages(context, room);
    if (files.isEmpty || !context.mounted) return;
    final dropped = p.addImages(files);
    if (dropped > 0) {
      context.showToast(
        'Only ${AppConstants.maxGalleryImages} images allowed — '
        '$dropped skipped',
        type: ToastType.warning,
      );
    }
  }

  Future<void> _editSpeaker(
    BuildContext context,
    EventFormProvider p, [
    SpeakerModel? speaker,
  ]) async {
    final saved = await showSpeakerEditor(
      context,
      speaker: speaker ?? SpeakerModel(id: p.newSpeakerId(), name: ''),
      isNew: speaker == null,
      upload: p.uploadSpeakerPhoto,
      wide: wide,
    );
    if (saved == null) return;
    p.saveSpeaker(saved);
    HapticFeedback.lightImpact();
  }

  Future<void> _removeSpeaker(
    BuildContext context,
    EventFormProvider p,
    SpeakerModel s,
  ) async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Remove speaker?',
      message: '${s.name} will be removed from this event.',
      confirmLabel: 'Remove',
    );
    if (ok) p.removeSpeaker(s.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventFormProvider>();
    final pal = context.palette;
    final err = p.tried(1) ? p.imagesError : null;
    return _StepForm(
      step: 1,
      children: [
        FormBlockTitle(
          'Event Images',
          note: '(max ${AppConstants.maxGalleryImages} · first is the cover)',
          trailing: Text(
            '${p.images.length}/${AppConstants.maxGalleryImages}',
            style: AppTextStyles.caption.copyWith(color: pal.textSecondary),
          ),
        ),
        EventImageStrip(
          images: p.images,
          tileSize: wide ? 120 : 96,
          onAdd: p.canAddImage ? () => _addImages(context, p) : null,
          onRemove: p.removeImage,
          onRetry: p.retryImage,
          onMove: p.moveImage,
        ),
        if (err != null)
          FieldErrorText(err)
        else
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              p.images.length > 1
                  ? 'Long-press and drag an image to reorder.'
                  : 'Use a clear 16:9 image — it is the first thing '
                        'students see.',
              style: AppTextStyles.caption.copyWith(color: pal.textHint),
            ),
          ),
        AppSpacing.v24,
        FormBlockTitle(
          'Speakers',
          note: '(optional)',
          trailing: p.speakers.isEmpty
              ? null
              : Text(
                  '${p.speakers.length}/${AppConstants.maxSpeakers}',
                  style: AppTextStyles.caption.copyWith(
                    color: pal.textSecondary,
                  ),
                ),
        ),
        SpeakerListEditor(
          speakers: p.speakers,
          onAdd: () => _editSpeaker(context, p),
          onEdit: (s) => _editSpeaker(context, p, s),
          onRemove: (s) => _removeSpeaker(context, p, s),
          onMove: p.moveSpeaker,
        ),
      ],
    );
  }
}

/// Step 3 — free toggle, other departments / faculties, Simple / Tiers,
/// prices and seats.
class TicketsStep extends StatelessWidget {
  const TicketsStep({super.key});

  Widget _tier(EventFormProvider p, String id, {required bool simple}) {
    final t = p.tiers[id] ?? EventFormLogic.presetTier(id);
    final locked = p.minorOnly;
    final (main, other) = EventFormLogic.priceLabels(p.level);
    return TierEditorCard(
      key: ValueKey(id),
      tier: t,
      isFree: p.isFree,
      mainLabel: main,
      otherLabel: p.outsidersOn ? other : null,
      readOnly: locked,
      enabled: simple || p.enabledTiers.contains(id),
      onToggle: simple ? null : (v) => p.setTierEnabled(id, v),
      error: p.tried(2) ? p.tierCheck.errors[id] : null,
      onChanged:
          ({
            int? studentPrice,
            int? outsiderPrice,
            int? capacity,
            List<String>? perks,
          }) => p.updateTier(
            id,
            studentPrice: studentPrice,
            outsiderPrice: outsiderPrice,
            capacity: capacity,
            perks: perks,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventFormProvider>();
    final locked = p.minorOnly;
    final simple = p.mode == TicketMode.simple;
    final formErr = p.tried(2) ? p.tierCheck.formError : null;
    final group = EventFormLogic.outsiderGroup(p.level);
    return _StepForm(
      step: 2,
      children: [
        if (locked) ...[
          const InfoBanner(
            message:
                'Tickets can not change after approval. Use Postpone or '
                'Cancel for big changes.',
          ),
          AppSpacing.v16,
        ],
        SettingSwitchTile(
          icon: Icons.volunteer_activism_outlined,
          title: 'Free event',
          subtitle: 'No payment — seats are still limited',
          value: p.isFree,
          color: AppColors.success,
          onChanged: locked ? null : p.setFree,
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.emphasized,
          alignment: Alignment.topCenter,
          child: group == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: SettingSwitchTile(
                    icon: Icons.groups_2_outlined,
                    title: 'Allow ${group.toLowerCase()}',
                    subtitle:
                        'Students of ${group.toLowerCase()} can book'
                        '${p.isFree ? ' too' : ' at their own price'}',
                    value: p.allowOutsiders,
                    onChanged: locked ? null : p.setAllowOutsiders,
                  ),
                ),
        ),
        AppSpacing.v20,
        const FormBlockTitle('Ticket type'),
        _Pair(
          left: ChoiceCard(
            icon: Icons.confirmation_number_outlined,
            title: 'Simple',
            subtitle: 'One General ticket',
            selected: simple,
            onTap: locked ? null : () => p.setMode(TicketMode.simple),
          ),
          right: ChoiceCard(
            icon: Icons.layers_outlined,
            title: 'Tiers',
            subtitle: 'VIP, Front Row, General',
            selected: !simple,
            onTap: locked ? null : () => p.setMode(TicketMode.tiers),
          ),
        ),
        AppSpacing.v20,
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SizeTransition(sizeFactor: a, child: child),
          ),
          child: Column(
            key: ValueKey(simple),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: simple
                ? [_tier(p, EventFormLogic.general, simple: true)]
                : [
                    for (final id in EventFormLogic.tierIds)
                      _tier(p, id, simple: false),
                  ],
          ),
        ),
        CapacitySummary(
          check: p.tierCheck,
          venueCapacity: p.venue?.capacity ?? 0,
        ),
        if (formErr != null) FieldErrorText(formErr),
      ],
    );
  }
}

/// Step 4 — booking mode, refunds and the summary.
class SettingsStep extends StatelessWidget {
  const SettingsStep({super.key, this.onPreview});

  /// Phone: "Preview as student" button (web has it in the bottom bar).
  final VoidCallback? onPreview;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventFormProvider>();
    final locked = p.minorOnly;
    final preview = onPreview;
    return _StepForm(
      step: 3,
      children: [
        const FormBlockTitle('Booking mode'),
        BookingModePicker(
          value: p.bookingMode,
          onChanged: locked
              ? null
              : (m) {
                  HapticFeedback.selectionClick();
                  p.setBookingMode(m);
                },
        ),
        AppSpacing.v12,
        SettingSwitchTile(
          icon: Icons.undo_rounded,
          title: 'Allow refunds',
          subtitle: p.isFree
              ? 'Not needed for free events'
              : 'Ticket holders can ask for a refund before the event',
          value: p.refundAllowed,
          color: AppColors.accent,
          onChanged: locked || p.isFree ? null : p.setRefundAllowed,
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.emphasized,
          alignment: Alignment.topCenter,
          child: p.refundAllowed
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RequiredLabelText('Refunds close'),
                      AppDropdown<int>(
                        items: RefundPolicy.cutoffOptions,
                        itemLabel: (h) =>
                            '${RefundPolicy.window(h)} before the start',
                        value: p.refundCutoff,
                        prefixIcon: Icons.timer_outlined,
                        enabled: !locked,
                        onChanged: (h) {
                          if (h != null) p.setRefundCutoff(h);
                        },
                      ),
                      AppSpacing.v12,
                      AppTextField(
                        label: 'Refund note (optional)',
                        hint:
                            'e.g. Refund is sent to the same account in '
                            '3 working days',
                        initialValue: p.refundNote,
                        locked: locked,
                        maxLength: RefundPolicy.noteMax,
                        showCounter: true,
                        maxLines: 3,
                        minLines: 2,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: p.setRefundNote,
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        AppSpacing.v24,
        const FormBlockTitle('Summary'),
        EventSummaryCard(event: p.compose()),
        if (preview != null) ...[
          AppSpacing.v12,
          AppButton(
            label: 'Preview as student',
            icon: Icons.visibility_outlined,
            variant: AppButtonVariant.outline,
            onPressed: preview,
          ),
        ],
        if (!locked) ...[
          AppSpacing.v16,
          InfoBanner(
            message: p.isResubmit
                ? 'Your changes go back to the admin for review.'
                : 'An admin reviews your event after you submit. You will '
                      'get a notification once it is approved.',
          ),
        ],
      ],
    );
  }
}
