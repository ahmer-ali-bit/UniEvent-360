import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/scan_repository.dart';
import '../../../data/repositories/volunteer_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/scanner_provider.dart';
import '../logic/scan_logic.dart';
import '../widgets/scanner_widgets.dart';

/// Builds the camera view; calls [onCode] with every QR text it reads.
typedef ScanCameraBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onCode);

/// M15 — QR Scanner (`/v/scan/:eventId`). [camera] replaces the real
/// camera (tests); null = `mobile_scanner`.
class ScannerScreen extends StatelessWidget {
  const ScannerScreen({super.key, required this.eventId, this.camera});

  final String eventId;
  final ScanCameraBuilder? camera;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => ScannerProvider(
        auth: c.read<AuthProvider>(),
        volunteers: c.read<VolunteerRepository?>(),
        scans: c.read<ScanRepository?>(),
        eventId: eventId,
      )..start(),
      child: _ScannerView(camera: camera),
    );
  }
}

class _ScannerView extends StatefulWidget {
  const _ScannerView({required this.camera});

  final ScanCameraBuilder? camera;

  @override
  State<_ScannerView> createState() => _ScannerViewState();
}

class _ScannerViewState extends State<_ScannerView> {
  static const _bg = Color(0xFF0B0D12);
  static const _bar = Color(0xFF14161C);

  late final MobileScannerController? _controller = widget.camera == null
      ? MobileScannerController(formats: const [BarcodeFormat.qrCode])
      : null;

  ScannerProvider get _s => context.read<ScannerProvider>();

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  bool get _online => context.read<ConnectivityProvider>().isOnline;

  Future<void> _onCode(String raw) async {
    if (!_online) return;
    await _guard(() => _s.submitRaw(raw));
  }

