import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/constants/enums.dart';
import '../../core/utils/logger.dart';

/// Android notification channels (users can mute each one in Settings).
enum NotificationChannelKind {
  bookings('bookings', 'Bookings', 'Booking confirmations and refunds'),
  events('events', 'Events', 'Approvals, changes and certificates'),
  reminders('reminders', 'Reminders', 'Event reminders before they start'),
  leaveNow('leave_now', 'Leave Now', 'Time to walk to the venue'),
  system('system', 'System', 'Account and support messages');

  const NotificationChannelKind(this.id, this.title, this.description);
  final String id;
  final String title;
  final String description;

  static NotificationChannelKind of(NotificationCategory c) => switch (c) {
    NotificationCategory.bookings => bookings,
    NotificationCategory.events => events,
    NotificationCategory.reminders => reminders,
    NotificationCategory.system => system,
  };
}

/// Device notifications — FREE replacement for server push (Spark plan):
/// * `show` — popup for a new in-app notification while the app runs;
/// * `schedule` — reminders that fire even when the app is closed
///   (Android re-schedules them after a reboot, see AndroidManifest).
/// Android + iOS only; on Web every method is a safe no-op.
/// Tapping a notification emits its payload (an app route) on [taps].
class LocalNotificationService {
  LocalNotificationService();

  /// The app-wide instance (initialised in `main.dart`).
  static final LocalNotificationService instance = LocalNotificationService();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _taps = StreamController.broadcast();
  bool _ready = false;
  String? _launchRoute;

  /// Initialised on Android/iOS. False on Web, in tests, or if init failed
  /// → every call below is a safe no-op.
  bool get isReady => _ready;

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Routes of tapped notifications (app running).
  Stream<String> get taps => _taps.stream;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  Future<void> init() async {
    if (!isSupported || _ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // Permission is asked later with a friendly dialog, not at launch.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) {
          final route = r.payload;
          if (route != null && route.isNotEmpty) _taps.add(route);
        },
      );
      for (final c in NotificationChannelKind.values) {
        await _android?.createNotificationChannel(
          AndroidNotificationChannel(
            c.id,
            c.title,
            description: c.description,
            importance: c == NotificationChannelKind.leaveNow
                ? Importance.max
                : Importance.high,
          ),
        );
      }
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _launchRoute = launch?.notificationResponse?.payload;
      }
      _ready = true;
    } catch (e, st) {
      AppLogger.e('Notifications init failed', error: e, stackTrace: st);
    }
  }

  /// Route of the notification that opened the app (read once).
  String? takeLaunchRoute() {
    final r = _launchRoute;
    _launchRoute = null;
    return r;
  }

  Future<bool> isPermissionGranted() async {
    if (!_ready) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        return await _android?.areNotificationsEnabled() ?? false;
      }
      final p = await _ios?.checkPermissions();
      return p?.isEnabled ?? false;
    } catch (_) {
      return false;
    }
  }

  /// System permission dialog (Android 13+ / iOS).
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        return await _android?.requestNotificationsPermission() ?? false;
      }
      return await _ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Opens this app's notification settings (after "Don't allow").
  Future<void> openSettings() async {
    if (!_ready) return;
    try {
      await _plugin.openAppNotificationSettings();
    } catch (_) {}
  }

  NotificationDetails _details(NotificationChannelKind c) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          c.id,
          c.title,
          channelDescription: c.description,
          importance: c == NotificationChannelKind.leaveNow
              ? Importance.max
              : Importance.high,
          priority: Priority.high,
        ),
        // Show the banner even while the app is open.
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
        ),
      );

  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationChannelKind channel,
    String? payload,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details(channel),
        payload: payload,
      );
    } catch (e) {
      AppLogger.w('Notification show failed: $e');
    }
  }

  /// Fires at [at] even if the app is closed. Exact time when Android
  /// allows exact alarms, otherwise a few minutes late (inexact).
  /// Returns false for past times or on failure.
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required NotificationChannelKind channel,
    String? payload,
  }) async {
    if (!_ready || !at.isAfter(DateTime.now())) return false;
    try {
      final exact =
          defaultTargetPlatform != TargetPlatform.android ||
          (await _android?.canScheduleExactNotifications() ?? false);
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        // An absolute instant → no timezone database needed.
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: _details(channel),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
      return true;
    } catch (e) {
      AppLogger.w('Notification schedule failed: $e');
      return false;
    }
  }

  Future<int> pendingCount() async {
    if (!_ready) return 0;
    try {
      return (await _plugin.pendingNotificationRequests()).length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  /// Sign-out: nothing of the old account may pop up later.
  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
