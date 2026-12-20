import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/features/support/logic/support_logic.dart';
import 'package:unievent_360/features/support/widgets/chat_composer.dart';

void main() {
  Future<TextEditingController> pumpComposer(WidgetTester tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatComposer(
              controller: controller,
              onSend: () {},
              onAttachTap: () {},
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('counter is hidden for normal messages', (tester) async {
    await pumpComposer(tester);
    await tester.enterText(find.byType(TextField), 'Hello support');
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('/${SupportLogic.maxMessageLength}'),
      findsNothing,
    );
  });

  testWidgets('counter slides in near the limit, turns red at it', (
    tester,
  ) async {
    await pumpComposer(tester);
    await tester.enterText(find.byType(TextField), 'a' * 850);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('850/1000'), findsOneWidget);

    // Pasting more than the limit is cut to 1000 + the note shows.
    await tester.enterText(find.byType(TextField), 'b' * 1200);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Limit reached · 1000/1000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
