import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/app_settings.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_editor_provider.dart';
import '../../../providers/settings_provider.dart';
import '../logic/settings_logic.dart';
import '../widgets/settings_widgets.dart';

/// M32 — System Settings (Super Admin "Settings" tab, Admin system link):
/// payment mode, platform controls, limits and alerts. Every save shows
/// the changes, needs a reason and is written to the audit log.
class SystemSettingsScreen extends StatelessWidget {
  const SystemSettingsScreen({super.key, this.isTab = false});

  final bool isTab;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => SettingsEditorProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<SettingsRepository>(),
        settings: c.read<SettingsProvider>(),
      ),
      child: _SettingsView(isTab: isTab),
    );
  }
}

class _SettingsView extends StatefulWidget {
  const _SettingsView({required this.isTab});

  final bool isTab;

  @override
  State<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<_SettingsView> {
  static const _maxWidth = 1080.0;

  late final SettingsEditorProvider _p = context.read<SettingsEditorProvider>();
  late final Map<SettingField, TextEditingController> _ctrl = {
    for (final f in SettingField.values)
      f: TextEditingController(text: _p.textOf(f)),
  };
  late int _version = _p.version;

  @override
  void initState() {
    super.initState();
    _p.addListener(_sync);
  }

  /// Discard / remote save → the fields show the new values.
  void _sync() {
    if (_p.version == _version) return;
    _version = _p.version;
    for (final MapEntry(key: f, value: c) in _ctrl.entries) {
      final t = _p.textOf(f);
      if (c.text != t) c.text = t;
    }
  }

  @override
  void dispose() {
    _p.removeListener(_sync);
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      final role = context.read<AuthProvider>().user?.role;
      context.go(RouteNames.homeFor(role ?? UserRole.superAdmin));
    }
  }

  Future<void> _mode(PaymentMode to) async {
    if (to == _p.base.paymentMode) return _p.setMode(to);
    final reason = await ModeSwitchDialog.show(context, to);
    if (reason == null || !mounted) return;
    _p.setMode(to, reason: reason);
  }

  Future<void> _maintenance(bool on) async {
    if (on && !_p.base.maintenanceMode) {
      final ok = await AppDialog.confirm(
        context,
        title: 'Turn on maintenance?',
        message:
            'After you save, everyone except Admins and Super Admins will '
            'see the maintenance screen and cannot use the app.',
        confirmLabel: 'Turn on',
        icon: Icons.construction_rounded,
        color: AppColors.warning,
      );
      if (!ok || !mounted) return;
    }
    _p.setMaintenance(on);
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final reason = await ReviewChangesDialog.show(
      context,
      _p.changes,
      reason: _p.reason,
    );
    if (reason == null || !mounted) return;
    try {
      await _p.save(reason);
      if (!mounted) return;
      context.showToast('Settings saved', type: ToastType.success);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _discard() async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Discard changes?',
      message: 'Your unsaved changes will be lost.',
      confirmLabel: 'Discard',
      icon: Icons.undo_rounded,
      color: AppColors.error,
    );
    if (ok && mounted) _p.discard();
  }

  void _onBack() => _p.dirty ? _leave(false) : _back();

