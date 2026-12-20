import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/router/route_open.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/widgets/widgets.dart';
import 'data/repositories/admin_user_repository.dart';
import 'data/repositories/analytics_repository.dart';
import 'data/repositories/approval_repository.dart';
import 'data/repositories/attendance_repository.dart';
import 'data/repositories/audit_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/booking_repository.dart';
import 'data/repositories/bookmark_repository.dart';
import 'data/repositories/certificate_repository.dart';
import 'data/repositories/discovery_repository.dart';
import 'data/repositories/duty_repository.dart';
import 'data/repositories/event_details_repository.dart';
import 'data/repositories/event_repository.dart';
import 'data/repositories/feedback_repository.dart';
import 'data/repositories/inventory_repository.dart';
import 'data/repositories/lifecycle_repository.dart';
import 'data/repositories/notification_repository.dart';
import 'data/repositories/organizer_repository.dart';
import 'data/repositories/payout_repository.dart';
import 'data/repositories/profile_repository.dart';
import 'data/repositories/qa_repository.dart';
import 'data/repositories/report_export_repository.dart';
import 'data/repositories/report_repository.dart';
import 'data/repositories/scan_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/stats_repository.dart';
import 'data/repositories/support_repository.dart';
import 'data/repositories/system_analytics_repository.dart';
import 'data/repositories/ticket_repository.dart';
import 'data/repositories/venue_repository.dart';
import 'data/repositories/volunteer_repository.dart';
import 'data/repositories/waitlist_repository.dart';
import 'data/services/cloudinary_service.dart';
import 'data/services/connectivity_service.dart';
import 'data/services/eta_service.dart';
import 'data/services/geocoding_service.dart';
import 'data/services/nav_assist.dart';
import 'data/services/qr_crypto_service.dart';
import 'data/services/report_export_service.dart';
import 'data/services/route_service.dart';
import 'data/services/staff_account_service.dart';
import 'main.dart' show firebaseReady;
import 'providers/auth_provider.dart';
import 'providers/bookmark_provider.dart';
import 'providers/connectivity_provider.dart';
import 'providers/discovery_provider.dart';
import 'providers/leave_now_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/support_provider.dart';

