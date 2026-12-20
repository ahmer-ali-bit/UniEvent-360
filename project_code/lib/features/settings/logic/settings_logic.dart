import '../../../core/constants/enums.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/app_settings.dart';

/// M32 — one number setting: label, help text, allowed range and unit.
/// The same ranges are enforced by `firestore.rules`.
enum SettingField {
  maxTickets(
    'Max walk-in tickets per sale',
    'Most tickets one counter sale can issue. Online it is always one '
        'ticket per student.',
    1,
    10,
    'tickets',
  ),
  waitlistOffer(
    'Waitlist offer window',
    'Time a waitlisted user gets to book before the slot passes to the '
        'next person.',
    5,
    60,
    'min',
  ),
  feedbackWindow(
    'Feedback window',
    'Days after an event when attendees can rate it.',
    1,
    30,
    'days',
  ),
  seatHold(
    'Seat hold during payment',
    'How long seats stay reserved while a student pays.',
    5,
    20,
    'min',
  ),
  maxSeats(
    'Max seats per event',
    'Highest total seats an organizer can create for one event.',
    10,
    20000,
    'seats',
  ),
  refundOptOut(
    'Refund opt-out after postpone',
    'Hours students get to ask for a refund when an event is postponed.',
    1,
    168,
    'hours',
  );

  const SettingField(this.label, this.help, this.min, this.max, this.unit);

  final String label;
  final String help;
  final int min;
  final int max;
  final String unit;

  int of(AppSettings s) => switch (this) {
    maxTickets => s.maxTicketsPerUserPerEvent,
    waitlistOffer => s.waitlistOfferMinutes,
    feedbackWindow => s.feedbackWindowDays,
    seatHold => s.reservationHoldMinutes,
    maxSeats => s.maxEventCapacityDefault,
    refundOptOut => s.refundOptOutHours,
  };

  AppSettings apply(AppSettings s, int v) => switch (this) {
    maxTickets => s.copyWith(maxTicketsPerUserPerEvent: v),
    waitlistOffer => s.copyWith(waitlistOfferMinutes: v),
    feedbackWindow => s.copyWith(feedbackWindowDays: v),
    seatHold => s.copyWith(reservationHoldMinutes: v),
    maxSeats => s.copyWith(maxEventCapacityDefault: v),
    refundOptOut => s.copyWith(refundOptOutHours: v),
  };

  String format(int v) => '${Formatters.number(v)} $unit';
}

/// One line of the "Review changes" dialog.
class SettingChange {
  const SettingChange(this.label, this.from, this.to);

  final String label;
  final String from;
  final String to;
}

abstract final class SettingsLogic {
  static const reasonMin = 5;
  static const reasonMax = 200;

  /// Error for a typed number (null = valid).
  static String? numberError(SettingField f, String text) {
    final v = int.tryParse(text.trim());
    if (v == null) return 'Enter a number';
    return rangeError(f, v);
  }

  static String? rangeError(SettingField f, int v) =>
      v < f.min || v > f.max ? 'Between ${f.min} and ${f.max}' : null;

  /// Every out-of-range value of [s].
  static Map<SettingField, String> validate(AppSettings s) => {
    for (final f in SettingField.values) f: ?rangeError(f, f.of(s)),
  };

  static String? reasonError(String text) {
    final n = text.trim().length;
    if (n < reasonMin) {
      return 'Write a short reason (min $reasonMin characters)';
    }
    if (n > reasonMax) return 'At most $reasonMax characters';
    return null;
  }

  /// The word typed to confirm a payment mode switch.
  static String confirmWord(PaymentMode m) =>
      m == PaymentMode.live ? 'LIVE' : 'SANDBOX';

  /// Only the changed fields: (old values, new values) for the audit log.
  static (Map<String, Object?>, Map<String, Object?>) changes(
    AppSettings a,
    AppSettings b,
  ) {
    final x = a.toMap();
    final y = b.toMap();
    final keys = [
      for (final k in y.keys)
        if (x[k] != y[k]) k,
    ];
    return ({for (final k in keys) k: x[k]}, {for (final k in keys) k: y[k]});
  }

  /// Human lines for the review dialog, in screen order.
  static List<SettingChange> diff(AppSettings a, AppSettings b) {
    String on(bool v) => v ? 'On' : 'Off';
    return [
      if (a.paymentMode != b.paymentMode)
        SettingChange('Payment mode', a.paymentMode.label, b.paymentMode.label),
      if (a.registrationOpen != b.registrationOpen)
        SettingChange(
          'Registration',
          a.registrationOpen ? 'Open' : 'Closed',
          b.registrationOpen ? 'Open' : 'Closed',
        ),
      if (a.maintenanceMode != b.maintenanceMode)
        SettingChange(
          'Maintenance mode',
          on(a.maintenanceMode),
          on(b.maintenanceMode),
        ),
      for (final f in SettingField.values)
        if (f.of(a) != f.of(b))
          SettingChange(f.label, f.format(f.of(a)), f.format(f.of(b))),
      if (a.criticalAlerts != b.criticalAlerts)
        SettingChange(
          'Critical alerts',
          on(a.criticalAlerts),
          on(b.criticalAlerts),
        ),
    ];
  }
}
