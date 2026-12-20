import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/drafts_provider.dart';
import '../widgets/dashboard_widgets.dart';

/// M18 — My Drafts (`/o/drafts`): resume or delete unfinished events.
class DraftsScreen extends StatelessWidget {
  const DraftsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => DraftsProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<EventRepository>(),
      )..load(),
      child: const _DraftsView(),
    );
  }
}

class _DraftsView extends StatelessWidget {
  const _DraftsView();

  void _create(BuildContext context) => context.go(RouteNames.organizerCreate);

  void _resume(BuildContext context, EventModel d) =>
      context.push(RouteNames.organizerEditEvent(d.id), extra: d);

  Future<void> _delete(
    BuildContext context,
    DraftsProvider p,
    EventModel d,
  ) async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Delete draft?',
      message:
          '“${d.title.trim().isEmpty ? 'Untitled event' : d.title}” will be '
          'deleted for good.',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await p.delete(d);
      HapticFeedback.lightImpact();
      if (context.mounted) {
        context.showToast('Draft deleted', type: ToastType.success);
      }
    } on AppException catch (e) {
      if (context.mounted) {
        context.showToast(e.message, type: ToastType.error);
      }
    }
  }

  Widget _empty(BuildContext context) {
    final p = context.palette;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  size: 64,
                  color: AppColors.primary,
                ),
              ).fadeInUp(),
              AppSpacing.v24,
              Text(
                'No saved drafts',
                style: AppTextStyles.h3.copyWith(color: p.textPrimary),
              ).staggered(1),
              AppSpacing.v8,
              Text(
                "You don't have any saved drafts yet.\nStart creating your "
                'next amazing event!',
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ).staggered(2),
              AppSpacing.v24,
              IntrinsicWidth(
                child: AppButton(
                  label: 'Create New Event',
                  icon: Icons.add_rounded,
                  fullWidth: false,
                  onPressed: () => _create(context),
                ),
              ).staggered(3),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, DraftsProvider p, bool wide) {
    if (!p.isAvailable) {
      return const Center(
        child: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Not available in demo mode',
          message: 'Sign in with a real organizer account to see drafts.',
        ),
      );
    }
    if (!p.loaded) {
      return const ShimmerList(itemCount: 3);
    }
    final err = p.error;
    if (err != null && p.items.isEmpty) {
      return Center(
        child: ErrorState(message: err.message, onRetry: p.load),
      );
    }
    if (p.items.isEmpty) return _empty(context);
    final pal = context.palette;
    final pad = wide ? AppSpacing.xxl : AppSpacing.page;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 400) p.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: p.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, AppSpacing.md, pad, AppSpacing.xxl),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Saved Drafts (${p.items.length}${p.hasMore ? '+' : ''})',
                    style: AppTextStyles.title.copyWith(color: pal.textPrimary),
                  ),
                ),
                if (wide)
                  IntrinsicWidth(
                    child: AppButton(
                      label: 'Create New Event',
                      icon: Icons.add_rounded,
                      size: AppButtonSize.md,
                      fullWidth: false,
                      onPressed: () => _create(context),
                    ),
                  ),
              ],
            ),
            AppSpacing.v12,
            LayoutBuilder(
              builder: (context, c) {
                final cols = wide ? (c.maxWidth / 420).floor().clamp(1, 3) : 1;
                const gap = AppSpacing.md;
                final w = (c.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < p.items.length; i++)
                      SizedBox(
                        key: ValueKey(p.items[i].id),
                        width: w,
                        child: DraftCard(
                          draft: p.items[i],
                          deleting: p.isDeleting(p.items[i].id),
                          onResume: () => _resume(context, p.items[i]),
                          onDelete: () => _delete(context, p, p.items[i]),
                        ).staggered(i),
                      ),
                  ],
                );
              },
            ),
            if (p.loadingMore)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(
                  child: SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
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
    final p = context.watch<DraftsProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final body = AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          child: KeyedSubtree(
            key: ValueKey('${p.loaded}-${p.items.isEmpty}'),
            child: _body(context, p, wide),
          ),
        );
        // Web: the page bar has the title.
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide
                ? body
                : Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.md,
                          AppSpacing.page,
                          0,
                        ),
                        child: CleanHeader(main: 'My', soft: 'Drafts'),
                      ),
                      Expanded(child: body),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