  Future<void> _leave(bool didPop) async {
    if (didPop) return;
    final ok = await AppDialog.confirm(
      context,
      title: 'Leave without saving?',
      message: 'Your unsaved changes will be lost.',
      confirmLabel: 'Leave',
      icon: Icons.logout_rounded,
      color: AppColors.error,
    );
    if (!ok || !mounted) return;
    _p.discard();
    // Pop after the rebuild, when PopScope allows it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _back();
    });
  }

  // ───────────────────────── Sections ─────────────────────────

  Widget _payment(SettingsEditorProvider p, bool wide) {
    final pal = context.palette;
    final saved = p.base.paymentMode;
    final current = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Current Mode',
          style: AppTextStyles.body.copyWith(color: pal.textSecondary),
        ),
        AppSpacing.v12,
        ModePill(mode: saved),
        AppSpacing.v12,
        Text(
          saved == PaymentMode.live
              ? 'Live takes real money. Organizers verify every payment.'
              : 'Sandbox is for testing. All transactions are marked as test.',
          style: AppTextStyles.caption.copyWith(
            color: pal.textSecondary,
            height: 1.5,
          ),
        ),
      ],
    );
    final change = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Switch Payment Mode',
          style: AppTextStyles.title.copyWith(color: pal.textPrimary),
        ),
        AppSpacing.v12,
        ModeSwitch(
          value: p.draft.paymentMode,
          onChanged: p.saving ? null : _mode,
        ),
        AppSpacing.v12,
        ModeStatus(saved: saved, draft: p.draft.paymentMode),
      ],
    );
    return SettingsSection(
      title: 'Payment mode',
      critical: true,
      child: wide
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 300, child: current),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xxl,
                    ),
                    child: VerticalDivider(width: 1, color: pal.border),
                  ),
                  Expanded(child: change),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [current, AppSpacing.v20, change],
            ),
    );
  }

  Widget _platform(SettingsEditorProvider p) => SettingsSection(
    title: 'Platform controls',
    child: SettingsGrid(
      columns: 2,
      children: [
        SettingToggle(
          title: 'Registration Open',
          description:
              'IUB students can create new accounts. Turn off to stop '
              'sign-ups (existing users still sign in).',
          value: p.draft.registrationOpen,
          onChanged: p.saving ? null : p.setRegistration,
        ),
        SettingToggle(
          title: 'Maintenance Mode',
          description:
              'Platform will be in maintenance. Users see the maintenance '
              'page; Admins and Super Admins keep access.',
          value: p.draft.maintenanceMode,
          onChanged: p.saving ? null : _maintenance,
        ),
      ],
    ),
  );

  Widget _limits(SettingsEditorProvider p) => SettingsSection(
    title: 'Limits',
    child: SettingsGrid(
      children: [
        for (final f in SettingField.values)
          SettingNumberField(
            key: ValueKey(f),
            field: f,
            controller: _ctrl[f]!,
            enabled: !p.saving,
            onChanged: (v) => p.setNumber(f, v),
          ),
      ],
    ),
  );

  Widget _alerts(SettingsEditorProvider p) => SettingsSection(
    title: 'Notifications',
    child: SettingToggle(
      title: 'Critical alerts to Super Admins',
      description:
          'Instant in-app alert to every Super Admin when an organizer asks '
          'to cancel an event or a bulk refund has failures.',
      value: p.draft.criticalAlerts,
      onChanged: p.saving ? null : p.setCriticalAlerts,
    ),
  );

  Widget _reports() {
    final pal = context.palette;
    return SettingsSection(
      title: 'Reports',
      child: Semantics(
        button: true,
        label: 'Export Reports',
        child: AppPressable(
          onTap: () => context.push(RouteNames.systemReportsExport),
          scale: 0.99,
          borderRadius: AppRadius.brMd,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  borderRadius: AppRadius.brMd,
                ),
                child: const Icon(
                  Icons.file_download_rounded,
                  color: AppColors.accent,
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Export Reports',
                      style: AppTextStyles.title.copyWith(
                        color: pal.textPrimary,
                      ),
                    ),
                    AppSpacing.v4,
                    Text(
                      'PDF / CSV of revenue, events, users, departments, '
                      'volunteers and audit logs.',
                      style: AppTextStyles.caption.copyWith(
                        color: pal.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: pal.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _banners(SettingsEditorProvider p, AppSettings saved) {
    final pal = context.palette;
    return [
      Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: pal.warningSoft,
          borderRadius: AppRadius.brMd,
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.warning,
              size: 22,
            ),
            AppSpacing.h8,
            Flexible(
              child: Text(
                'Changes affect the entire platform',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: context.isDark
                      ? pal.textPrimary
                      : const Color(0xFF92400E),
                ),
              ),
            ),
          ],
        ),
      ),
      if (p.remoteChanged) ...[
        AppSpacing.v12,
        InfoBanner(
          title: 'Updated by someone else',
          message:
              'Another admin just saved settings. Your unsaved edits are '
              'kept on top of the new values.',
          actionLabel: 'Discard mine',
          onAction: p.discard,
        ),
      ],
      if (saved.updatedAt case final at?) ...[
        AppSpacing.v8,
        Text(
          'Last saved ${Formatters.friendlyDateTime(at)}',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption.copyWith(color: pal.textHint),
        ),
      ],
    ];
  }

  Widget _heading() {
    final pal = context.palette;
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.roleSuperAdmin],
            ),
            borderRadius: AppRadius.brMd,
          ),
          child: const Icon(Icons.tune_rounded, color: Colors.white),
        ),
        AppSpacing.h16,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'System Settings',
                style: AppTextStyles.h1.copyWith(color: pal.textPrimary),
              ),
              AppSpacing.v4,
              Text(
                'Payment mode, platform controls, limits and alerts',
                style: AppTextStyles.body.copyWith(color: pal.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<SettingsEditorProvider>();
    final loaded = context.watch<SettingsProvider>().isLoaded;
    return PopScope(
      canPop: widget.isTab || !p.dirty,
      onPopInvokedWithResult: (didPop, _) => _leave(didPop),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
          final sections = [
            _payment(p, wide),
            _platform(p),
            _limits(p),
            _alerts(p),
            _reports(),
          ];
          final body = !loaded
              ? ListView(
                  padding: AppSpacing.pageAll,
                  children: const [
                    SkeletonBox(height: 56, radius: AppRadius.md),
                    AppSpacing.v16,
                    SkeletonBox(height: 220, radius: AppRadius.lg),
                    AppSpacing.v16,
                    SkeletonBox(height: 160, radius: AppRadius.lg),
                  ],
                )
              : ListView(
                  padding: wide
                      ? const EdgeInsets.all(AppSpacing.xxl)
                      : const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.sm,
                          AppSpacing.page,
                          AppSpacing.xxl,
                        ),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide ? _maxWidth : 640,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (wide) ...[
                              _heading().fadeInUp(),
                              AppSpacing.v20,
                            ],
                            ..._banners(p, p.base),
                            for (final (i, s) in sections.indexed) ...[
                              AppSpacing.v16,
                              s.staggered(i + 1),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
          return Scaffold(
            appBar: wide
                ? null
                : AppAppBar(
                    title: 'System Settings',
                    centerTitle: true,
                    showBack: !widget.isTab,
                    onBack: _onBack,
                  ),
            body: body,
            bottomNavigationBar: loaded
                ? SettingsSaveBar(
                    changes: p.changes.length,
                    saving: p.saving,
                    onSave: p.canSave ? _save : null,
                    onDiscard: p.dirty ? _discard : null,
                  )
                : null,
          );
        },
      ),
    );
  }
}
