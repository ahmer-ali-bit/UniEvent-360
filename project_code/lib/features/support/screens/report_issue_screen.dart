import 'package:flutter/foundation.dart';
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
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../providers/support_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../../auth/widgets/morph_submit_button.dart';
import '../../profile/logic/account_logic.dart';
import '../../profile/widgets/account_web_kit.dart';
import '../logic/support_logic.dart';

/// M02 — Report an Issue.
///
/// Category + description (+ optional screenshot). It is sent as an
/// "Issue report" message into the user's support chat, so the team sees
/// it in the Support Inbox and the user gets replies in Live Chat — no
/// extra collection, no extra cost. App version + platform are added
/// automatically (helps support reproduce bugs).
///
/// Phone: one form column. Web: Account-center page with a category grid
/// and a details section. ✨ Morphing send button → confetti success.
class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({super.key});

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  IssueCategory _category = IssueCategory.bug;
  XFile? _shot;
  Uint8List? _shotBytes;
  SubmitState _state = SubmitState.idle;
  int _shake = 0;
  bool _sent = false;
  late final Future<String> _version = AccountLogic.loadVersionLabel();

  /// Room left for the auto-added "Version … · Platform" line.
  static const int _maxLength = SupportLogic.maxMessageLength - 80;

  static IconData iconOf(IssueCategory c) => switch (c) {
    IssueCategory.bug => Icons.bug_report_outlined,
    IssueCategory.booking => Icons.confirmation_number_outlined,
    IssueCategory.payment => Icons.payments_outlined,
    IssueCategory.account => Icons.manage_accounts_outlined,
    IssueCategory.event => Icons.event_note_outlined,
    IssueCategory.other => Icons.more_horiz_rounded,
  };

  static String get _platform {
    if (kIsWeb) return 'Web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.android => 'Android',
      TargetPlatform.macOS => 'macOS',
      _ => 'Other',
    };
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _dirty => _text.text.trim().isNotEmpty || _shot != null;

  Future<void> _pickShot() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (!mounted) return;
      setState(() {
        _shot = f;
        _shotBytes = bytes;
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

  Future<void> _submit() async {
    context.unfocus();
    if (!(_form.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      setState(() => _shake++);
      return;
    }
    setState(() => _state = SubmitState.loading);
    final support = context.read<SupportProvider>();
    try {
      final version = await _version;
      final chatId = support.myChatId;
      final chat = chatId == null
          ? null
          : await support.watchChat(chatId).first;
      await support.sendReport(
        chat,
        _category,
        '${SupportLogic.clean(_text.text)}\n\n— $version · $_platform',
        screenshot: _shot,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _state = SubmitState.success);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) setState(() => _sent = true);
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _state = SubmitState.idle);
      context.showToast(authErrorText(e, st), type: ToastType.error);
    }
  }

  Future<bool> _confirmLeave() async {
    if (_sent || !_dirty) return true;
    return AppDialog.destructive(
      context,
      title: 'Discard report?',
      message: 'What you typed will be lost.',
      confirmLabel: 'Discard',
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _sent || !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave() && mounted) nav.pop();
      },
      child: Scaffold(
        appBar: const AppAppBar(title: 'Report an Issue', centerTitle: true),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
              return AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.slow),
                child: _sent
                    ? _Success(key: const ValueKey('done'), wide: wide)
                    : (wide ? _web() : _phone()),
              );
            },
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _categoryChips() => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: [
      for (final c in IssueCategory.values)
        SelectableChip(
          label: c.label,
          icon: iconOf(c),
          selected: _category == c,
          onSelected: (_) => setState(() => _category = c),
        ),
    ],
  );

  Widget _description() => ShakeOnTrigger(
    trigger: _shake,
    child: AppTextField(
      controller: _text,
      label: 'Describe the problem',
      hint:
          'What happened? What did you expect? Steps to repeat it help us '
          'fix it faster.',
      isRequired: true,
      minLines: 5,
      maxLines: 8,
      maxLength: _maxLength,
      showCounter: true,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      validator: (v) => SupportLogic.validateReport(v ?? ''),
      onChanged: (_) => setState(() {}),
    ),
  );

  Widget _screenshot() {
    final p = context.palette;
    final bytes = _shotBytes;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      child: bytes == null
          ? InkWell(
              key: const ValueKey('add'),
              onTap: _pickShot,
              borderRadius: AppRadius.brLg,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  borderRadius: AppRadius.brLg,
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35),
                  ),
                  color: p.primarySoft.withValues(alpha: 0.5),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: AppColors.primary,
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add a screenshot',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Optional · shows us exactly what you see',
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Container(
              key: const ValueKey('shot'),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                borderRadius: AppRadius.brLg,
                border: Border.all(color: p.border),
                color: p.surface,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: AppRadius.brMd,
                    child: Image.memory(
                      bytes,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: Text(
                      'Screenshot attached',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove screenshot',
                    onPressed: () => setState(() {
                      _shot = null;
                      _shotBytes = null;
                    }),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
            ).animate().scale(begin: const Offset(0.95, 0.95)),
    );
  }

  Widget _deviceNote() {
    final p = context.palette;
    return FutureBuilder<String>(
      future: _version,
      builder: (context, snap) => Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: p.textHint),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'We add ${snap.data ?? 'the app version'} · $_platform to help '
              'us fix it. Replies arrive in Live Chat.',
              style: AppTextStyles.caption.copyWith(color: p.textHint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button() => MorphSubmitButton(
    label: 'Send Report',
    icon: Icons.send_rounded,
    state: _state,
    onPressed: _submit,
  );

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone() {
    final p = context.palette;
    var i = 0;
    return Form(
      key: _form,
      child: ListView(
        key: const ValueKey('phone'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.xxxl,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tell us what went wrong — it goes straight to the support '
                    'team.',
                    style: AppTextStyles.body.copyWith(color: p.textSecondary),
                  ).staggered(i++),
                  AppSpacing.v20,
                  Text(
                    "What's it about?",
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ).staggered(i++),
                  AppSpacing.v12,
                  _categoryChips().staggered(i++),
                  AppSpacing.v24,
                  _description().staggered(i++),
                  AppSpacing.v16,
                  _screenshot().staggered(i++),
                  AppSpacing.v16,
                  _deviceNote().staggered(i++),
                  AppSpacing.v24,
                  _button().staggered(i++),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _web() {
    final p = context.palette;
    return Form(
      key: _form,
      child: AccountWebLayout(
        key: const ValueKey('web'),
        current: AccountPage.help,
        title: 'Report an issue',
        description:
            'It goes straight to the support team. You will get replies in '
            'Live Chat.',
        canLeave: _confirmLeave,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AccountSection(
              index: 0,
              title: 'Category',
              description: 'Pick the closest match — it helps us route it.',
              child: LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth >= 520 ? 3 : 2;
                  final w = (c.maxWidth - AppSpacing.md * (cols - 1)) / cols;
                  return Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      for (final cat in IssueCategory.values)
                        SizedBox(
                          width: w,
                          child: _CategoryCard(
                            label: cat.label,
                            icon: iconOf(cat),
                            selected: _category == cat,
                            onTap: () => setState(() => _category = cat),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            AccountSection.divider(context),
            AccountSection(
              index: 1,
              title: 'Details',
              description: 'What happened, and what did you expect?',
              footer: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final tip in const [
                    'Name the event or screen',
                    'List the steps you took',
                    'Add a screenshot if you can',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              tip,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _description(),
                  AppSpacing.v16,
                  _screenshot(),
                  AppSpacing.v16,
                  _deviceNote(),
                ],
              ),
            ),
            AppSpacing.v24,
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(width: 220, child: _button()),
            ),
          ],
        ),
      ),
    );
  }
}

/// WEB category card. ✨ Selected card fills indigo, icon pops.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    return Semantics(
      selected: selected,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: d,
            curve: AppMotion.emphasized,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: selected ? p.primarySoft : p.surface,
              borderRadius: AppRadius.brLg,
              border: Border.all(
                color: selected ? AppColors.primary : p.border,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                AnimatedScale(
                  scale: selected ? 1.15 : 1,
                  duration: d,
                  curve: Curves.easeOutBack,
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected ? AppColors.primary : p.textSecondary,
                  ),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: selected ? AppColors.primary : p.textPrimary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
}

/// After sending: confetti check + "Open Live Chat" / "Done".
class _Success extends StatelessWidget {
  const _Success({super.key, required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SuccessCelebration(
                title: 'Report sent!',
                message:
                    'Thanks for helping us improve. The support team will '
                    'reply in Live Chat.',
              ),
              AppSpacing.v32,
              AppButton(
                label: 'Open Live Chat',
                icon: Icons.forum_rounded,
                onPressed: () => context.pushReplacement(RouteNames.helpChat),
              ),
              AppSpacing.v12,
              AppButton(
                label: 'Done',
                variant: AppButtonVariant.outline,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
    );
    if (!wide) return body;
    return AccountWebLayout(current: AccountPage.help, child: body);
  }
}