  /// Runs a scan job: sound + haptic on a verdict, toast on an error.
  Future<void> _guard(Future<ScanVerdict?> Function() job) async {
    try {
      final v = await job();
      if (v != null) await ScanFeedback.play(v.outcome);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _manualText(String text, bool wide) async {
    final s = _s;
    try {
      final (verdict, tickets) = await s.manual(text);
      if (verdict != null) {
        await ScanFeedback.play(verdict.outcome);
        return;
      }
      if (tickets.length < 2 || !mounted) return;
      final pick = await showTicketPicker(
        context,
        wide: wide,
        tickets: tickets,
      );
      if (pick != null && mounted) {
        await _guard(() => s.submitTicket(pick));
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _manual(bool wide) async {
    final text = await showManualEntry(context, wide: wide);
    if (text != null && mounted) await _manualText(text, wide);
  }

  Future<void> _switchCamera() async {
    try {
      await _controller?.switchCamera();
    } catch (_) {
      if (mounted) context.showToast('Only one camera on this device');
    }
  }

  Future<void> _torch() async {
    try {
      await _controller?.toggleTorch();
    } catch (_) {
      if (mounted) context.showToast('No flashlight on this device');
    }
  }

  void _history() => context.push(RouteNames.volunteerHistory);

  // ───────────────────────── Camera area ─────────────────────────

  Widget _camera() {
    final custom = widget.camera;
    if (custom != null) return custom(context, _onCode);
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        for (final b in capture.barcodes) {
          final raw = b.rawValue;
          if (raw != null && raw.isNotEmpty) {
            _onCode(raw);
            return;
          }
        }
      },
      errorBuilder: (context, error) => _CameraError(
        denied: error.errorCode == MobileScannerErrorCode.permissionDenied,
      ),
    );
  }

  /// Lock reasons, most important first. Null = scanning allowed.
  Widget? _lock(ScannerProvider s, bool online) {
    if (!s.isAvailable) {
      return const ScanLockCard(
        icon: Icons.person_off_outlined,
        title: 'Scanner unavailable',
        message: 'Sign in with a real volunteer account.',
      );
    }
    if (s.error case final err?) {
      return ScanLockCard(
        icon: Icons.error_outline_rounded,
        title: 'Can’t open the scanner',
        message: err.message,
        actionLabel: 'Retry',
        onAction: s.refresh,
      );
    }
    if (s.loading) return null;
    if (!online) {
      return const ScanLockCard(
        icon: Icons.wifi_off_rounded,
        title: 'Internet required for scanning',
        message:
            'Scanner paused. Every ticket is checked live so no one can '
            'enter twice from another gate.',
      );
    }
    final (ok, why) = s.window;
    if (!ok) {
      return ScanLockCard(
        icon: Icons.schedule_rounded,
        title: 'Scanning is closed',
        message: why ?? 'This event is not live.',
      );
    }
    if (!s.canDecode) {
      return const ScanLockCard(
        icon: Icons.key_off_rounded,
        title: 'QR keys are missing',
        message: 'Run the app with env.json. Manual Entry still works.',
      );
    }
    return null;
  }

  Widget _cameraArea(ScannerProvider s, bool online, {double radius = 0}) {
    final lock = _lock(s, online);
    final verdict = s.verdict;
    final scanning = lock == null && !s.loading && verdict == null && !s.busy;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (s.ready && online && s.canDecode) _camera(),
            IgnorePointer(child: ScanFrame(active: scanning)),
            if (s.loading || s.busy)
              const Center(
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
            if (lock != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: lock,
                ),
              ),
            Positioned(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom: AppSpacing.lg,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.normal),
                    child: verdict != null
                        ? ScanResultCard(
                            key: ValueKey(verdict),
                            verdict: verdict,
                            onTap: s.dismiss,
                          )
                        : lock == null && !s.loading
                        ? Text(
                            s.busy
                                ? 'Verifying…'
                                : 'Position QR code within the frame',
                            key: ValueKey(s.busy),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: Colors.white,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Phone ─────────────────────────

  Widget _roundAction(IconData icon, String label, VoidCallback? onTap) =>
      Semantics(
        button: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.brMd,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white38),
                  ),
                  child: Icon(icon, color: Colors.white),
                ),
                AppSpacing.v4,
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _topBar(ScannerProvider s, bool online) {
    final a = s.assignment;
    final title = s.event?.title ?? a?.eventTitle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'Scan Ticket',
                  style: AppTextStyles.title.copyWith(color: Colors.white),
                ),
                if (title != null)
                  Text(
                    a == null ? title : '$title - ${a.gate}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _TorchButton(controller: _controller, onPressed: _torch),
              ConnectionPill(online: online, dark: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _phone(ScannerProvider s, bool online) {
    final canAct = s.ready && online && !s.busy;
    return Column(
      children: [
        _topBar(s, online),
        Expanded(child: _cameraArea(s, online)),
        Container(
          color: _bar,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          child: Row(
            children: [
              Expanded(
                child: _roundAction(
                  Icons.cameraswitch_outlined,
                  'Switch Camera',
                  _controller == null ? null : _switchCamera,
                ),
              ),
              Expanded(
                flex: 2,
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: canAct ? () => _manual(false) : null,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(
                      'Manual Entry',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      disabledForegroundColor: Colors.white38,
                      side: const BorderSide(color: Colors.white38),
                      minimumSize: const Size(0, 50),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _roundAction(
                  Icons.history_rounded,
                  'Scan History',
                  _history,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _sessionRow(ScanVerdict v) {
    final p = context.palette;
    final c = ScanLook.outcomeColor(v.outcome);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Icon(ScanLook.outcomeIcon(v.outcome), color: c, size: 22),
          AppSpacing.h12,
          Expanded(
            child: Text(
              v.message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
          ),
          AppSpacing.h8,
          Text(
            Formatters.time(v.at),
            style: AppTextStyles.micro.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _web(ScannerProvider s, bool online) {
    final p = context.palette;
    final a = s.assignment;
    final canAct = s.ready && online;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _cameraArea(s, online, radius: 24)),
                AppSpacing.v12,
                Row(
                  children: [
                    PillButton(
                      label: 'Switch Camera',
                      icon: Icons.cameraswitch_outlined,
                      style: PillButtonStyle.soft,
                      onPressed: _controller == null ? null : _switchCamera,
                    ),
                    AppSpacing.h8,
                    PillButton(
                      label: 'Flashlight',
                      icon: Icons.flashlight_on_outlined,
                      style: PillButtonStyle.soft,
                      onPressed: _controller == null ? null : _torch,
                    ),
                    const Spacer(),
                    PillButton(
                      label: 'Scan History',
                      icon: Icons.history_rounded,
                      style: PillButtonStyle.soft,
                      onPressed: _history,
                    ),
                  ],
                ),
              ],
            ),
          ),
          AppSpacing.h24,
          SizedBox(
            width: 380,
            child: ListView(
              children: [
                CleanCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.event?.title ?? a?.eventTitle ?? 'Scanner',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.h3.copyWith(
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                          ConnectionPill(online: online),
                        ],
                      ),
                      if (a != null) ...[
                        AppSpacing.v12,
                        KeyValueRow(label: 'Your gate', value: a.gate),
                        KeyValueRow(
                          label: 'Event time',
                          value: Formatters.timeRange(
                            s.event?.startAt ?? a.eventStartAt,
                            s.event?.endAt ?? a.eventEndAt,
                          ),
                        ),
                      ],
                    ],
                  ),
                ).staggered(0),
                AppSpacing.v16,
                CleanCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Manual Entry',
                        style: AppTextStyles.title.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                      AppSpacing.v12,
                      if (canAct)
                        ManualEntryForm(
                          busy: s.busy,
                          onSubmit: (t) => _manualText(t, true),
                        )
                      else
                        Text(
                          'Available while the scanner is open.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ).staggered(1),
                AppSpacing.v16,
                Row(
                  children: [
                    Expanded(
                      child: ScanCountCard(
                        label: 'Valid',
                        value: s.validCount,
                        icon: Icons.verified_outlined,
                        color: AppColors.success,
                      ),
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: ScanCountCard(
                        label: 'Rejected',
                        value: s.rejectedCount,
                        icon: Icons.block_rounded,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ).staggered(2),
                AppSpacing.v16,
                CleanCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'This Session',
                        style: AppTextStyles.title.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                      AppSpacing.v8,
                      if (s.session.isEmpty)
                        Text(
                          'Scanned tickets appear here.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        )
                      else
                        for (final (i, v) in s.session.indexed) ...[
                          if (i > 0) Divider(height: 1, color: p.border),
                          _sessionRow(v),
                        ],
                    ],
                  ),
                ).staggered(3),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ScannerProvider>();
    final online = context.select<ConnectivityProvider, bool>(
      (c) => c.isOnline,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          backgroundColor: wide ? null : _bg,
          body: wide
              ? _web(s, online)
              : SafeArea(bottom: false, child: _phone(s, online)),
        );
      },
    );
  }
}

/// Flashlight on/off (follows the camera's torch state).
class _TorchButton extends StatelessWidget {
  const _TorchButton({required this.controller, required this.onPressed});

  final MobileScannerController? controller;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c == null) {
      return const IconButton(
        tooltip: 'Flashlight',
        onPressed: null,
        icon: Icon(Icons.flashlight_off_outlined, color: Colors.white38),
      );
    }
    return ValueListenableBuilder<MobileScannerState>(
      valueListenable: c,
      builder: (context, state, _) {
        final on = state.torchState == TorchState.on;
        return IconButton(
          tooltip: on ? 'Turn flashlight off' : 'Turn flashlight on',
          onPressed: state.torchState == TorchState.unavailable
              ? null
              : onPressed,
          icon: Icon(
            on ? Icons.flashlight_on_rounded : Icons.flashlight_off_outlined,
            color: on ? AppColors.accent : Colors.white,
          ),
        );
      },
    );
  }
}

/// Camera blocked / missing (e.g. iOS Simulator) → use Manual Entry.
class _CameraError extends StatelessWidget {
  const _CameraError({required this.denied});

  final bool denied;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ScanLockCard(
          icon: denied ? Icons.no_photography_outlined : Icons.videocam_off,
          title: denied ? 'Camera permission needed' : 'Camera not available',
          message: denied
              ? 'Allow camera access in Settings, or use Manual Entry.'
              : 'Use Manual Entry to type the Booking ID.',
        ),
      ),
    );
  }
}
