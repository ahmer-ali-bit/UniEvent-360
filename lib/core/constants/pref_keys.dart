/// Keys for values saved on the device (shared_preferences).
/// One place for all keys = no typos, no clashes.
abstract final class PrefKeys {
  /// True once the user has finished or skipped onboarding.
  static const String onboardingDone = 'onboarding_done';

  /// M03 — newest notification time already shown as a popup (per user).
  static String notifLastSeen(String uid) => 'notif_last_seen_$uid';

  /// M03 — the friendly "Allow notifications?" dialog was shown once.
  static const String notifPermissionAsked = 'notif_permission_asked';

  /// M03 — scheduled reminders (to list them in the Notification Center).
  static const String reminderLog = 'notif_reminder_log';

  /// M04 — upcoming confirmed tickets (JSON) for Leave Now.
  static const String leaveNowTrips = 'leave_now_trips';

  /// M04 — event ids whose leave-now alert was already shown.
  static const String leaveNowAlerted = 'leave_now_alerted';

  /// M04 — map style ("street" / "satellite").
  static const String mapStyle = 'map_style';

  /// M04 — spoken navigation on/off.
  static const String navVoice = 'nav_voice';

  /// M04 — last places confirmed in the Map Picker (JSON list).
  static const String mapRecentPlaces = 'map_recent_places';

  /// M21 — gates an organizer set up for one event (string list).
  static String eventGates(String eventId) => 'event_gates_$eventId';
}
