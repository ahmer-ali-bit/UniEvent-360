import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/venue_model.dart';
import '../../../data/repositories/venue_repository.dart';
import '../../../data/services/cloudinary_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/map_picker_provider.dart';
import '../../../providers/venue_form_provider.dart';
import '../logic/venue_logic.dart';
import '../widgets/venue_form_widgets.dart';
import '../widgets/venue_widgets.dart';

/// M27 — Add Venue (`/a/venue/new`) / Edit Venue (`/a/venue/:id/edit`).
/// Opened from the list with the venue as `extra`; by URL it loads it.
/// Pops the saved [VenueModel].
class VenueFormScreen extends StatefulWidget {
  const VenueFormScreen({super.key, this.venueId, this.initial});

  final String? venueId;
  final VenueModel? initial;

  @override
  State<VenueFormScreen> createState() => _VenueFormScreenState();
}

class _VenueFormScreenState extends State<VenueFormScreen> {
  Future<VenueModel?>? _load;

  @override
  void initState() {
    super.initState();
    final id = widget.venueId;
    if (widget.initial == null && id != null) {
      _load = context.read<VenueRepository>().fetch(id);
    }
  }

  Widget _form(VenueModel? venue) => ChangeNotifierProvider(
    create: (c) => VenueFormProvider(
      auth: c.read<AuthProvider>(),
      repository: c.read<VenueRepository>(),
      cloudinary: c.read<CloudinaryService>(),
      initial: venue,
    ),
    child: const _VenueFormView(),
  );

  @override
  Widget build(BuildContext context) {
    final load = _load;
    if (load == null) return _form(widget.initial);
    return FutureBuilder<VenueModel?>(
      future: load,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Scaffold(
            appBar: AppAppBar(title: 'Edit Venue'),
            body: Padding(
              padding: AppSpacing.pageAll,
              child: ShimmerList(itemCount: 5, shrinkWrap: true),
            ),
          );
        }
        final venue = s.data;
        if (s.hasError || venue == null) {
          return Scaffold(
            appBar: const AppAppBar(title: 'Edit Venue'),
            body: Center(
              child: EmptyState(
                icon: Icons.location_off_outlined,
                title: 'Venue not found',
                message: s.error is AppException
                    ? (s.error! as AppException).message
                    : 'It may have been removed or the link is wrong.',
                actionLabel: 'Back to venues',
                onAction: () => context.go(RouteNames.adminVenues),
              ),
            ),
          );
        }
        return _form(venue);
      },
    );
  }
}

class _VenueFormView extends StatefulWidget {
  const _VenueFormView();

  @override
  State<_VenueFormView> createState() => _VenueFormViewState();
}

class _VenueFormViewState extends State<_VenueFormView> {
  final _formKey = GlobalKey<FormState>();
  late final VenueModel? _initial;
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _capacity;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  bool _tried = false;
  bool _saved = false;

  VenueFormProvider get _f => context.read<VenueFormProvider>();

  @override
  void initState() {
    super.initState();
    final i = _initial = context.read<VenueFormProvider>().initial;
    final phone = i?.phone ?? '';
    _name = TextEditingController(text: i?.name ?? '');
    _description = TextEditingController(text: i?.description ?? '');
    _capacity = TextEditingController(
      text: i == null || i.capacity <= 0 ? '' : '${i.capacity}',
    );
    _address = TextEditingController(text: i?.address ?? '');
    _phone = TextEditingController(
      text: phone.startsWith('+92') ? '0${phone.substring(3)}' : phone,
    );
    for (final c in _controllers) {
      c.addListener(_onText);
    }
  }

  List<TextEditingController> get _controllers => [
    _name,
    _description,
    _capacity,
    _address,
    _phone,
  ];

  void _onText() => setState(() {});

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _textChanged {
    final i = _initial;
    final phone = i?.phone ?? '';
    return _name.text != (i?.name ?? '') ||
        _description.text != (i?.description ?? '') ||
        _capacity.text !=
            (i == null || i.capacity <= 0 ? '' : '${i.capacity}') ||
        _address.text != (i?.address ?? '') ||
        _phone.text !=
            (phone.startsWith('+92') ? '0${phone.substring(3)}' : phone);
  }

  bool _dirty(VenueFormProvider f) => _textChanged || f.changed;

