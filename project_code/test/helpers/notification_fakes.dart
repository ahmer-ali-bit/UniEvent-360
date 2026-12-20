import 'dart:async';

import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/services/local_notification_service.dart';
import 'package:unievent_360/providers/auth_provider.dart';

/// Records calls instead of touching the plugin (M03 tests).
class FakeLocalNotifications extends LocalNotificationService {
  FakeLocalNotifications({this.ready = true, this.granted = false});

  bool ready;
  bool granted;
  String? launchRoute;
  bool cancelledAll = false;
  final List<String> shown = [];
  final Map<int, DateTime> scheduled = {};
  final List<int> cancelled = [];
  final StreamController<String> _taps = StreamController.broadcast();

  void tap(String route) => _taps.add(route);

  @override
  bool get isReady => ready;

  @override
  Stream<String> get taps => _taps.stream;

  @override
  String? takeLaunchRoute() {
    final r = launchRoute;
    launchRoute = null;
    return r;
  }

  @override
  Future<bool> isPermissionGranted() async => granted;

  @override
  Future<bool> requestPermission() async => granted = true;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationChannelKind channel,
    String? payload,
  }) async => shown.add(title);

  @override
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required NotificationChannelKind channel,
    String? payload,
  }) async {
    scheduled[id] = at;
    return true;
  }

  @override
  Future<int> pendingCount() async => scheduled.length;

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelledAll = true;
    scheduled.clear();
  }
}

/// Signs in a REAL (non-demo) uid, so the Firestore path is used.
class FakeAuth extends AuthProvider {
  FakeAuth() : super(minSplash: Duration.zero);

  UserModel? _u;

  @override
  UserModel? get user => _u;

  @override
  bool get isAuthenticated => _u != null;

  void signIn(UserModel u) {
    _u = u;
    notifyListeners();
  }

  void fakeSignOut() {
    _u = null;
    notifyListeners();
  }
}
