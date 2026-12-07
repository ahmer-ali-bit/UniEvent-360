import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/theme/app_theme.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/features/users/logic/scope_logic.dart';
import 'package:unievent_360/features/users/widgets/create_account_form.dart';

import '../helpers/tap_safely.dart';
import '../helpers/user_admin_fakes.dart';

/// Create Staff Account: role notes, admin scope picker, student
/// roll-number emails for an Admin's organizers + typed departments.
void main() {
  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<List<NewStaffAccount>> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool wide = false,
    UserRole actor = UserRole.superAdmin,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <NewStaffAccount>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: CreateStaffAccountForm(
              key: ValueKey(size),
              actor: testUser('me', actor),
              wide: wide,
              onCreate: (d) async {
                sent.add(d);
                return testUser('new', d.role, name: d.name);
              },
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    return sent;
  }

  testWidgets('admin role: pick a scope → sent with the account', (
    tester,
  ) async {
    final sent = await pump(tester);
    expect(find.text('Managed by you'), findsOneWidget);

    await tester.tap(find.text('Admin'));
    await settle(tester);
    expect(find.text('Approval scope not set'), findsOneWidget);
    await tester.tap(find.text('Set approval scope'));
    await settle(tester);
    await tester.tap(find.text('Faculty').last);
    await settle(tester);
    await tapTextSafely(tester, 'Select faculty');
    await settle(tester);
    await tester.tap(find.text('Faculty of Computing').last);
    await settle(tester);
    await tester.tap(find.text('Save scope'));
    await settle(tester);
    expect(find.text('Faculty admin · Faculty of Computing'), findsOneWidget);
    expect(find.text('Change scope'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Sana Ahmed');
    await tester.enterText(fields.at(1), 'sana.ahmed@iub.edu.pk');
    await tester.enterText(fields.at(2), '3001234567');
    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await settle(tester);
    expect(sent.single.role, UserRole.admin);
    expect(sent.single.scope, const StaffScope(EventLevel.faculty, 'FOC'));
    expect(find.text('Admin account created'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scope is dropped for other roles; web + small: no overflow', (
    tester,
  ) async {
    final sent = await pump(tester, size: const Size(1440, 900), wide: true);
    await tester.tap(find.text('Super Admin'));
    await settle(tester);
    expect(find.text('Full access'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Second Boss');
    await tester.enterText(fields.at(1), 'boss2@gmail.com');
    await tester.enterText(fields.at(2), '3001234567');
    await tester.tap(find.text('Create Account'));
    await settle(tester);
    expect(sent.single.scope, isNull);
    expect(tester.takeException(), isNull);

    await pump(tester, size: const Size(320, 640));
    await tester.tap(find.text('Admin'));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin: organizer needs an in-scope roll email', (tester) async {
    final sent = await pump(tester, actor: UserRole.admin);
    expect(
      find.textContaining('Student email', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Their IUB roll-number email'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ali Raza');
    await tester.enterText(fields.at(1), 'ali.raza@gmail.com');
    await tester.enterText(fields.at(2), '3001234567');
    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await settle(tester);
    expect(find.textContaining('roll-number email (e.g.'), findsOneWidget);

    await tester.enterText(fields.at(1), 's23bcsf1m01001@iub.edu.pk');
    await tester.tap(find.text('Create Account'));
    await settle(tester);
    expect(
      find.text('This student is not in Department of Information Technology'),
      findsOneWidget,
    );
    expect(sent, isEmpty);

    await tester.enterText(fields.at(1), 's23binft1m01017@iub.edu.pk');
    await settle(tester, 3);
    expect(find.text('From the roll number'), findsOneWidget);
    expect(find.text('Department of Information Technology'), findsOneWidget);
    await tester.tap(find.text('Create Account'));
    await settle(tester);
    expect(sent.single.email, 's23binft1m01017@iub.edu.pk');
    expect(sent.single.role, UserRole.organizer);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Super Admin: volunteer on any email + typed department', (
    tester,
  ) async {
    final sent = await pump(tester);
    await tester.tap(find.text('Volunteer'));
    await settle(tester);
    expect(
      find.textContaining('Student email', findRichText: true),
      findsNothing,
    );
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Hina Volunteer');
    await tester.enterText(fields.at(1), 'hina.vol@gmail.com');
    await tester.enterText(fields.at(2), '3001234567');
    await tester.enterText(fields.at(3), 'Student Affairs Office');
    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await settle(tester);
    expect(sent.single.role, UserRole.volunteer);
    expect(sent.single.department, 'Student Affairs Office');
    expect(tester.takeException(), isNull);
  });

  testWidgets('department can be picked from the list', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Pick a department'));
    await settle(tester);
    await tester.tap(find.text('Department of Information Technology').last);
    await settle(tester);
    final field = tester.widget<TextFormField>(
      find.byType(TextFormField).at(3),
    );
    expect(field.controller?.text, 'Department of Information Technology');
  });
}
