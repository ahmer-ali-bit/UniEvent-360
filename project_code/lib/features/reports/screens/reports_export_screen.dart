import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/export_models.dart';
import '../../../data/repositories/report_export_repository.dart';
import '../../../data/services/report_export_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/report_export_provider.dart';
import '../logic/export_logic.dart';
import '../widgets/export_widgets.dart';

/// M33 — Export Reports (`/system/reports-export`): pick a report type,
/// period, format and filters, see a live preview, then generate a PDF /
/// CSV that is saved on the device and shared.
class ReportsExportScreen extends StatelessWidget {
  const ReportsExportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => ReportExportProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<ReportExportRepository?>(),
        service: c.read<ReportExportService>(),
      )..load(),
      child: const _ExportView(),
    );
  }
}

class _ExportView extends StatefulWidget {
  const _ExportView();

  @override
  State<_ExportView> createState() => _ExportViewState();
}

class _ExportViewState extends State<_ExportView> {
  static const _maxWidth = 1240.0;

  final _button = GlobalKey();

  ReportExportProvider get _p => context.read<ReportExportProvider>();

  // ───────────────────────── Actions ─────────────────────────

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      final role = context.read<AuthProvider>().user?.role;
      context.go(RouteNames.homeFor(role ?? UserRole.superAdmin));
    }
  }

  Future<void> _pickDate(bool isFrom) async {
    final p = _p;
    final today = DateUtilsX.toPkt(p.now);
    final last = DateTime(today.year, today.month, today.day);
    final first = DateTime(today.year - 5);
    final cur = DateUtilsX.toPkt((isFrom ? p.from : p.to) ?? p.now);
    var initial = DateTime(cur.year, cur.month, cur.day);
    if (initial.isAfter(last)) initial = last;
    if (initial.isBefore(first)) initial = first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: isFrom ? 'Report from' : 'Report to',
    );
    if (picked == null || !mounted) return;
    final at = DateUtilsX.fromPkt(picked.year, picked.month, picked.day);
    isFrom ? p.setCustom(from: at) : p.setCustom(to: at);
  }

  /// Sheet on phones, dialog on wide screens.
  Future<T?> _choose<T>({
    required bool wide,
    required String title,
    required Widget child,
  }) {
    if (!wide) {
      return AppBottomSheet.show<T>(context, title: title, child: child);
    }
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppTextStyles.h3.copyWith(
                          color: ctx.palette.textPrimary,
                        ),
                      ),
                    ),
                    CloseButton(onPressed: () => Navigator.of(ctx).pop()),
                  ],
                ),
                AppSpacing.v8,
                Flexible(child: SingleChildScrollView(child: child)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _departments(bool wide) async {
    final r = await _choose<Set<String>>(
      wide: wide,
      title: 'Departments',
      child: MultiPickList(
        selected: _p.filters.departments,
        options: [
          for (final d in IubDirectory.departments)
            (d.code, d.name, d.facultyName),
        ],
      ),
    );
    if (r != null && mounted) _p.setDepartments(r);
  }

  Future<void> _categories(bool wide) async {
    final r = await _choose<Set<String>>(
      wide: wide,
      title: 'Event types',
      child: MultiPickList(
        selected: _p.filters.categories,
        options: [for (final c in EventCategories.all) (c.id, c.label, null)],
      ),
    );
    if (r != null && mounted) _p.setCategories(r);
  }

  Future<void> _organizers(bool wide) async {
    final r = await _choose<Map<String, String>>(
      wide: wide,
      title: _p.type == ExportType.audit ? 'Actors' : 'Organizers',
      child: OrganizerPickList(
        search: _p.organizers,
        selected: _p.filters.organizers,
      ),
    );
    if (r != null && mounted) _p.setOrganizers(r);
  }

  Rect? _origin() {
    final box = _button.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _generate() async {
    final p = _p;
    final nav = Navigator.of(context, rootNavigator: true);
    final job = p.generate();
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Dialog(
          insetPadding: const EdgeInsets.all(AppSpacing.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: ListenableBuilder(
                listenable: p,
                builder: (_, _) => ExportProgressView(
                  title: 'Generating ${p.type.label}',
                  stage: p.stage.label,
                  progress: p.progress,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    try {
      final r = await job;
      nav.pop();
      if (!mounted) return;
      await _share(r);
    } on AppException catch (e) {
      nav.pop();
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _share(ExportResult r) async {
    try {
      await _p.share(r, origin: _origin());
      if (!mounted) return;
      context.showToast(
        r.warning != null
            ? 'Report saved — truncated, see the note'
            : kIsWeb
            ? 'Report downloaded'
            : 'Report saved to app documents',
        type: r.warning != null ? ToastType.warning : ToastType.success,
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  List<Widget> _form(ReportExportProvider p, bool wide) {
    final f = p.filters;
    final allowed = p.type.filters;
    final custom = p.range == ExportRange.custom;
    final sections = [
      ExportSection(
        label: 'Report type',
        card: wide,
        child: ReportTypeGrid(value: p.type, onChanged: p.setType),
      ),
      ExportSection(
        label: 'Date range',
        card: wide,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RangeChips(value: p.range, onChanged: p.setRange),
            AnimatedSize(
              duration: AppMotion.normal,
              curve: AppMotion.enter,
              alignment: Alignment.topCenter,
              child: custom
                  ? Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: CustomRangeBox(
                        from: p.from,
                        to: p.to,
                        error: p.customError,
                        onFrom: () => _pickDate(true),
                        onTo: () => _pickDate(false),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
      ExportSection(
        label: 'Format',
        card: wide,
        child: FormatChoice(value: p.format, onChanged: p.setFormat),
      ),
      ExportSection(
        label: 'Filters',
        optional: true,
        card: wide,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilterRow(
              label: 'Department',
              hint: 'All departments',
              enabled: allowed.contains(ExportFilter.department),
              chips: [for (final c in f.departments) (c, '$c Department')],
              onTap: () => _departments(wide),
              onRemove: p.removeDepartment,
            ),
            AppSpacing.v8,
            FilterRow(
              label: 'Event Type',
              hint: 'Select event type(s)',
              enabled: allowed.contains(ExportFilter.category),
              chips: [
                for (final c in f.categories) (c, ExportLogic.categoryLabel(c)),
              ],
              onTap: () => _categories(wide),
              onRemove: p.removeCategory,
            ),
            AppSpacing.v8,
            FilterRow(
              label: p.type == ExportType.audit ? 'Actor' : 'Organizer',
              hint: p.type == ExportType.audit
                  ? 'Select actor(s)'
                  : 'Select organizer(s)',
              enabled: allowed.contains(ExportFilter.organizer),
              chips: [for (final e in f.organizers.entries) (e.key, e.value)],
              onTap: () => _organizers(wide),
              onRemove: p.removeOrganizer,
            ),
          ],
        ),
      ),
    ];
    final p0 = context.palette;
    return [
      for (final (i, s) in sections.indexed) ...[
        if (i > 0) wide ? AppSpacing.v16 : Divider(height: 1, color: p0.border),
        s.staggered(i),
      ],
    ];
  }

  Widget _preview(ReportExportProvider p, bool wide) {
    final w = p.window;
    return ExportSection(
      label: 'Report preview',
      card: wide,
      child: ReportPreview(
        page: AnimatedSwitcher(
          duration: AppMotion.normal,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween(begin: 0.96, end: 1.0).animate(a),
              child: child,
            ),
          ),
          child: MiniReportPage(
            key: ValueKey(p.type),
            type: p.type,
            range: w.label,
          ),
        ),
        info: PreviewInfo(
          type: p.type,
          range: w.label,
          estimate: p.estimate,
          count: p.count,
          counting: p.counting,
          truncate: p.willTruncate,
        ),
      ),
    );
  }

  Widget _cta(ReportExportProvider p) => KeyedSubtree(
    key: _button,
    child: AppButton(
      label: 'Generate & Download Report',
      icon: Icons.download_rounded,
      color: AppColors.accent,
      isLoading: p.busy,
      onPressed: p.canGenerate ? _generate : null,
    ),
  );

  Widget? _lastExport(ReportExportProvider p) {
    final r = p.last;
    if (r == null) return null;
    final pal = context.palette;
    return Container(
      key: ValueKey(r),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: r.warning == null ? pal.successSoft : pal.warningSoft,
        borderRadius: AppRadius.brMd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            r.warning == null
                ? Icons.check_circle_rounded
                : Icons.warning_amber_rounded,
            color: r.warning == null ? AppColors.success : AppColors.warning,
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r.files.length == 1 ? 'File' : 'Files'} ready · '
                  '${ExportLogic.size(r.bytes)}',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: pal.textPrimary,
                  ),
                ),
                AppSpacing.v4,
                for (final f in r.files)
                  Text(
                    f.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: pal.textSecondary,
                    ),
                  ),
                if (r.warning case final w?) ...[
                  AppSpacing.v4,
                  Text(
                    w,
                    style: AppTextStyles.caption.copyWith(
                      color: pal.textPrimary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          AppSpacing.h8,
          TextButton(onPressed: () => _share(r), child: const Text('Share')),
        ],
      ),
    ).fadeInUp();
  }

  Widget _heading() {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.accent, AppColors.primary],
            ),
            borderRadius: AppRadius.brMd,
          ),
          child: const Icon(Icons.file_download_rounded, color: Colors.white),
        ),
        AppSpacing.h16,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Export Reports',
                style: AppTextStyles.h1.copyWith(color: p.textPrimary),
              ),
              AppSpacing.v4,
              Text(
                'PDF and CSV reports for any period, made on this device',
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ReportExportProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final last = _lastExport(p);
        if (wide) {
          return Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xxl,
                    AppSpacing.xxl,
                    AppSpacing.xxl,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _heading().fadeInUp(),
                      AppSpacing.v20,
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ListView(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xxl,
                                ),
                                children: _form(p, true),
                              ),
                            ),
                            AppSpacing.h24,
                            SizedBox(
                              width: c.maxWidth >= 1200 ? 440 : 380,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xxl,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _preview(p, true).staggered(1),
                                    AppSpacing.v16,
                                    _cta(p).staggered(2),
                                    if (last != null) ...[AppSpacing.v16, last],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        final pal = context.palette;
        return Scaffold(
          appBar: AppAppBar(title: 'Export Reports', onBack: _back),
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._form(p, false),
                      Divider(height: 1, color: pal.border),
                      _preview(p, false).staggered(4),
                      if (last != null) ...[last, AppSpacing.v16],
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Divider(height: 1, color: pal.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.md,
                  ),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: _cta(p),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
