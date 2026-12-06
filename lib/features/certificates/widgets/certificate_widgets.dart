import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/certificate_art.dart';
import '../logic/certificate_logic.dart';
import 'certificate_view.dart';

// ───────────────────────── Grid card ─────────────────────────

/// Thumbnail + event title + "Earned on …" + download button.
class CertificateCard extends StatelessWidget {
  const CertificateCard({
    super.key,
    required this.certificate,
    required this.busy,
    required this.onOpen,
    required this.onDownload,
    this.compact = false,
  });

  final CertificateModel certificate;
  final bool busy;

  /// Narrow card → date only ("Oct 20, 2025").
  final bool compact;
  final VoidCallback onOpen;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = certificate;
    return CleanCard(
      onTap: onOpen,
      padding: const EdgeInsets.all(AppSpacing.sm),
      semanticLabel: 'Certificate: ${c.eventTitle}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: AppRadius.brSm,
            child: CertificateThumb(certificate: c),
          ),
          AppSpacing.v8,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            child: Text(
              c.eventTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          const Spacer(),
          AppSpacing.v4,
          Row(
            children: [
              AppSpacing.h4,
              Expanded(
                child: Text(
                  compact
                      ? Formatters.date(c.date)
                      : CertificateLogic.earned(c.date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ),
              _DownloadButton(busy: busy, onPressed: onDownload),
            ],
          ),
        ],
      ),
    );
  }
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 36,
      height: 36,
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.fast),
        transitionBuilder: (child, a) =>
            ScaleTransition(scale: a, child: child),
        child: busy
            ? const Padding(
                key: ValueKey('busy'),
                padding: EdgeInsets.all(AppSpacing.sm + 1),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              )
            : IconButton(
                key: const ValueKey('idle'),
                tooltip: 'Download PDF',
                padding: EdgeInsets.zero,
                onPressed: onPressed,
                icon: Icon(
                  Icons.download_rounded,
                  size: 22,
                  color: p.textPrimary,
                ),
              ),
      ),
    );
  }
}

/// Cards in rows of [columns]; every card in a row gets the same height.
class CertificateGrid extends StatelessWidget {
  const CertificateGrid({
    super.key,
    required this.columns,
    required this.children,
  });

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = i; j < i + columns; j++) ...[
                if (j > i) AppSpacing.h12,
                Expanded(
                  child: j < children.length
                      ? children[j].staggered(j)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) AppSpacing.v12, r],
      ],
    );
  }
}

// ───────────────────────── Empty / hint ─────────────────────────

/// Gold medal on a navy ribbon (Flutter-drawn).
class MedalArt extends StatelessWidget {
  const MedalArt({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    final medal = SizedBox(
      width: size,
      height: size * 1.25,
      child: const CustomPaint(painter: _MedalPainter()),
    );
    if (AppMotion.reduced(context)) return medal;
    return medal
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .rotate(
          begin: -0.012,
          end: 0.012,
          duration: 1800.ms,
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
        );
  }
}

class _MedalPainter extends CustomPainter {
  const _MedalPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final navy = Paint()..color = Color(CertInk.navy.argb);
    final gold = Paint()..color = Color(CertInk.gold.argb);
    final light = Paint()..color = Color(CertInk.goldLight.argb);
    canvas
      ..drawPath(
        Path()
          ..moveTo(w * 0.12, 0)
          ..lineTo(w * 0.40, 0)
          ..lineTo(w * 0.62, h * 0.45)
          ..lineTo(w * 0.38, h * 0.50)
          ..close(),
        navy,
      )
      ..drawPath(
        Path()
          ..moveTo(w * 0.88, 0)
          ..lineTo(w * 0.60, 0)
          ..lineTo(w * 0.38, h * 0.45)
          ..lineTo(w * 0.62, h * 0.50)
          ..close(),
        navy..color = Color(CertInk.navyDeep.argb),
      );
    final c = Offset(w / 2, h * 0.66);
    final r = w * 0.34;
    canvas
      ..drawCircle(c, r, gold)
      ..drawCircle(c, r * 0.78, light)
      ..drawCircle(
        c,
        r * 0.78,
        Paint()
          ..color = Color(CertInk.gold.argb)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.03,
      );
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r * 0.5 : r * 0.22;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(star..close(), gold);
  }

  @override
  bool shouldRepaint(_MedalPainter old) => false;
}

/// "Attend events to earn certificates · Browse Events" (dashed card).
/// [big] = the empty state of the page.
class EarnMoreCard extends StatelessWidget {
  const EarnMoreCard({super.key, required this.onBrowse, this.big = false});