/// Root widget: registers app-wide services/providers, then the router.
///
/// Order matters: repositories first (plain `Provider`, created lazily),
/// then the `ChangeNotifier`s that use them.
class UniEventApp extends StatelessWidget {
  const UniEventApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // ── Repositories & services (no UI state) ──
        Provider(create: (_) => AuditRepository()),
        Provider(create: (_) => NotificationRepository()),
        Provider(create: (_) => StatsRepository()),
        Provider(
          create: (c) => SettingsRepository(audit: c.read<AuditRepository>()),
        ),
        Provider(
          create: (_) => CloudinaryService(),
          dispose: (_, s) => s.dispose(),
        ),
        Provider(create: (_) => ConnectivityService()),
        // M04 — maps (free OSM / OSRM / Nominatim).
        Provider(
          create: (c) => VenueRepository(audit: c.read<AuditRepository>()),
        ),
        // M18 — organizer events, drafts and the anti-clash submit.
        Provider(
          create: (c) =>
              EventRepository(notifications: c.read<NotificationRepository>()),
        ),
        Provider(create: (_) => EtaService(), dispose: (_, s) => s.dispose()),
        Provider(
          create: (_) => GeocodingService(),
          dispose: (_, s) => s.dispose(),
        ),
        Provider(create: (_) => RouteService(), dispose: (_, s) => s.dispose()),
        Provider(create: (_) => NavAssist()),
        // Null until Firebase is configured (tests / first run).
        Provider<AuthRepository?>(
          create: (_) => firebaseReady ? AuthRepository() : null,
        ),
        // M02 — own-profile writes (null without Firebase, e.g. tests).
        Provider<ProfileRepository?>(
          create: (c) => firebaseReady
              ? ProfileRepository(cloudinary: c.read<CloudinaryService>())
              : null,
        ),
        // M02 — Live Chat / Support Inbox (null without Firebase → demo).
        Provider<SupportRepository?>(
          create: (c) => firebaseReady
              ? SupportRepository(cloudinary: c.read<CloudinaryService>())
              : null,
        ),
        // M29 — User Management + staff accounts (null without Firebase).
        Provider<AdminUserRepository?>(
          create: (c) => firebaseReady
              ? AdminUserRepository(
                  audit: c.read<AuditRepository>(),
                  notifications: c.read<NotificationRepository>(),
                  accounts: StaffAccountService(),
                )
              : null,
        ),
        // M26 — organizer lists / suggestions (null without Firebase).
        Provider<OrganizerRepository?>(
          create: (_) => firebaseReady ? OrganizerRepository() : null,
        ),
        // M05 — published events for students (null without Firebase).
        Provider<DiscoveryRepository?>(
          create: (_) => firebaseReady ? DiscoveryRepository() : null,
        ),
        // M06 — Event Details (null without Firebase).
        Provider<EventDetailsRepository?>(
          create: (_) => firebaseReady ? EventDetailsRepository() : null,
        ),
        // M09 — waitlist queue (null without Firebase).
        Provider<WaitlistRepository?>(
          create: (c) => firebaseReady
              ? WaitlistRepository(
                  notifications: c.read<NotificationRepository>(),
                )
              : null,
        ),
        // M07 — bookings, payments and payout accounts (null without Firebase).
        Provider<BookingRepository?>(
          create: (c) => firebaseReady
              ? BookingRepository(
                  stats: c.read<StatsRepository>(),
                  notifications: c.read<NotificationRepository>(),
                  waitlist: c.read<WaitlistRepository?>(),
                  cloudinary: c.read<CloudinaryService>(),
                )
              : null,
        ),
        // M10 — saved events (null without Firebase).
        Provider<BookmarkRepository?>(
          create: (_) => firebaseReady ? BookmarkRepository() : null,
        ),
        Provider<PayoutRepository?>(
          create: (_) => firebaseReady ? PayoutRepository() : null,
        ),
        // M08 — My Tickets wallet + self-cancel (null without Firebase).
        Provider<TicketRepository?>(
          create: (c) => firebaseReady
              ? TicketRepository(
                  stats: c.read<StatsRepository>(),
                  notifications: c.read<NotificationRepository>(),
                  waitlist: c.read<WaitlistRepository?>(),
                )
              : null,
        ),
        // M20 — inventory, walk-in and refunds (null without Firebase).
        Provider<InventoryRepository?>(
          create: (c) => firebaseReady
              ? InventoryRepository(
                  stats: c.read<StatsRepository>(),
                  notifications: c.read<NotificationRepository>(),
                  waitlist: c.read<WaitlistRepository?>(),
                  audit: c.read<AuditRepository>(),
                )
              : null,
        ),
        // M22 — postpone / cancel requests, bulk refunds, completion.
        Provider<LifecycleRepository?>(
          create: (c) => firebaseReady
              ? LifecycleRepository(
                  notifications: c.read<NotificationRepository>(),
                  audit: c.read<AuditRepository>(),
                  inventory: c.read<InventoryRepository?>(),
                  bookings: c.read<BookingRepository?>(),
                )
              : null,
        ),
        // M25 — approvals (M22: an approved postpone notifies holders).
        Provider(
          create: (c) => ApprovalRepository(
            audit: c.read<AuditRepository>(),
            notifications: c.read<NotificationRepository>(),
            stats: c.read<StatsRepository>(),
            lifecycle: c.read<LifecycleRepository?>(),
          ),
        ),
        // M21 — volunteer team, gates and performance (null without Firebase).
        Provider<VolunteerRepository?>(
          create: (c) => firebaseReady
              ? VolunteerRepository(
                  notifications: c.read<NotificationRepository>(),
                  audit: c.read<AuditRepository>(),
                )
              : null,
        ),
        // M15 — gate scanner: live transaction per ticket (null without
        // Firebase).
        Provider<ScanRepository?>(
          create: (c) => firebaseReady
              ? ScanRepository(
                  crypto: QrCryptoService.fromConfig(),
                  hasInternet: c.read<ConnectivityService>().hasInternet,
                )
              : null,
        ),
        // M16 — duty check-in / check-out (null without Firebase).
        Provider<DutyRepository?>(
          create: (_) => firebaseReady ? DutyRepository() : null,
        ),
        // M17 — live attendance listeners (null without Firebase).
        Provider<AttendanceRepository?>(
          create: (_) => firebaseReady ? AttendanceRepository() : null,
        ),
        // M11 — ratings of attended events (null without Firebase).
        Provider<FeedbackRepository?>(
          create: (_) => firebaseReady ? FeedbackRepository() : null,
        ),
        // M12 — event Q&A (null without Firebase).
        Provider<QaRepository?>(
          create: (_) => firebaseReady ? QaRepository() : null,
        ),
        // M14 — certificates from used tickets (null without Firebase).
        Provider<CertificateRepository?>(
          create: (_) => firebaseReady ? CertificateRepository() : null,
        ),
        // M24 — organizer reports (aggregates, 10-min cache).
        Provider<ReportRepository?>(
          create: (_) => firebaseReady ? ReportRepository() : null,
        ),
        // M28 — admin analytics (aggregates, 10-min cache).
        Provider<AnalyticsRepository?>(
          create: (_) => firebaseReady ? AnalyticsRepository() : null,
        ),
        // M31 — Super Admin system analytics (aggregates, 10-min cache).
        Provider<SystemAnalyticsRepository?>(
          create: (_) => firebaseReady ? SystemAnalyticsRepository() : null,
        ),
        // M33 — Export Reports (capped reads + on-device PDF / CSV).
        Provider<ReportExportRepository?>(
          create: (c) => firebaseReady
              ? ReportExportRepository(audit: c.read<AuditRepository>())
              : null,
        ),
        Provider(create: (_) => const ReportExportService()),
        // ── App-wide state ──
        ChangeNotifierProvider(
          create: (c) => ConnectivityProvider(c.read<ConnectivityService>()),
        ),
        ChangeNotifierProvider(
          create: (c) => AuthProvider(repository: c.read<AuthRepository?>()),
        ),
        // M05 — ONE shared listener for Home, Explore and Search.
        ChangeNotifierProvider(
          create: (c) => DiscoveryProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<DiscoveryRepository?>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => ProfileProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<ProfileRepository?>(),
          ),
        ),
        // M03 — Notification Center + popups (null repo → demo data).
        ChangeNotifierProvider(
          create: (c) => NotificationProvider(
            auth: c.read<AuthProvider>(),
            prefs: c.read<SharedPreferences>(),
            repository: firebaseReady ? c.read<NotificationRepository>() : null,
          ),
        ),
        // M10 — ONE listener for every heart / bookmark icon.
        ChangeNotifierProvider(
          create: (c) => BookmarkProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<BookmarkRepository?>(),
            notifications: c.read<NotificationProvider>(),
          ),
        ),
        // M04 — Leave Now alerts (re-planned on every app open/resume).
        ChangeNotifierProvider(
          lazy: false,
          create: (c) => LeaveNowProvider(
            auth: c.read<AuthProvider>(),
            prefs: c.read<SharedPreferences>(),
            eta: c.read<EtaService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => SupportProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<SupportRepository?>(),
          ),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (c) => SettingsProvider(
            c.read<SettingsRepository>(),
            enabled: firebaseReady,
            signedInChanges: firebaseReady
                ? FirebaseAuth.instance.authStateChanges().map((u) => u != null)
                : null,
          ),
        ),
      ],
      child: const _AppView(),
    );
  }
}

