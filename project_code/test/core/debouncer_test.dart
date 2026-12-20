import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/debouncer.dart';

void main() {
  test('runs only the last call after the delay', () {
    fakeAsync((async) {
      final d = Debouncer(duration: const Duration(milliseconds: 400));
      var calls = 0;
      var last = '';
      for (final q in ['a', 'ab', 'abc']) {
        d.run(() {
          calls++;
          last = q;
        });
        async.elapse(const Duration(milliseconds: 100));
      }
      expect(calls, 0);
      expect(d.isPending, isTrue);
      async.elapse(const Duration(milliseconds: 400));
      expect(calls, 1);
      expect(last, 'abc');
    });
  });

  test('cancel stops the action', () {
    fakeAsync((async) {
      final d = Debouncer();
      var called = false;
      d.run(() => called = true);
      d.cancel();
      async.elapse(const Duration(seconds: 1));
      expect(called, isFalse);
    });
  });
}