  final VoidCallback onBrowse;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final title = Text(
      'Attend events to earn certificates',
      textAlign: big ? TextAlign.center : TextAlign.start,
      style: (big ? AppTextStyles.h3 : AppTextStyles.title).copyWith(
        color: p.textPrimary,
      ),
    );
    final button = PillButton(
      label: 'Browse Events',
      icon: Icons.explore_outlined,
      onPressed: onBrowse,
    );
    if (big) {
      return DashedBox(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          children: [
            const MedalArt(size: 72),
            AppSpacing.v16,
            title,
            AppSpacing.v8,
            Text(
              'Get your ticket scanned at the entrance. Your certificate '
              'appears here when the event is completed.',
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
            AppSpacing.v20,
            button,
          ],
        ),
      );
    }
    return DashedBox(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          const MedalArt(size: 46),
          AppSpacing.h16,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                AppSpacing.v8,
                Align(alignment: Alignment.centerLeft, child: button),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Preview pieces ─────────────────────────

/// ✨ Fades + scales the certificate in, then one gold shine sweeps over.
class CertificateReveal extends StatelessWidget {
  const CertificateReveal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return child
        .animate()
        .fadeIn(duration: AppMotion.slow, curve: AppMotion.enter)
        .scaleXY(begin: 0.94, end: 1, curve: AppMotion.enter)
        .then(delay: 120.ms)
        .shimmer(
          duration: 1400.ms,
          color: Colors.white.withValues(alpha: 0.35),
          angle: 0.6,
        );
  }
}

/// Download PDF · Share Certificate · Add to LinkedIn.
class CertificateActions extends StatelessWidget {
  const CertificateActions({
    super.key,
    required this.downloading,
    required this.sharing,
    required this.onDownload,
    required this.onShare,
    required this.onLinkedIn,
    this.vertical = false,
  });

  final bool downloading;
  final bool sharing;
  final VoidCallback? onDownload;
  final VoidCallback? onShare;
  final VoidCallback onLinkedIn;

  /// One button per line (web side panel).
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final busy = downloading || sharing;
    Widget download() => AppButton(
      label: 'Download PDF',
      icon: Icons.download_rounded,
      size: AppButtonSize.md,
      fullWidth: true,
      isLoading: downloading,
      onPressed: busy ? null : onDownload,
    );
    Widget share(bool long) => AppButton.outline(
      label: long ? 'Share Certificate' : 'Share',
      icon: Icons.ios_share_rounded,
      size: AppButtonSize.md,
      fullWidth: true,
      isLoading: sharing,
      onPressed: busy ? null : onShare,
    );
    Widget linkedIn(bool long) => Tooltip(
      message: 'Add this certificate to your LinkedIn profile',
      child: AppButton.outline(
        label: long ? 'Add to LinkedIn' : 'LinkedIn',
        icon: Icons.work_outline_rounded,
        size: AppButtonSize.md,
        fullWidth: true,
        color: AppColors.info,
        onPressed: onLinkedIn,
      ),
    );
    if (vertical) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          download(),
          AppSpacing.v12,
          share(true),
          AppSpacing.v12,
          linkedIn(true),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 560) {
          return Row(
            children: [
              Expanded(child: download()),
              AppSpacing.h12,
              Expanded(child: share(true)),
              AppSpacing.h12,
              Expanded(child: linkedIn(true)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            download(),
            AppSpacing.v12,
            Row(
              children: [
                Expanded(child: share(false)),
                AppSpacing.h12,
                Expanded(child: linkedIn(false)),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Awarded to / event / date / issuer / organizer / ID (+ copy).
class CertificateDetails extends StatelessWidget {
  const CertificateDetails({
    super.key,
    required this.certificate,
    required this.onCopy,
  });

  final CertificateModel certificate;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = certificate;
    Widget row(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: AppRadius.brSm,
            ),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v4,
                Text(
                  value,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Certificate details',
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          row(Icons.person_outline_rounded, 'Awarded to', c.holderName),
          row(Icons.event_outlined, 'Event', c.eventTitle),
          row(
            Icons.calendar_today_outlined,
            'Date',
            CertificateLogic.longDate(c.date),
          ),
          row(Icons.account_balance_outlined, 'Organized by', c.issuer),
          row(Icons.badge_outlined, 'Organizer', c.organizerName),
          AppSpacing.v8,
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xxs,
              AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: p.surfaceVariant,
              borderRadius: AppRadius.brSm,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_outlined,
                  size: 18,
                  color: AppColors.success,
                ),
                AppSpacing.h8,
                Expanded(
                  child: SelectableText(
                    c.code,
                    maxLines: 1,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy certificate ID',
                  onPressed: onCopy,
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: p.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen pinch-to-zoom view of the certificate.
Future<void> showCertificateZoom(BuildContext context, CertificateModel c) =>
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.transparent,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Padding(
                      padding: AppSpacing.pageAll,
                      child: CertificateView(certificate: c),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: AppSpacing.sm,
                right: AppSpacing.sm,
                child: IconButton.filledTonal(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
