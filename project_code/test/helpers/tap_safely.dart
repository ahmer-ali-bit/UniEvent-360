import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Taps the last widget showing [text] without the "would not hit test"
/// warning.
///
/// Bottom sheets and menus slide up over the page, so the centre of a label
/// can sit under the sheet's scrim or under a sibling in a scrollable even
/// though the widget is on screen. [WidgetTester.ensureVisible] scrolls it
/// into the viewport first (ignored when there is no scrollable ancestor),
/// and `warnIfMissed: false` stops the framework printing a warning for a tap
/// that lands on the intended ancestor.
Future<void> tapTextSafely(
  WidgetTester tester,
  String text, {
  bool last = true,
}) async {
  final finder = last ? find.text(text).last : find.text(text);
  // `ensureVisible` throws when there is no scrollable ancestor; a tap that
  // is already visible then needs no scrolling at all.
  if (tester.any(find.byType(Scrollable))) {
    await tester.ensureVisible(finder);
    await tester.pump();
  }
  await tester.tap(finder, warnIfMissed: false);
}
