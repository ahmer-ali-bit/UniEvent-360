import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../../auth/logic/auth_validators.dart';
import '../../auth/widgets/morph_submit_button.dart';
import '../../auth/widgets/pk_phone_field.dart';
import '../logic/profile_logic.dart';
import '../widgets/account_web_kit.dart';
import '../widgets/avatar_cropper.dart';
import '../widgets/avatar_picker.dart';
import 'profile_screen.dart' show RoleChip;

/// M02 — Edit Profile.
///
/// * Editable: photo, full name, phone. Locked: email, roll no, department.
/// * Only CHANGED fields are written (one small Firestore update).
/// * Leaving with unsaved changes asks "Discard changes?".
/// * Web (≥ 900 or inside the web frame): Account-center page (see
///   [_EditProfileScreenState._web]) — photo, personal details with a
///   live preview card on the left, locked university rows, and a
///   floating "unsaved changes" bar. Ctrl/⌘ + S saves.
///
/// ✨ Avatar swap animation, morphing Save button (→ loader → ✓),
/// staggered fields, live preview, sliding save bar.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final UserModel? _original;

  XFile? _newPhoto;
  Uint8List? _newPhotoBytes;
  bool _removePhoto = false;
  SubmitState _submit = SubmitState.idle;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user;
    _original = user;
    _name = TextEditingController(text: user?.name ?? '')
      ..addListener(_refresh);
    _phone = TextEditingController(
      text: ProfileLogic.phoneForField(user?.phone ?? ''),
    )..addListener(_refresh);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  ProfileUpdate? get _update {
    final original = _original;
    if (original == null) return null;
    return ProfileUpdate.diff(
      original,
      nameInput: _name.text,
      phoneInput: _phone.text,
      removePhoto: _removePhoto && _newPhoto == null,
    );
  }

  bool get _dirty {
    final update = _update;
    return update != null && (_newPhoto != null || !update.isEmpty);
  }

  Future<void> _onAvatar(AvatarAction action) async {
    if (action == AvatarAction.remove) {
      setState(() {
        _newPhoto = null;
        _newPhotoBytes = null;
        _removePhoto = true;
      });
      return;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: action == AvatarAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
        preferredCameraDevice: CameraDevice.front,
      );
      if (file == null) return;
      final raw = await file.readAsBytes();
      if (!mounted) return;
      final bytes = await cropAvatar(context, raw);
      if (bytes == null || !mounted) return;
      setState(() {
        _newPhoto = XFile.fromData(
          bytes,
          name: 'avatar.png',
          mimeType: 'image/png',
        );
        _newPhotoBytes = bytes;
        _removePhoto = false;
      });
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

  Future<void> _save() async {
    context.unfocus();
    final update = _update;
    if (update == null) return;
    if (!(_form.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      return;
    }
    if (!_dirty) return;
    setState(() => _submit = SubmitState.loading);
    try {
      await context.read<ProfileProvider>().saveProfile(
        update,
        newPhoto: _newPhoto,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _submit = SubmitState.success;
        _saved = true;
      });
      context.showToast('Profile updated', type: ToastType.success);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted && context.canPop()) context.pop();
    } catch (e, st) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _submit = SubmitState.idle);
      context.showToast(authErrorText(e, st), type: ToastType.error);
    }
  }

  Future<void> _confirmDiscard() async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Discard changes?',
      message: 'Your edits have not been saved yet.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (ok && mounted) {
      setState(() => _saved = true); // lets PopScope through
      context.pop();
    }
  }

  bool get _hasPhoto =>
      _newPhotoBytes != null ||
      (!_removePhoto && (_original?.photoUrl?.isNotEmpty ?? false));

  /// Web "Discard": puts every field back (stays on the page).
  void _resetAll() {
    final original = _original;
    if (original == null) return;
    _name.text = original.name;
    _phone.text = ProfileLogic.phoneForField(original.phone);
    setState(() {
      _newPhoto = null;
      _newPhotoBytes = null;
      _removePhoto = false;
    });
  }

  /// Web sub-menu guard: unsaved edits → ask before leaving.
  Future<bool> _canLeave() async {
    if (!_dirty || _saved || _submit != SubmitState.idle) return true;
    return AppDialog.destructive(
      context,
      title: 'Discard changes?',
      message: 'Your edits have not been saved yet.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
  }

  /// Ctrl/⌘ + S on the web.
  void _saveShortcut() {
    if (_dirty && !_saved && _submit == SubmitState.idle) _save();
  }

  /// ✨ WEB: Account-center page.
  /// Photo panel → personal details (live preview card on the left,
  /// fields on the right) → locked university rows. A save bar slides up
  /// from the bottom as soon as something changed.
  Widget _web({required bool uploading, required UserModel original}) {
    final p = context.palette;
    final student = original.isIubStudent;
    final removed = _removePhoto && _newPhoto == null;
    final photoStatus = uploading
        ? 'Uploading photo…'
        : _newPhotoBytes != null
        ? 'New photo selected'
        : removed
        ? 'Photo will be removed'
        : _hasPhoto
        ? 'Your current photo'
        : 'No photo yet';

    final photo = Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: _panelDecoration(context),
      child: Row(
        children: [
          AvatarPicker(
            name: _name.text.trim().isEmpty ? original.name : _name.text,
            currentUrl: original.photoUrl,
            pickedBytes: _newPhotoBytes,
            removed: removed,
            uploading: uploading,
            size: 84,
            onAction: _onAvatar,
          ),
          const SizedBox(width: AppSpacing.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.fast),
                  child: Text(
                    photoStatus,
                    key: ValueKey(photoStatus),
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'A square picture works best. We resize and compress it '
                  'for you.',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v12,
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    IntrinsicWidth(
                      child: AppButton.outline(
                        label: 'Upload new photo',
                        icon: Icons.upload_rounded,
                        size: AppButtonSize.sm,
                        fullWidth: false,
                        onPressed: uploading
                            ? null
                            : () => _onAvatar(AvatarAction.gallery),
                      ),
                    ),
                    if (_hasPhoto)
                      IntrinsicWidth(
                        child: AppButton(
                          label: 'Remove',
                          variant: AppButtonVariant.text,
                          icon: Icons.delete_outline_rounded,
                          size: AppButtonSize.sm,
                          fullWidth: false,
                          color: AppColors.error,
                          onPressed: uploading
                              ? null
                              : () => _onAvatar(AvatarAction.remove),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final details = Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: _panelDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Full Name',
            controller: _name,
            isRequired: true,
            maxLength: 50,
            prefixIcon: Icons.person_outline_rounded,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            validator: AuthValidators.fullName,
          ),
          AppSpacing.v16,
          Text.rich(
            const TextSpan(
              text: 'Phone Number',
              children: [
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.error),
                ),
              ],
            ),
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          PkPhoneField(
            controller: _phone,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveShortcut(),
          ),
          AppSpacing.v8,
          Text(
            'Organizers use it only for event updates. It is never shown '
            'publicly.',
            style: AppTextStyles.caption.copyWith(color: p.textHint),
          ),
        ],
      ),
    );

    Widget locked(String label, String? value) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: WebInfoRow(label: label, value: value, locked: true),
    );

    final account = WebPanel(
      children: [
        locked('Email', original.email),
        if (student) ...[
          locked('Roll number', original.rollNumber),
          locked('Batch', original.batch ?? 'Not detected'),
          locked('Department', original.departmentName ?? 'Not detected'),
        ],
      ],
    );

    final page = AccountWebLayout(
      current: AccountPage.editProfile,
      title: 'Public profile',
      description: 'How you appear on tickets, attendee lists and chats.',
      canLeave: _canLeave,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AccountSection(
            index: 0,
            title: 'Profile photo',
            description:
                'Shown on your tickets and next to your name across the '
                'app.',
            child: photo,
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 1,
            title: 'Personal details',
            description: 'The preview below updates while you type.',
            footer: _LivePreview(
              original: original,
              name: ProfileLogic.cleanName(_name.text),
              phone: _phone.text,
              photoBytes: _newPhotoBytes,
              removed: removed,
              dirty: _dirty,
            ),
            child: details,
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 2,
            title: 'University account',
            description: student
                ? 'Roll number and department come from your IUB email '
                      'and cannot be changed.'
                : 'Your email is your login and cannot be changed here.',
            child: account,
          ),
          const SizedBox(height: 96), // room for the save bar
        ],
      ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveShortcut,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            _saveShortcut,
      },
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          children: [
            Positioned.fill(child: page),
            Positioned(
              // Centered over the content (not over the sub-menu).
              left: c.maxWidth >= 860 ? AccountWebLayout.navWidth + 1 : 0,
              right: 0,
              bottom: AppSpacing.xxl,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xxl,
                    ),
                    child: _SaveBar(
                      visible: _dirty && !_saved,
                      submit: _submit,
                      onSave: _saveShortcut,
                      onDiscard: _resetAll,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final original = _original;
    if (original == null) {
      return Scaffold(
        appBar: const AppAppBar(title: 'Profile unavailable'),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: EmptyState(
                icon: Icons.person_off_outlined,
                title: 'Profile unavailable',
                message: 'Please sign in again before editing your profile.',
                actionLabel: 'Go to sign in',
                onAction: () => context.go(RouteNames.login),
              ),
            ),
          ),
        ),
      );
    }

    final uploading = context.select<ProfileProvider, bool>(
      (p) => p.step == ProfileSaveStep.uploadingPhoto,
    );
    final busy = _submit != SubmitState.idle;

    return PopScope(
      canPop: !_dirty || _saved || busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppAppBar(
          title: 'Edit Profile',
          actions: [
            AnimatedOpacity(
              duration: AppMotion.of(context, AppMotion.fast),
              opacity: _dirty && !busy ? 1 : 0.4,
              child: TextButton(
                onPressed: _dirty && !busy ? _save : null,
                child: const Text('Save'),
              ),
            ),
            AppSpacing.h8,
          ],
        ),
        body: SafeArea(
          top: false,
          child: Form(
            key: _form,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: LayoutBuilder(
              builder: (context, c) {
                // Inside the web frame → always the web layout.
                if (c.maxWidth >= 900 || WebFrameScope.active(context)) {
                  return _web(uploading: uploading, original: original);
                }
                final form = _FormBody(
                  original: original,
                  name: _name,
                  phone: _phone,
                  newPhotoBytes: _newPhotoBytes,
                  removePhoto: _removePhoto && _newPhoto == null,
                  uploading: uploading,
                  onAvatar: _onAvatar,
                  onSubmit: _save,
                  submit: _submit,
                  canSave: _dirty,
                );
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.lg,
                    AppSpacing.page,
                    AppSpacing.xxxl,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: form,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FormBody extends StatelessWidget {
  const _FormBody({
    required this.original,
    required this.name,
    required this.phone,
    required this.newPhotoBytes,
    required this.removePhoto,
    required this.uploading,
    required this.onAvatar,
    required this.onSubmit,
    required this.submit,
    required this.canSave,
  });

  final UserModel original;
  final TextEditingController name;
  final TextEditingController phone;
  final Uint8List? newPhotoBytes;
  final bool removePhoto;
  final bool uploading;
  final ValueChanged<AvatarAction> onAvatar;
  final VoidCallback onSubmit;
  final SubmitState submit;
  final bool canSave;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final student = original.isIubStudent;
    var i = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: AvatarPicker(
            name: name.text.trim().isEmpty ? original.name : name.text,
            currentUrl: original.photoUrl,
            pickedBytes: newPhotoBytes,
            removed: removePhoto,
            uploading: uploading,
            onAction: onAvatar,
          ),
        ).animate().scale(
          begin: const Offset(0.85, 0.85),
          end: const Offset(1, 1),
          duration: 500.ms,
          curve: Curves.easeOutBack,
        ),
        AppSpacing.v8,
        Center(
          child: Text(
            uploading ? 'Uploading photo…' : 'Tap the photo to change it',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
        AppSpacing.v24,
        _Group(title: 'Personal details').staggered(i++),
        AppSpacing.v12,
        AppTextField(
          label: 'Full Name',
          controller: name,
          isRequired: true,
          maxLength: 50,
          prefixIcon: Icons.person_outline_rounded,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          validator: AuthValidators.fullName,
        ).staggered(i++),
        AppSpacing.v16,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              const TextSpan(
                text: 'Phone Number',
                children: [
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: AppColors.error),
                  ),
                ],
              ),
              style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            ),
            AppSpacing.v8,
            PkPhoneField(
              controller: phone,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit(),
            ),
          ],
        ).staggered(i++),
        AppSpacing.v24,
        _Group(title: 'University account', trailing: 'Locked').staggered(i++),
        AppSpacing.v12,
        AppTextField(
          label: 'Email',
          initialValue: original.email,
          locked: true,
          prefixIcon: Icons.mail_outline_rounded,
        ).staggered(i++),
        if (student) ...[
          AppSpacing.v16,
          AppTextField(
            label: 'Roll Number',
            initialValue: original.rollNumber,
            locked: true,
            prefixIcon: Icons.badge_outlined,
          ).staggered(i++),
          AppSpacing.v16,
          AppTextField(
            label: 'Batch',
            initialValue: original.batch ?? 'Not detected',
            locked: true,
            prefixIcon: Icons.event_outlined,
          ).staggered(i++),
          AppSpacing.v16,
          AppTextField(
            label: 'Department',
            initialValue: original.departmentName ?? 'Not detected',
            locked: true,
            prefixIcon: Icons.account_balance_outlined,
          ).staggered(i++),
        ],
        AppSpacing.v12,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 16, color: p.textHint),
            AppSpacing.h8,
            Expanded(
              child: Text(
                student
                    ? 'Roll number and department come from your IUB email '
                          'and cannot be changed.'
                    : 'Your email is your login and cannot be changed here.',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ),
          ],
        ).staggered(i++),
        AppSpacing.v32,
        MorphSubmitButton(
          label: 'Save Changes',
          icon: Icons.check_rounded,
          state: submit,
          onPressed: canSave ? onSubmit : null,
        ).staggered(i++),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: AppTextStyles.micro.copyWith(
              color: p.textHint,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ),
        if (trailing != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 13, color: p.textHint),
              const SizedBox(width: 4),
              Text(
                trailing!,
                style: AppTextStyles.micro.copyWith(color: p.textHint),
              ),
            ],
          ),
      ],
    );
  }
}

