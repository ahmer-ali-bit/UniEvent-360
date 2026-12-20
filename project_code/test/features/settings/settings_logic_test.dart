import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/features/settings/logic/settings_logic.dart';

/// M32 — System Settings maths.
void main() {
  const base = AppSettings();

  group('SettingField', () {
    test('reads and writes its own AppSettings field', () {
      for (final f in SettingField.values) {
        final v = f.min + 1;
        expect(f.of(f.apply(base, v)), v, reason: f.name);
      }
      expect(SettingField.maxTickets.of(base), 5);
      expect(SettingField.maxSeats.of(base), 2000);
    });

    test('defaults are inside every range', () {
      expect(SettingsLogic.validate(base), isEmpty);
    });

    test('format with unit', () {
      expect(SettingField.maxSeats.format(20000), '20,000 seats');
      expect(SettingField.waitlistOffer.format(10), '10 min');
    });
  });

  group('validation', () {
    test('typed numbers', () {
      const f = SettingField.maxTickets;
      expect(SettingsLogic.numberError(f, ''), 'Enter a number');
      expect(SettingsLogic.numberError(f, 'abc'), 'Enter a number');
      expect(SettingsLogic.numberError(f, '0'), 'Between 1 and 10');
      expect(SettingsLogic.numberError(f, '11'), 'Between 1 and 10');
      expect(SettingsLogic.numberError(f, ' 10 '), isNull);
    });

    test('every out-of-range field is reported', () {
      final bad = base.copyWith(
        waitlistOfferMinutes: 4,
        reservationHoldMinutes: 21,
        refundOptOutHours: 0,
      );
      expect(SettingsLogic.validate(bad).keys, {
        SettingField.waitlistOffer,
        SettingField.seatHold,
        SettingField.refundOptOut,
      });
    });

    test('reason', () {
      expect(SettingsLogic.reasonError(' abc '), contains('min 5'));
      expect(SettingsLogic.reasonError('Exam week'), isNull);
      expect(SettingsLogic.reasonError('x' * 201), 'At most 200 characters');
    });

    test('confirm words', () {
      expect(SettingsLogic.confirmWord(PaymentMode.live), 'LIVE');
      expect(SettingsLogic.confirmWord(PaymentMode.sandbox), 'SANDBOX');
    });
  });

  group('changes', () {
    final next = base.copyWith(
      paymentMode: PaymentMode.live,
      maintenanceMode: true,
      maxTicketsPerUserPerEvent: 3,
      criticalAlerts: false,
    );

    test('audit maps keep only the changed fields', () {
      final (old, now) = SettingsLogic.changes(base, next);
      expect(old, {
        'paymentMode': 'sandbox',
        'maintenanceMode': false,
        'maxTicketsPerUserPerEvent': 5,
        'criticalAlerts': true,
      });
      expect(now, {
        'paymentMode': 'live',
        'maintenanceMode': true,
        'maxTicketsPerUserPerEvent': 3,
        'criticalAlerts': false,
      });
      expect(SettingsLogic.changes(base, base).$2, isEmpty);
    });

    test('review lines in screen order', () {
      final lines = SettingsLogic.diff(base, next);
      expect(lines.map((c) => c.label), [
        'Payment mode',
        'Maintenance mode',
        'Max walk-in tickets per sale',
        'Critical alerts',
      ]);
      expect(lines.first.from, 'Sandbox (test)');
      expect(lines.first.to, 'Live');
      expect(lines[1].to, 'On');
      expect(lines[2].from, '5 tickets');
      expect(lines[2].to, '3 tickets');
    });

    test('registration reads Open / Closed', () {
      final c = SettingsLogic.diff(
        base,
        base.copyWith(registrationOpen: false),
      ).single;
      expect((c.label, c.from, c.to), ('Registration', 'Open', 'Closed'));
    });
  });

  test('criticalAlerts round-trips and defaults to on', () {
    expect(AppSettings.fromMap(const {}).criticalAlerts, isTrue);
    final off = base.copyWith(criticalAlerts: false);
    expect(AppSettings.fromMap(off.toMap()), off);
  });
}
