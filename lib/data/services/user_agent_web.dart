import 'package:web/web.dart' as web;

/// Web build: the browser's user agent (free, no plugin).
String? userAgent() => web.window.navigator.userAgent;