/// Web panel look (same as the other account pages).
BoxDecoration _panelDecoration(BuildContext context) {
  final p = context.palette;
  return BoxDecoration(
    color: p.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    border: Border.all(color: p.border.withValues(alpha: 0.7)),
  );
}

/// ✨ WEB: "You have unsaved changes" bar (Shopify / GitHub style).
/// Slides up from the bottom with a small bounce when something changed,
/// slides away after saving or discarding.
class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.visible,
    required this.submit,
    required this.onSave,
    required this.onDiscard,
  });

  final bool visible;
  final SubmitState submit;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final busy = submit != SubmitState.idle;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        duration: AppMotion.of(context, AppMotion.slow),
        curve: visible ? Curves.easeOutBack : Curves.easeInCubic,
        offset: visible ? Offset.zero : const Offset(0, 2.5),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: context.isDark
                ? const Color(0xFF312E81)
                : const Color(0xFF1E1B4B),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(
                Icons.edit_note_rounded,
                color: Colors.white70,
                size: 22,
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'You have unsaved changes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Ctrl / ⌘ + S also saves',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.micro.copyWith(
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: busy ? null : onDiscard,
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                child: const Text('Discard'),
              ),
              AppSpacing.h8,
              SizedBox(
                width: 196,
                child: MorphSubmitButton(
                  label: 'Save changes',
                  icon: Icons.check_rounded,
                  height: 44,
                  state: submit,
                  onPressed: onSave,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ✨ Web only: how your profile card will look — updates while typing.
/// Sits under the "Personal details" description (≈ 232 px wide).
class _LivePreview extends StatelessWidget {
  const _LivePreview({
    required this.original,
    required this.name,
    required this.phone,
    required this.photoBytes,
    required this.removed,
    required this.dirty,
  });

  final UserModel original;
  final String name;
  final String phone;
  final Uint8List? photoBytes;
  final bool removed;
  final bool dirty;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shownName = name.isEmpty ? original.name : name;
    final digits = AuthValidators.mobileDigits(phone);

    final Widget avatar = photoBytes != null
        ? ClipOval(
            child: Image.memory(
              photoBytes!,
              width: 72,
              height: 72,
              fit: BoxFit.cover,
            ),
          )
        : AppAvatar(
            name: shownName,
            imageUrl: removed ? null : original.photoUrl,
            size: 72,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'LIVE PREVIEW',
              style: AppTextStyles.micro.copyWith(
                color: p.textHint,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const Spacer(),
            AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.normal),
              child: dirty
                  ? Container(
                      key: const ValueKey('dirty'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Unsaved',
                        style: AppTextStyles.micro.copyWith(
                          color: AppColors.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('clean')),
            ),
          ],
        ),
        AppSpacing.v12,
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: p.border.withValues(alpha: 0.7)),
            boxShadow: AppShadows.card(Theme.of(context).brightness),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 106,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Container(
                      height: 60,
                      decoration: const BoxDecoration(
                        gradient: AppColors.primaryGradient,
                      ),
                    ),
                    Positioned(
                      top: 24,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.surface,
                        ),
                        child: AnimatedSwitcher(
                          duration: AppMotion.of(context, AppMotion.normal),
                          child: KeyedSubtree(
                            key: ValueKey('${photoBytes?.length}-$removed'),
                            child: avatar,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                child: Column(
                  children: [
                    Text(
                      shownName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      original.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    AppSpacing.v12,
                    RoleChip(role: original.role),
                    AppSpacing.v16,
                    _PreviewRow(
                      icon: Icons.phone_outlined,
                      text: digits.isEmpty ? '—' : '+92 $digits',
                    ),
                    if (original.isIubStudent) ...[
                      AppSpacing.v8,
                      _PreviewRow(
                        icon: Icons.badge_outlined,
                        text: original.rollNumber ?? '',
                      ),
                      if (original.batch case final b?) ...[
                        AppSpacing.v8,
                        _PreviewRow(icon: Icons.event_outlined, text: b),
                      ],
                      AppSpacing.v8,
                      _PreviewRow(
                        icon: Icons.account_balance_outlined,
                        text: original.departmentName ?? 'Not detected',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ).fadeInUp(delay: 150.ms);
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 18, color: p.textHint),
        AppSpacing.h12,
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body.copyWith(color: p.textPrimary),
          ),
        ),
      ],
    );
  }
}
