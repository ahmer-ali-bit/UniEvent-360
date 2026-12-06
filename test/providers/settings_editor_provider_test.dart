import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/features/settings/logic/settings_logic.dart';
import 'package:unievent_360/providers/settings_editor_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/feedback_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/settings_fakes.dart';

/// M32 — the System Settings draft.
void main() {
  late FakeFirebaseFirestore db;
  late FakeSettings live;

  setUp(() async {
    db = await seedSettings();
    live = FakeSettings(settingsRepoOf(db));
  });

  SettingsEditorProvider make({bool signedIn = true}) => SettingsEditorProvider(
    auth: signedIn ? (FakeAuth()..signIn(settingsSuper)) : FakeAuth(),
    repository: settingsRepoOf(db),
    settings: live,
  );

  test('starts clean on the live settings', () {
    final p = make();
    expect(p.draft, live.settings);
    expect(p.dirty, isFalse);
    expect(p.canSave, isFalse);
    expect(p.textOf(SettingField.maxTickets), '5');
  });

  test('numbers: valid → draft, invalid → error, no save', () {
    final p = make();
    p.setNumber(SettingField.maxTickets, '3');
    expect(p.draft.maxTicketsPerUserPerEvent, 3);
    expect(p.changes.single.label, 'Max walk-in tickets per sale');
    expect(p.canSave, isTrue);

    p.setNumber(SettingField.seatHold, '45');
    expect(p.errors, {SettingField.seatHold: 'Between 5 and 20'});
    expect(p.draft.reservationHoldMinutes, 10, reason: 'draft untouched');
    expect(p.textOf(SettingField.seatHold), '45');
    expect(p.canSave, isFalse);

    p.setNumber(SettingField.seatHold, '');
    expect(p.errors[SettingField.seatHold], 'Enter a number');
    p.setNumber(SettingField.seatHold, '15');
    expect(p.errors, isEmpty);
    expect(p.changes, hasLength(2));
  });

  test('typing the saved value back is not a change', () {
    final p = make();
    p.setNumber(SettingField.maxTickets, '7');
    p.setNumber(SettingField.maxTickets, '5');
    expect(p.dirty, isFalse);
  });

  test('toggles, mode reason and discard', () {
    final p = make();
    p.setRegistration(false);
    p.setMaintenance(true);
    p.setCriticalAlerts(false);
    p.setMode(PaymentMode.live, reason: '  Final demo ');
    expect(p.reason, 'Final demo');
    expect(p.changes.map((c) => c.label), [
      'Payment mode',
      'Registration',
      'Maintenance mode',
      'Critical alerts',
    ]);
    final v = p.version;
    p.discard();
    expect(p.dirty, isFalse);
    expect(p.reason, isEmpty);
    expect(p.version, v + 1);
  });

  test('save: audited, then clean', () async {
    final p = make();
    p.setMode(PaymentMode.live);
    p.setNumber(SettingField.feedbackWindow, '14');
    await expectLater(p.save('abc'), throwsA(isA<AppException>()));
    await p.save('Final demo');
    expect(p.saving, isFalse);
    expect(p.dirty, isFalse);
    expect(p.base.paymentMode, PaymentMode.live);
    final app = await settingsDoc(db);
    expect(app['paymentMode'], 'live');
    expect(app['feedbackWindowDays'], 14);
    expect((await settingsLogs(db)).keys.toSet(), {
      'settingsChanged',
      'paymentModeChanged',
    });
  });

  test('signed out → permission error', () async {
    final p = make(signedIn: false);
    p.setRegistration(false);
    await expectLater(p.save('Exam week'), throwsA(isA<AppException>()));
  });

  test('a remote save while clean shows the new values', () {
    final p = make();
    final v = p.version;
    live.set(const AppSettings(maxTicketsPerUserPerEvent: 8));
    expect(p.draft.maxTicketsPerUserPerEvent, 8);
    expect(p.textOf(SettingField.maxTickets), '8');
    expect(p.version, v + 1);
    expect(p.remoteChanged, isFalse);
    expect(p.dirty, isFalse);
  });

  test('a remote save keeps unsaved edits on top', () {
    final p = make();
    p.setNumber(SettingField.feedbackWindow, '20');
    live.set(const AppSettings(maxTicketsPerUserPerEvent: 8));
    expect(p.remoteChanged, isTrue);
    expect(p.draft.maxTicketsPerUserPerEvent, 8, reason: 'their change');
    expect(p.draft.feedbackWindowDays, 20, reason: 'my edit');
    expect(p.changes.single.label, 'Feedback window');
    p.discard();
    expect(p.remoteChanged, isFalse);
    expect(p.draft.maxTicketsPerUserPerEvent, 8);
  });

  test('dispose stops listening', () {
    make().dispose();
    live.set(const AppSettings(maxTicketsPerUserPerEvent: 2));
  });
}