  VenueText get _text => (
    name: _name.text,
    description: _description.text,
    capacity: _capacity.text,
    address: _address.text,
    phone: _phone.text,
  );

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _pickPhotos() async {
    final f = _f;
    final room = AppConstants.maxVenuePhotos - f.photos.length;
    if (room <= 0) return;
    try {
      final picker = ImagePicker();
      final List<XFile> files;
      if (room == 1) {
        final one = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          imageQuality: 85,
        );
        files = [?one];
      } else {
        files = await picker.pickMultiImage(
          maxWidth: 1600,
          imageQuality: 85,
          limit: room,
        );
      }
      if (files.isEmpty || !mounted) return;
      final dropped = f.addPhotos(files);
      if (dropped > 0) {
        context.showToast(
          'Only ${AppConstants.maxVenuePhotos} photos allowed — '
          '$dropped skipped',
          type: ToastType.warning,
        );
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      context.showToast(
        e.code.contains('denied')
            ? 'Please allow photo access in Settings.'
            : 'Could not open the photo picker.',
        type: ToastType.error,
      );
    }
  }

  Future<void> _pickLocation() async {
    final f = _f;
    final loc = f.location;
    context.unfocus();
    final picked = await context.push<PickedLocation>(
      RouteNames.mapPicker,
      extra: loc == null
          ? null
          : PickedLocation(point: loc, address: _address.text.trim()),
    );
    if (picked == null || !mounted) return;
    f.setLocation(picked.point);
    final address = picked.address.characters.take(VenueLogic.addressMax);
    if (address.isNotEmpty) _address.text = address.toString();
    HapticFeedback.lightImpact();
  }

  Future<bool> _confirmHide(VenueFormProvider f) async {
    List<EventModel> events = const [];
    try {
      events = await f.holdingEvents();
    } on AppException {
      events = const [];
    }
    if (!mounted) return false;
    final maintenance = f.active && f.maintenance;
    return showVenueHideDialog(
      context,
      title: maintenance ? 'Put under maintenance?' : 'Deactivate venue?',
      message: maintenance
          ? 'Organizers will not be able to pick this venue for new events '
                'until maintenance is turned off.'
          : 'This venue will be hidden from new events. You can activate it '
                'again any time.',
      confirmLabel: maintenance ? 'Save anyway' : 'Deactivate',
      events: events,
    );
  }

