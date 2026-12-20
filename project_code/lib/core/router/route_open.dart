import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Opens a page from a link (notification tap, deep link).
///
/// Tab screens live inside a role shell: pushing one that is already
/// showing crashes the Navigator (duplicate page keys), so those are
/// switched to with `go`. Every other page is pushed so Back returns.
extension RouteOpen on GoRouter {
  void open(String location) {
    final match = configuration.findMatch(Uri.parse(location));
    final inShell = match.matches.any((m) => m is ShellRouteMatch);
    inShell ? go(location) : push(location);
  }
}

extension ContextRouteOpen on BuildContext {
  void openRoute(String location) => GoRouter.of(this).open(location);
}
