import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/certificate_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/certificate_provider.dart';
import '../../booking/widgets/booking_widgets.dart';
import '../logic/certificate_logic.dart';
import '../widgets/certificate_view.dart';
import '../widgets/certificate_widgets.dart';

/// M14 — Certificate Preview (`/certificate/:ticketId`): the certificate,
/// Download PDF, Share Certificate, Add to LinkedIn and its details.
class CertificateScreen extends StatelessWidget {
  const CertificateScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => CertificateProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<CertificateRepository?>(),
        ticketId: ticketId,
      )..load(),
      child: const _CertificateView(),
    );
  }
}

class _CertificateView extends StatefulWidget {
  const _CertificateView();

  @override
  State<_CertificateView> createState() => _CertificateViewState();
}

class _CertificateViewState extends State<_CertificateView> {
  final _shareKey = GlobalKey();

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _act(
    CertificateProvider p,
    CertificateAction action,
    Future<void> Function(Uint8List bytes, CertificateModel c) use,
  ) async {
    try {
      await p.run(action, use);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    } catch (_) {
      if (mounted) {
        context.showToast('Something went wrong', type: ToastType.error);
      }
    }
  }

  Future<void> _download(CertificateProvider p) =>
      _act(p, CertificateAction.download, (bytes, c) async {
        await p.save(bytes, c);
        if (kIsWeb && mounted) {
          context.showToast('Certificate downloaded', type: ToastType.success);
        }
      });

  /// The PDF file in the share sheet; web without file sharing →
  /// download + copy the text.
  Future<void> _share(CertificateProvider p) =>
      _act(p, CertificateAction.share, (bytes, c) async {
        final name = CertificateLogic.fileName(c);
        final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
        var shared = false;
        try {
          final r = await SharePlus.instance.share(
            ShareParams(
              files: [
                XFile.fromData(bytes, mimeType: 'application/pdf', name: name),
              ],
              fileNameOverrides: [name],
              text: CertificateLogic.shareText(c),
              subject: 'Certificate - ${c.eventTitle}',
              sharePositionOrigin: box == null || !box.hasSize
                  ? null
                  : box.localToGlobal(Offset.zero) & box.size,
            ),
          );
          shared = r.status != ShareResultStatus.unavailable;
        } catch (_) {
          shared = false;
        }
        if (shared || !mounted) return;
        await p.save(bytes, c);
        if (mounted) {
          await copyText(context, CertificateLogic.shareText(c), 'Details');
        }
      });

  Future<void> _linkedIn(CertificateModel c) async {
    final ok = await launchUrl(
      CertificateLogic.linkedIn(c),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      context.showToast('Could not open LinkedIn', type: ToastType.error);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.certificates);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _certificate(CertificateModel c) {
    final p = context.palette;
    return Semantics(
      button: true,
      hint: 'Opens a zoomable view',
      child: GestureDetector(
        onTap: () => showCertificateZoom(context, c),
        child: MouseRegion(
          cursor: SystemMouseCursors.zoomIn,
          child: DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: p.textPrimary.withValues(alpha: 0.12),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: CertificateReveal(child: CertificateView(certificate: c)),
          ),
        ),
      ),
    );
  }

  Widget _hint() => Text(
    'Tap the certificate to zoom',
    textAlign: TextAlign.center,
    style: AppTextStyles.caption.copyWith(color: context.palette.textHint),
  );

  CertificateActions _actions(
    CertificateProvider p,
    CertificateModel c, {
    bool vertical = false,
  }) => CertificateActions(
    vertical: vertical,
    downloading: p.busy == CertificateAction.download,
    sharing: p.busy == CertificateAction.share,
    onDownload: () => _download(p),
    onShare: () => _share(p),
    onLinkedIn: () => _linkedIn(c),
  );

  CertificateDetails _details(CertificateModel c) => CertificateDetails(
    certificate: c,
    onCopy: () => copyText(context, c.code, 'Certificate ID'),
  );

  Widget? _state(CertificateProvider p) {
    if (p.loading) {
      return const ShimmerList(
        itemCount: 2,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (p.block case final b?) {
      final (title, message) = CertificateLogic.message(b);
      return EmptyState(
        icon: b == CertificateBlock.notCompleted
            ? Icons.hourglass_top_rounded
            : Icons.workspace_premium_outlined,
        title: title,
        message: message,
        actionLabel: 'My Certificates',
        onAction: () => context.go(RouteNames.certificates),
      );
    }
    if (p.error case final e?) {
      return ErrorState(message: e.message, onRetry: p.load);
    }
    return null;
  }

  Widget _phone(CertificateProvider p, CertificateModel c) => ListView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.page,
      AppSpacing.sm,
      AppSpacing.page,
      AppSpacing.huge,
    ),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: _certificate(c),
        ),
      ),
      AppSpacing.v12,
      _hint(),
      AppSpacing.v16,
      _actions(p, c).staggered(1),
      AppSpacing.v20,
      _details(c).staggered(2),
    ],
  );

  Widget _web(CertificateProvider p, CertificateModel c) =>
      SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 540),
                        child: _certificate(c),
                      ),
                      AppSpacing.v12,
                      _hint(),
                    ],
                  ),
                ),
                AppSpacing.h24,
                SizedBox(
                  width: 360,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CleanCard(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: _actions(p, c, vertical: true),
                      ).staggered(0),
                      AppSpacing.v16,
                      _details(c).staggered(1),
                      AppSpacing.v16,
                      const InfoBanner(
                        icon: Icons.verified_user_outlined,
                        title: 'Verifiable',
                        message:
                            'The certificate ID is unique to your ticket, '
                            'so anyone can confirm it with UniEvent 360.',
                      ).staggered(2),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<CertificateProvider>();
    final c = p.certificate;
    final state = _state(p);
    final shareButton = KeyedSubtree(
      key: _shareKey,
      child: CleanIconButton(
        icon: Icons.ios_share_rounded,
        tooltip: 'Share certificate',
        onPressed: c == null || p.busy != null ? null : () => _share(p),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900 || WebFrameScope.active(context);
        final Widget body = state != null || c == null
            ? SingleChildScrollView(
                padding: AppSpacing.pageAll,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: (state ?? const SizedBox.shrink()).fadeInUp(),
                  ),
                ),
              )
            : (wide ? _web(p, c) : _phone(p, c));
        if (wide) {
          return Scaffold(
            appBar: AppAppBar(
              title: 'Certificate',
              onBack: _back,
              actions: [shareButton],
            ),
            body: body,
          );
        }
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.sm,
                  ),
                  child: CleanHeader(
                    main: 'Your',
                    soft: 'Certificate',
                    actions: [shareButton],
                  ),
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