class _AppView extends StatefulWidget {
  const _AppView();

  @override
  State<_AppView> createState() => _AppViewState();
}

class _AppViewState extends State<_AppView> {
  // Created ONCE (never inside build) so navigation state is never reset.
  late final AppRouter _appRouter = AppRouter(
    auth: context.read<AuthProvider>(),
    settings: context.read<SettingsProvider>(),
    prefs: context.read<SharedPreferences>(),
  );

  // M03 — a tapped notification opens its page.
  late final StreamSubscription<String> _notificationTaps = context
      .read<NotificationProvider>()
      .routeRequests
      .listen((route) => _appRouter.router.open(route));

  // M22 — a postponed / cancelled event moves its Leave Now trip.
  late final LeaveNowProvider _leaveNow = context.read<LeaveNowProvider>();
  late final StreamSubscription<EventMove> _eventMoves = context
      .read<NotificationProvider>()
      .eventMoves
      .listen((m) => _leaveNow.moveTrip(m.eventId, m.trip));

  @override
  void initState() {
    super.initState();
    _notificationTaps; // start listening now
    _leaveNow;
    _eventMoves;
  }

  @override
  void dispose() {
    _notificationTaps.cancel();
    _eventMoves.cancel();
    _appRouter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.select<ThemeProvider, ThemeMode>((t) => t.mode);
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      themeAnimationDuration: const Duration(milliseconds: 350),
      routerConfig: _appRouter.router,
      builder: (context, child) {
        // Cap system text size at 1.3x so layouts never break.
        final mq = MediaQuery.of(context);
        final scaler = mq.textScaler.clamp(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.3,
        );
        return MediaQuery(
          data: mq.copyWith(textScaler: scaler),
          child: _OfflineFrame(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}

/// Global offline strip above every screen. When it shows, it takes the
/// status-bar padding, so the page below doesn't add it twice.
/// Never shown on the boot splash (auth still `unknown`) — the splash
/// stays clean and offers its own Retry if the network is really down.
class _OfflineFrame extends StatelessWidget {
  const _OfflineFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final booting = context.select<AuthProvider, bool>(
      (a) => a.status == AuthStatus.unknown,
    );
    final online =
        context.select<ConnectivityProvider, bool>((c) => c.isOnline) ||
        booting;
    return Column(
      children: [
        Material(
          type: MaterialType.transparency,
          child: ConnectivityBanner(isOnline: online),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: !online,
            child: child,
          ),
        ),
      ],
    );
  }
}
