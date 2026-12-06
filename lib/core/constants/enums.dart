/// All enums stored in Firestore. Each one has:
/// - `value`: the exact string saved in Firestore (never change these),
/// - `label`: a friendly English label for the UI,
/// - `fromValue(String?)`: safe parsing with a fallback (never throws).
library;

/// Common shape of every Firestore-backed enum.
abstract interface class ValueEnum {
  String get value;
  String get label;
}

/// Finds the enum whose `value` equals [value], otherwise returns [fallback].
T enumFromValue<T extends ValueEnum>(
  List<T> values,
  String? value,
  T fallback,
) {
  for (final e in values) {
    if (e.value == value) return e;
  }
  return fallback;
}

enum UserRole implements ValueEnum {
  student('student', 'Student', 0),
  volunteer('volunteer', 'Volunteer', 1),
  organizer('organizer', 'Organizer', 2),
  admin('admin', 'Admin', 3),
  superAdmin('superAdmin', 'Super Admin', 4);

  const UserRole(this.value, this.label, this.rank);
  @override
  final String value;
  @override
  final String label;

  /// Higher rank = more power (used for hierarchy checks).
  final int rank;

  static UserRole fromValue(String? v) => enumFromValue(values, v, student);
}

enum EventStatus implements ValueEnum {
  draft('draft', 'Draft'),
  pending('pending', 'Pending'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected'),
  postponed('postponed', 'Postponed'),
  cancelled('cancelled', 'Cancelled'),
  completed('completed', 'Completed');

  const EventStatus(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  /// Statuses that block a venue time slot (anti-clash).
  bool get holdsVenue =>
      this == pending || this == approved || this == postponed;

  /// Statuses visible to students in discovery.
  bool get isPublic =>
      this == approved || this == postponed || this == completed;

  static EventStatus fromValue(String? v) => enumFromValue(values, v, draft);
}

enum EventLevel implements ValueEnum {
  university('university', 'University'),
  faculty('faculty', 'Faculty'),
  department('department', 'Department');

  const EventLevel(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static EventLevel fromValue(String? v) =>
      enumFromValue(values, v, university);
}

enum TicketMode implements ValueEnum {
  simple('simple', 'Simple'),
  tiers('tiers', 'Tiers');

  const TicketMode(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static TicketMode fromValue(String? v) => enumFromValue(values, v, simple);
}

enum BookingMode implements ValueEnum {
  online('online', 'Online only'),
  physical('physical', 'At venue only'),
  both('both', 'Online + at venue');

  const BookingMode(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  bool get allowsOnline => this != physical;
  bool get allowsWalkIn => this != online;

  static BookingMode fromValue(String? v) => enumFromValue(values, v, both);
}

enum BookingStatus implements ValueEnum {
  reserved('reserved', 'Reserved'),

  /// Live mode: proof sent, the organizer is checking the payment.
  pending('pending', 'Verifying payment'),
  confirmed('confirmed', 'Confirmed'),

  /// Live mode: the organizer could not find the payment.
  rejected('rejected', 'Payment rejected'),
  cancelled('cancelled', 'Cancelled'),
  refunded('refunded', 'Refunded'),
  expired('expired', 'Expired');

  const BookingStatus(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static BookingStatus fromValue(String? v) =>
      enumFromValue(values, v, reserved);
}

enum BookingChannel implements ValueEnum {
  online('online', 'Online'),
  walkIn('walkIn', 'Walk-in');

  const BookingChannel(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static BookingChannel fromValue(String? v) =>
      enumFromValue(values, v, online);
}

enum PaymentMethod implements ValueEnum {
  jazzcash('jazzcash', 'JazzCash'),
  easypaisa('easypaisa', 'EasyPaisa'),
  card('card', 'Debit / Credit Card'),
  bank('bank', 'Bank transfer'),
  sandbox('sandbox', 'Sandbox'),
  cash('cash', 'Cash'),
  free('free', 'Free');

  const PaymentMethod(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static PaymentMethod fromValue(String? v) =>
      enumFromValue(values, v, sandbox);
}

enum PaymentMode implements ValueEnum {
  sandbox('sandbox', 'Sandbox (test)'),
  live('live', 'Live'),
  offline('offline', 'Offline (cash / free)');

  const PaymentMode(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static PaymentMode fromValue(String? v) => enumFromValue(values, v, sandbox);
}

enum PricingType implements ValueEnum {
  student('student', 'Student price'),
  outsider('outsider', 'Outsider price');

  const PricingType(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static PricingType fromValue(String? v) => enumFromValue(values, v, outsider);
}

enum TicketStatus implements ValueEnum {
  active('active', 'Active'),
  used('used', 'Used'),
  cancelled('cancelled', 'Cancelled'),
  refunded('refunded', 'Refunded');

  const TicketStatus(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static TicketStatus fromValue(String? v) => enumFromValue(values, v, active);
}

enum ScanResult implements ValueEnum {
  valid('valid', 'Valid'),
  fake('fake', 'Fake ticket'),
  tampered('tampered', 'Tampered QR'),
  wrongEvent('wrongEvent', 'Wrong event'),
  alreadyScanned('alreadyScanned', 'Already scanned'),

  /// M15 — the ticket was refunded / cancelled before the gate.
  cancelled('cancelled', 'Ticket cancelled');

  const ScanResult(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  bool get isValid => this == valid;

  static ScanResult fromValue(String? v) => enumFromValue(values, v, fake);
}

enum WaitlistStatus implements ValueEnum {
  waiting('waiting', 'Waiting'),
  offered('offered', 'Offered'),
  converted('converted', 'Converted'),
  expired('expired', 'Expired'),
  left('left', 'Left');

  const WaitlistStatus(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static WaitlistStatus fromValue(String? v) =>
      enumFromValue(values, v, waiting);
}

/// Filter chips of the Notification Center (M03). "Rewards" from the design
/// is replaced by "Reminders" (the points system was removed).
enum NotificationCategory implements ValueEnum {
  bookings('bookings', 'Bookings'),
  events('events', 'Events'),
  reminders('reminders', 'Reminders'),
  system('system', 'System');

  const NotificationCategory(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static NotificationCategory fromValue(String? v) =>
      enumFromValue(values, v, system);
}

enum PendingChangeType implements ValueEnum {
  postpone('postpone', 'Postpone'),
  cancel('cancel', 'Cancel');

  const PendingChangeType(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static PendingChangeType fromValue(String? v) =>
      enumFromValue(values, v, postpone);
}

enum AuditAction implements ValueEnum {
  roleChanged('roleChanged', 'Role changed'),
  userDeactivated('userDeactivated', 'User deactivated'),
  userReactivated('userReactivated', 'User reactivated'),
  accountCreated('accountCreated', 'Account created'),
  eventApproved('eventApproved', 'Event approved'),
  eventRejected('eventRejected', 'Event rejected'),
  postponeApproved('postponeApproved', 'Postpone approved'),
  cancelApproved('cancelApproved', 'Cancellation approved'),
  changeDeclined('changeDeclined', 'Change request declined'),
  eventCompleted('eventCompleted', 'Event completed'),
  refundProcessed('refundProcessed', 'Refund processed'),
  bookingCancelled('bookingCancelled', 'Booking cancelled'),
  venueCreated('venueCreated', 'Venue created'),
  venueUpdated('venueUpdated', 'Venue updated'),
  venueDeactivated('venueDeactivated', 'Venue deactivated'),
  settingsChanged('settingsChanged', 'Settings changed'),
  paymentModeChanged('paymentModeChanged', 'Payment mode changed'),
  reportExported('reportExported', 'Report exported');

  const AuditAction(this.value, this.label);
  @override
  final String value;
  @override
  final String label;

  static AuditAction fromValue(String? v) =>
      enumFromValue(values, v, settingsChanged);
}
