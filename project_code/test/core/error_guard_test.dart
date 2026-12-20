import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/errors/error_guard.dart';

void main() {
  test('uncaught async errors are marked handled', () {
    expect(
      ErrorGuard.handleUncaught(StateError('x'), StackTrace.empty),
      isTrue,
    );
  });

  testWidgets('FriendlyErrorBox needs no Theme and never overflows', (
    tester,
  ) async {
    for (final size in const [Size(400, 300), Size(160, 90), Size(60, 40)]) {
      await tester.pumpWidget(
        Center(
          child: SizedBox.fromSize(size: size, child: const FriendlyErrorBox()),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.text('Something went wrong here'),
        size.height < 72 ? findsNothing : findsOneWidget,
      );
    }
  });
}
