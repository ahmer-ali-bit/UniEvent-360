import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/interest_tags.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../../auth/widgets/morph_submit_button.dart';
import '../logic/profile_logic.dart';
import '../widgets/account_web_kit.dart';
import '../widgets/interest_tile.dart';

/// M02 (moved from M10) — pick interest tags that personalize the Home
/// feed (FR-018). Students & volunteers only.
///
/// * Search box filters the grid.
/// * Grid columns grow with width: 3 on phones … 6 on web.
/// * "N selected" counter rolls; tip banner until 3 are picked.
/// * Save is enabled only when the selection really changed (order does
///   not matter → [ProfileLogic.sameTags]).
/// * Web: Account-center page (see [_InterestsScreenState._web]) — your
///   picks as removable chips + goal bar, then the searchable tile grid.
///   Ctrl/⌘ + S saves.
class InterestsScreen extends StatefulWidget {
  const InterestsScreen({super.key});

  /// Recommended minimum (soft — the user can still save fewer).
  static const recommended = 3;

  @override
  State<InterestsScreen> createState() => _InterestsScreenState();
}

class _InterestsScreenState extends State<InterestsScreen> {
  late final List<String> _original;
  late Set<String> _selected;
  String _query = '';
  SubmitState _submit = SubmitState.idle;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _original = ProfileLogic.normalizeTags(
      context.read<AuthProvider>().user?.interestTags ?? const [],
    );
    _selected = _original.toSet();
  }

  bool get _changed => !ProfileLogic.sameTags(_original, _selected);

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  Future<void> _save() async {
    if (!_changed || _submit != SubmitState.idle) return;
    setState(() => _submit = SubmitState.loading);
    try {
      await context.read<ProfileProvider>().saveInterests(
        ProfileLogic.normalizeTags(_selected),
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _submit = SubmitState.success;
        _saved = true;
      });
      context.showToast('Interests saved', type: ToastType.success);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted && context.canPop()) context.pop();
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _submit = SubmitState.idle);
      context.showToast(authErrorText(e, st), type: ToastType.error);
    }
  }

  Future<void> _confirmDiscard() async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Discard changes?',
      message: 'Your new interest picks have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (ok && mounted) {
      setState(() => _saved = true);
      context.pop();
    }
  }

  /// Web sub-menu guard: unsaved picks → ask before leaving.
  Future<bool> _canLeave() async {
    if (!_changed || _saved || _submit != SubmitState.idle) return true;
    return AppDialog.destructive(
      context,
      title: 'Discard changes?',
      message: 'Your new interest picks have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
  }

  /// Ctrl/⌘ + S on the web.
  void _saveShortcut() {
    if (_changed && !_saved) _save();
  }

  /// ✨ WEB: Account-center page.
  /// "Your picks" (removable chips, goal bar, Save) → "Browse topics"
  /// (search + tile grid that fits the width).
  Widget _web() {
    final p = context.palette;
    final tags = ProfileLogic.filterTags(_query);
    final count = _selected.length;
    final busy = _submit != SubmitState.idle;
    final picked = [
      for (final t in InterestTags.all)
        if (_selected.contains(t.id)) t,
    ];
    const goal = InterestsScreen.recommended;
    final left = goal - count;

    final picks = Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: p.border.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: AppMotion.of(context, AppMotion.normal),
            curve: AppMotion.enter,
            alignment: Alignment.topLeft,
            child: picked.isEmpty
                ? Row(
                    children: [
                      Icon(
                        Icons.touch_app_outlined,
                        size: 20,
                        color: p.textHint,
                      ),
                      AppSpacing.h12,
                      Expanded(
                        child: Text(
                          'Nothing picked yet — tap tiles below to add '
                          'topics.',
                          style: AppTextStyles.body.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  )
                : Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final t in picked)
                        _PickedChip(
                          key: ValueKey(t.id),
                          tag: t,
                          onRemove: busy ? null : () => _toggle(t.id),
                        ),
                    ],
                  ),
          ),
          AppSpacing.v20,
          Divider(height: 1, color: p.border.withValues(alpha: 0.5)),
          AppSpacing.v16,
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 200,
                child: MorphSubmitButton(
                  label: 'Save Interests',
                  icon: Icons.check_rounded,
                  height: 46,
                  state: _submit,
                  onPressed: _changed ? _save : null,
                ),
              ),
              AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.fast),
                child: _changed && !busy
                    ? IntrinsicWidth(
                        child: AppButton(
                          key: const ValueKey('undo'),
                          label: 'Undo changes',
                          variant: AppButtonVariant.text,
                          icon: Icons.undo_rounded,
                          size: AppButtonSize.sm,
                          fullWidth: false,
                          onPressed: () =>
                              setState(() => _selected = _original.toSet()),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('none')),
              ),
            ],
          ),
        ],
      ),
    );

    // ✨ Goal bar: fills toward the recommended 3 picks, turns green.
    final progress = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CountRow(count: count),
        AppSpacing.v8,
        TweenAnimationBuilder<double>(
          tween: Tween(end: (count / goal).clamp(0.0, 1.0)),
          duration: AppMotion.of(context, AppMotion.slow),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 6,
              backgroundColor: p.surfaceVariant,
              color: Color.lerp(AppColors.primary, AppColors.success, v),
            ),
          ),
        ),
        AppSpacing.v8,
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.fast),
          child: Text(
            left > 0
                ? 'Pick $left more for better recommendations.'
                : 'Great — your feed is personalised.',
            key: ValueKey(left > 0),
            style: AppTextStyles.caption.copyWith(
              color: left > 0 ? p.textSecondary : AppColors.success,
            ),
          ),
        ),
      ],
    );

    final browse = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchBar(
          hint: 'Search interests',
          onChanged: (v) => setState(() => _query = v),
        ),
        AppSpacing.v16,
        if (tags.isEmpty)
          EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No match',
            message: 'No interest called "$_query".',
            compact: true,
          )
        else
          LayoutBuilder(
            builder: (context, c) {
              final columns = (c.maxWidth / 110).floor().clamp(3, 6);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: tags.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                ),
                itemBuilder: (context, i) {
                  final tag = tags[i];
                  return InterestTile(
                    key: ValueKey(tag.id),
                    tag: tag,
                    selected: _selected.contains(tag.id),
                    onTap: () => _toggle(tag.id),
                  ).staggered(i);
                },
              );
            },
          ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveShortcut,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            _saveShortcut,
      },
      child: AccountWebLayout(
        current: AccountPage.interests,
        title: 'Interests',
        description:
            'Pick topics you like — your Home feed recommends matching '
            'events first.',
        canLeave: _canLeave,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AccountSection(
              index: 0,
              title: 'Your picks',
              description:
                  'At least $goal give the best results. Order does not '
                  'matter.',
              footer: progress,
              child: picks,
            ),
            AccountSection.divider(context),
            AccountSection(
              index: 1,
              title: 'Browse topics',
              description: 'Search, then tap a tile to add or remove it.',
              child: browse,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tags = ProfileLogic.filterTags(_query);
    final count = _selected.length;
    final busy = _submit != SubmitState.idle;
    // Inside the web frame → always the web layout.
    final wide =
        MediaQuery.sizeOf(context).width >= 900 ||
        WebFrameScope.active(context);

    return PopScope(
      canPop: !_changed || _saved || busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppAppBar(
          title: 'Interest Tags',
          actions: [
            AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.fast),
              child: count > 0 && !busy
                  ? TextButton(
                      key: const ValueKey('clear'),
                      onPressed: () => setState(() => _selected.clear()),
                      child: const Text('Clear all'),
                    )
                  : const SizedBox.shrink(key: ValueKey('none')),
            ),
            AppSpacing.h8,
          ],
        ),
        body: wide
            ? _web()
            : LayoutBuilder(
                builder: (context, c) {
                  final width = c.maxWidth.clamp(0.0, 960.0);
                  final columns = (width / 110).floor().clamp(3, 6);
                  final side = (c.maxWidth - width) / 2 + AppSpacing.page;

                  return CustomScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          side,
                          AppSpacing.sm,
                          side,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'What are you into?',
                                style: AppTextStyles.h2.copyWith(
                                  color: p.textPrimary,
                                ),
                              ).fadeInUp(),
                              AppSpacing.v4,
                              Text(
                                'Pick topics you like — your Home feed will '
                                'recommend matching events first.',
                                style: AppTextStyles.body.copyWith(
                                  color: p.textSecondary,
                                ),
                              ).fadeInUp(
                                delay: const Duration(milliseconds: 60),
                              ),
                              AppSpacing.v16,
                              AppSearchBar(
                                hint: 'Search interests',
                                onChanged: (v) => setState(() => _query = v),
                              ),
                              AppSpacing.v16,
                              _CountRow(count: count),
                              AnimatedSize(
                                duration: AppMotion.of(
                                  context,
                                  AppMotion.normal,
                                ),
                                curve: AppMotion.enter,
                                child: count < InterestsScreen.recommended
                                    ? const Padding(
                                        padding: EdgeInsets.only(
                                          top: AppSpacing.md,
                                        ),
                                        child: InfoBanner(
                                          message:
                                              'Pick at least '
                                              '${InterestsScreen.recommended} for '
                                              'better recommendations.',
                                          icon: Icons.tips_and_updates_outlined,
                                        ),
                                      )
                                    : const SizedBox(width: double.infinity),
                              ),
                              AppSpacing.v16,
                            ],
                          ),
                        ),
                      ),
                      if (tags.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No match',
                            message: 'No interest called "$_query".',
                            compact: true,
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            side,
                            0,
                            side,
                            AppSpacing.xxl,
                          ),
                          sliver: SliverGrid.builder(
                            itemCount: tags.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisSpacing: AppSpacing.md,
                                  crossAxisSpacing: AppSpacing.md,
                                ),
                            itemBuilder: (context, i) {
                              final tag = tags[i];
                              return InterestTile(
                                key: ValueKey(tag.id),
                                tag: tag,
                                selected: _selected.contains(tag.id),
                                onTap: () => _toggle(tag.id),
                              ).staggered(i);
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
        bottomNavigationBar: wide
            ? null
            : SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border(top: BorderSide(color: p.border)),
                  ),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 480,
                        maxHeight: 52,
                      ),
                      child: MorphSubmitButton(
                        label: 'Save Interests',
                        icon: Icons.check_rounded,
                        state: _submit,
                        onPressed: _changed ? _save : null,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// "★ 4 selected" with a rolling number.
class _CountRow extends StatelessWidget {
  const _CountRow({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = count >= InterestsScreen.recommended;
    return Row(
      children: [
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          transitionBuilder: (child, a) =>
              ScaleTransition(scale: a, child: child),
          child: Icon(
            done ? Icons.check_circle_rounded : Icons.auto_awesome_rounded,
            key: ValueKey(done),
            size: 18,
            color: done ? AppColors.success : AppColors.primary,
          ),
        ),
        AppSpacing.h8,
        AnimatedCount(
          value: count,
          suffix: ' selected',
          duration: AppMotion.of(context, AppMotion.normal),
          style: AppTextStyles.bodyMedium.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// ✨ WEB: a picked topic as a chip — pops in, × removes it, hover tint.
class _PickedChip extends StatefulWidget {
  const _PickedChip({super.key, required this.tag, required this.onRemove});
  final InterestTag tag;
  final VoidCallback? onRemove;

  @override
  State<_PickedChip> createState() => _PickedChipState();
}

class _PickedChipState extends State<_PickedChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget chip = MouseRegion(
      cursor: widget.onRemove == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Tooltip(
        message: 'Remove ${widget.tag.label}',
        child: GestureDetector(
          onTap: widget.onRemove,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
            decoration: BoxDecoration(
              color: _hover
                  ? AppColors.error.withValues(alpha: 0.08)
                  : p.primarySoft,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: _hover
                    ? AppColors.error.withValues(alpha: 0.4)
                    : AppColors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.tag.icon, size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Text(
                  widget.tag.label,
                  style: AppTextStyles.caption.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: _hover ? AppColors.error : p.textHint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (AppMotion.reduced(context)) return chip;
    return chip
        .animate()
        .scale(
          begin: const Offset(0.6, 0.6),
          end: const Offset(1, 1),
          duration: 320.ms,
          curve: Curves.easeOutBack,
        )
        .fadeIn(duration: 200.ms);
  }
}
