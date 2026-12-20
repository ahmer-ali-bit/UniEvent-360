import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/errors/error_guard.dart';
import 'core/theme/theme_provider.dart';
import 'core/utils/logger.dart';
import 'data/services/device_meta_service.dart';
import 'data/services/local_notification_service.dart';
import 'firebase_options.dart';

/// True when Firebase started correctly (false until `flutterfire configure`).
bool firebaseReady = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorGuard.install();

  // Phones: portrait only. Tablets (shortest side >= 600): all orientations.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final shortest = view.physicalSize.shortestSide / view.devicePixelRatio;
  await SystemChrome.setPreferredOrientations(
    shortest < 600
        ? const [DeviceOrientation.portraitUp]
        : DeviceOrientation.values,
  );
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
  } catch (e, st) {
    AppLogger.e('Firebase init failed', error: e, stackTrace: st, tag: 'MAIN');
  }

  // M03 — local notifications (phones only; also reads a launch tap).
  await LocalNotificationService.instance.init();

  // M30 — device + app version for audit logs (`meta.device`).
  await DeviceMeta.load();

  await initializeDateFormatting('en_US');
  final prefs = await SharedPreferences.getInstance();

  runApp(
    MultiProvider(
      providers: [
        Provider<SharedPreferences>.value(value: prefs),
        ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
      ],
      child: const UniEventApp(),
    ),
  );
}
