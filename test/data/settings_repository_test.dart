import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/app_settings.dart';

import '../helpers/feedback_fakes.dart';
import '../helpers/settings_fakes.dart';

/// M32 — SettingsRepository.update: one batch, changed fields only.
void main() {
  const base = AppSettings();

  test('saves both docs + one audit log with only the changes', () async {
    final db = await seedSettings();
    await db.doc(FirestorePaths.settingsApp).update({'legacy': 1});
    final next = base.copyWith(
      registrationOpen: false,
      maxTicketsPerUserPerEvent: 3,
    );
    await settingsRepoOf(
      db,
    ).update(next, settingsActor, previous: base, reason: 'Exam week');

    final app = await settingsDoc(db);
    expect(app['registrationOpen'], isFalse);
    expect(app['maxTicketsPerUserPerEvent'], 3);
    expect(app['criticalAlerts'], isTrue);
    expect(app['updatedBy'], 'sa');
    expect(app.containsKey('updatedAt'), isTrue);
    expect(app.containsKey('legacy'), isFalse, reason: 'whole doc replaced');
    expect(await settingsDoc(db, FirestorePaths.settingsPublic), {
      'registrationOpen': false,
      'maintenanceMode': false,
    });

    final logs = await settingsLogs(db);
    expect(logs.keys, ['settingsChanged']);
    final log = logs['settingsChanged']!;
    expect(log['oldValue'], {
      'registrationOpen': true,
      'maxTicketsPerUserPerEvent': 5,
    });
    expect(log['newValue'], {
      'registrationOpen': false,
      'maxTicketsPerUserPerEvent': 3,
    });
    expect(log['reason'], 'Exam week');
    expect(log['actorRole'], 'superAdmin');
  });

  test('a payment mode switch gets its own log', () async {
    final db = await seedSettings();
    await settingsRepoOf(db).update(
      base.copyWith(paymentMode: PaymentMode.live),
      settingsActor,
      previous: base,
      reason: 'Final demo',
    );
    final logs = await settingsLogs(db);
    expect(logs.keys.toSet(), {'settingsChanged', 'paymentModeChanged'});
    expect(logs['paymentModeChanged']!['oldValue'], 'sandbox');
    expect(logs['paymentModeChanged']!['newValue'], 'live');
    expect((await settingsDoc(db))['paymentMode'], 'live');
  });

  test('nothing changed → nothing written', () async {
    final db = await seedSettings();
    await settingsRepoOf(db).update(base, settingsActor, previous: base);
    expect(await settingsLogs(db), isEmpty);
    expect((await settingsDoc(db)).containsKey('updatedBy'), isFalse);
  });

  test('an out-of-range value is refused before writing', () async {
    final db = await seedSettings();
    await expectLater(
      settingsRepoOf(db).update(
        base.copyWith(feedbackWindowDays: 31),
        settingsActor,
        previous: base,
      ),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Feedback window: Between 1 and 30',
        ),
      ),
    );
    expect(await settingsLogs(db), isEmpty);
  });
}