  Future<void> _save() async {
    final f = _f;
    if (f.busy) return;
    context.unfocus();
    setState(() => _tried = true);
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid || f.location == null) {
      HapticFeedback.mediumImpact();
      context.showToast(
        valid
            ? 'Pick the venue location on the map.'
            : 'Please fix the highlighted fields.',
        type: ToastType.error,
      );
      return;
    }
    if (f.losesBooking && !await _confirmHide(f)) return;
    try {
      final venue = await f.save(_text);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _saved = true);
      context.showToast(
        f.isEdit ? 'Changes saved' : '${venue.name} added',
        type: ToastType.success,
      );
      context.pop(venue);
    } on AppException catch (e) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _confirmDiscard() async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Discard changes?',
      message: 'Your venue details have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (ok && mounted) {
      setState(() => _saved = true); // lets PopScope through
      context.pop();
    }
  }

  // ───────────────────────── Sections ─────────────────────────

  Widget _basic(VenueFormProvider f, {bool card = false}) => VenueFormSection(
    title: 'Basic info',
    card: card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormPair(
          left: AppTextField(
            controller: _name,
            label: 'Venue Name',
            isRequired: true,
            hint: 'Enter venue name',
            maxLength: VenueLogic.nameMax,
            showCounter: false,
            textCapitalization: TextCapitalization.words,
            validator: VenueLogic.nameError,
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const RequiredLabel('Campus'),
              AppDropdown<String>(
                items: VenueCatalog.campuses,
                itemLabel: (c) => c,
                value: f.campus,
                hint: 'Select campus',
                onChanged: f.setCampus,
                validator: (v) => v == null ? 'Select a campus' : null,
              ),
            ],
          ),
        ),
        AppSpacing.v16,
        AppTextField(
          controller: _description,
          label: 'Short description',
          hint: 'Describe the venue…',
          maxLines: 3,
          minLines: 3,
          maxLength: VenueLogic.descriptionMax,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    ),
  );

  Widget _capacityType(VenueFormProvider f, {bool card = false}) =>
      VenueFormSection(
        title: 'Capacity & type',
        card: card,
        child: FormPair(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const RequiredLabel('Capacity (number)'),
              CapacityField(controller: _capacity),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const RequiredLabel('Venue type'),
              AppDropdown<String>(
                items: VenueCatalog.types,
                itemLabel: (t) => t,
                value: f.type,
                hint: 'Select type',
                onChanged: f.setType,
                validator: (v) => v == null ? 'Select a type' : null,
              ),
            ],
          ),
        ),
      );

  Widget _facilities(VenueFormProvider f, {bool card = false}) =>
      VenueFormSection(
        title: 'Facilities',
        card: card,
        child: FacilityPicker(
          selected: f.facilities,
          onToggle: (x) {
            HapticFeedback.selectionClick();
            f.toggleFacility(x);
          },
        ),
      );

  Widget _media(VenueFormProvider f, {bool card = false}) => VenueFormSection(
    title: 'Media',
    note: '(Max ${AppConstants.maxVenuePhotos} images)',
    card: card,
    child: VenuePhotoSlots(
      photos: f.photos,
      uploading: f.step == VenueSaveStep.uploading,
      onAdd: f.canAddPhoto && !f.busy ? _pickPhotos : null,
      onRemove: f.removePhoto,
      onMakeCover: f.makeCover,
    ),
  );

  Widget _location(VenueFormProvider f, {bool card = false}) =>
      VenueFormSection(
        title: 'Location',
        card: card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VenueLocationPicker(
              location: f.location,
              onPick: _pickLocation,
              error: _tried && f.location == null,
              mapHeight: card ? 200 : 120,
              stacked: card,
            ),
            AppSpacing.v16,
            AppTextField(
              controller: _address,
              label: 'Address (auto-filled)',
              hint: 'Pick on the map, then edit if needed',
              maxLength: VenueLogic.addressMax,
              showCounter: false,
              maxLines: 2,
              minLines: 1,
              prefixIcon: Icons.place_outlined,
            ),
            AppSpacing.v16,
            AppTextField(
              controller: _phone,
              label: 'Contact phone (optional)',
              hint: '03XXXXXXXXX',
              keyboardType: TextInputType.phone,
              prefixIcon: Icons.call_outlined,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                LengthLimitingTextInputFormatter(13),
              ],
              validator: Validators.optionalPhone,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
      );

  Widget _status(VenueFormProvider f, {bool card = false}) => VenueFormSection(
    title: 'Status',
    card: card,
    divider: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VenueStatusToggles(
          active: f.active,
          maintenance: f.maintenance,
          onActive: f.setActive,
          onMaintenance: f.setMaintenance,
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.emphasized,
          child: f.active && !f.maintenance
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: InfoBanner(
                    type: BannerType.warning,
                    message: f.active
                        ? 'Under maintenance — hidden from new events.'
                        : 'Inactive — hidden from new events.',
                  ),
                ),
        ),
      ],
    ),
  );

  Widget _saveButton(VenueFormProvider f) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      VenueSaveProgress(step: f.step, done: f.uploadDone, total: f.uploadTotal),
      AppButton(
        label: f.isEdit ? 'Save Changes' : 'Save',
        isLoading: f.busy,
        onPressed: f.busy ? null : _save,
      ),
    ],
  );

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phoneLayout(VenueFormProvider f) {
    var i = 0;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _basic(f).staggered(i++),
              _capacityType(f).staggered(i++),
              _facilities(f).staggered(i++),
              _media(f).staggered(i++),
              _location(f).staggered(i++),
              _status(f).staggered(i++),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: _saveButton(f),
              ).staggered(i++),
            ],
          ),
        ),
      ),
    );
  }

  Widget _webLayout(VenueFormProvider f) {
    final p = context.palette;
    var i = 0;
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _basic(f, card: true).staggered(i++),
        AppSpacing.v16,
        _capacityType(f, card: true).staggered(i++),
        AppSpacing.v16,
        _facilities(f, card: true).staggered(i++),
        AppSpacing.v16,
        _media(f, card: true).staggered(i++),
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _location(f, card: true).staggered(i++),
        AppSpacing.v16,
        _status(f, card: true).staggered(i++),
        AppSpacing.v16,
        _saveButton(f).staggered(i++),
        AppSpacing.v8,
        Text(
          'Ctrl / ⌘ + S saves · Esc goes back',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: LayoutBuilder(
              builder: (context, c) => c.maxWidth < 760
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [left, AppSpacing.v16, right],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: left),
                        AppSpacing.h24,
                        Expanded(flex: 2, child: right),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<VenueFormProvider>();
    final dirty = _dirty(f);
    return PopScope(
      canPop: !f.busy && (!dirty || _saved),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !f.busy) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppAppBar(
          title: f.isEdit ? 'Edit Venue' : 'Add Venue',
          actions: [
            TextButton(
              onPressed: f.busy ? null : _save,
              child: Text(
                'Save',
                style: AppTextStyles.button.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            AppSpacing.h8,
          ],
        ),
        body: SafeArea(
          top: false,
          child: Form(
            key: _formKey,
            child: LayoutBuilder(
              builder: (context, c) =>
                  c.maxWidth >= 900 || WebFrameScope.active(context)
                  ? _webLayout(f)
                  : _phoneLayout(f),
            ),
          ),
        ),
      ),
    );
  }
}
