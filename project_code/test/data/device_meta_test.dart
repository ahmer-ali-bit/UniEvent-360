import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/data/services/device_meta_service.dart';

void main() {
  test('browser name from user agent', () {
    const chrome =
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36';
    expect(DeviceMeta.browser(chrome), 'Chrome');
    expect(DeviceMeta.browser('$chrome Edg/141.0.0.0'), 'Edge');
    expect(DeviceMeta.browser('$chrome OPR/120.0.0.0'), 'Opera');
    expect(
      DeviceMeta.browser('Mozilla/5.0 (Windows NT 10.0) Firefox/144.0'),
      'Firefox',
    );
    expect(
      DeviceMeta.browser(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 '
        'Mobile/15E148 Safari/604.1',
      ),
      'Safari',
    );
    expect(DeviceMeta.browser(''), 'Browser');
  });

  test('native OS label', () {
    expect(
      DeviceMeta.nativeOs(TargetPlatform.iOS, 'Version 18.2 (Build 22C150)'),
      'iOS 18.2',
    );
    expect(
      DeviceMeta.nativeOs(TargetPlatform.android, 'Linux 6.1.75 #1 SMP'),
      'Android',
    );
    expect(DeviceMeta.nativeOs(TargetPlatform.iOS, ''), 'iOS');
  });

  test('full label without a model', () {
    expect(
      DeviceMeta.format('', 'iOS 18.2', '1.0.0', '1'),
      'iOS 18.2 · v1.0.0 (1)',
    );
    expect(
      DeviceMeta.format('Chrome', 'Web (macOS)', '1.0.0', '1.0.0'),
      'Chrome · Web (macOS) · v1.0.0',
    );
  });
}
