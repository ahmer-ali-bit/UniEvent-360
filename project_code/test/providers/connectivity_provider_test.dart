import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/data/services/connectivity_service.dart';
import 'package:unievent_360/providers/connectivity_provider.dart';

/// Scripted network: [internet] is what a re-check returns, [events]
/// pushes connectivity changes.
class _FakeService extends ConnectivityService {
  _FakeService(this.internet);

  bool internet;
  final events = StreamController<bool>.broadcast();

  @override
  Future<bool> hasInternet() async => internet;

  @override
  Stream<bool> get onStatusChange => events.stream;
}

void main() {
  test('a short "offline" blip at launch never shows the banner', () {
    fakeAsync((fa) {
      final service = _FakeService(false);
      final p = ConnectivityProvider(service);
      fa.flushMicrotasks();
      expect(p.isOnline, isTrue); // still in the grace period

      service.internet = true; // network came up during the grace period
      fa.elapse(ConnectivityProvider.offlineGrace);
      expect(p.isOnline, isTrue);
      p.dispose();
    });
  });

  test('offline that lasts → banner; back online → hides at once', () {
    fakeAsync((fa) {
      final service = _FakeService(true);
      final p = ConnectivityProvider(service);
      fa.flushMicrotasks();

      service.internet = false;
      service.events.add(false);
      fa.flushMicrotasks();
      expect(p.isOnline, isTrue);
      fa.elapse(ConnectivityProvider.offlineGrace);
      expect(p.isOnline, isFalse);

      service.internet = true;
      service.events.add(true);
      fa.flushMicrotasks();
      expect(p.isOnline, isTrue);
      p.dispose();
    });
  });

  test('banner hides by itself even if no "online" event ever comes', () {
    fakeAsync((fa) {
      final service = _FakeService(true);
      final p = ConnectivityProvider(service);
      fa.flushMicrotasks();

      service.internet = false;
      service.events.add(false);
      fa.elapse(ConnectivityProvider.offlineGrace);
      expect(p.isOnline, isFalse);

      fa.elapse(ConnectivityProvider.offlineRecheck * 2);
      expect(p.isOnline, isFalse); // still down → keeps re-checking

      service.internet = true; // Wi-Fi back, but the OS stays silent
      fa.elapse(ConnectivityProvider.offlineRecheck);
      expect(p.isOnline, isTrue);
      p.dispose();
    });
  });

  test('going online during the grace period cancels the banner', () {
    fakeAsync((fa) {
      final service = _FakeService(true);
      final p = ConnectivityProvider(service);
      fa.flushMicrotasks();

      // A re-check would still say "offline" — only the cancel saves us.
      service.internet = false;
      service.events.add(false);
      fa.elapse(const Duration(seconds: 1));
      service.events.add(true);
      fa.elapse(ConnectivityProvider.offlineGrace);
      expect(p.isOnline, isTrue);
      p.dispose();
    });
  });
}
