/// Every Firestore collection / document path in one place (Context Section 8).
/// Never type a path string anywhere else in the app.
abstract final class FirestorePaths {
  // ---------- users ----------
  static const String users = 'users';
  static String user(String uid) => 'users/$uid';
  static String userBookmarks(String uid) => 'users/$uid/bookmarks';
  static String bookmark(String uid, String eventId) =>
      'users/$uid/bookmarks/$eventId';

  /// Uniqueness locks (document id = value).
  static const String rollNumbers = 'rollNumbers';
  static String rollNumber(String rollUpper) => 'rollNumbers/$rollUpper';

  // ---------- settings ----------
  static const String settingsApp = 'settings/app';
  static const String settingsPublic = 'settings/public';

  // ---------- venues ----------
  static const String venues = 'venues';
  static String venue(String venueId) => 'venues/$venueId';
  static const String venueSchedules = 'venueSchedules';

  /// Anti-clash lock doc for one venue on one PKT day (`dayKey` = yyyyMMdd).
  static String venueSchedule(String venueId, String dayKey) =>
      'venueSchedules/${venueId}_$dayKey';

  // ---------- events ----------
  static const String events = 'events';
  static String event(String eventId) => 'events/$eventId';
  static String eventInventory(String eventId) => 'events/$eventId/inventory';
  static String inventoryTier(String eventId, String tierId) =>
      'events/$eventId/inventory/$tierId';
  static String eventLiveStats(String eventId) => 'events/$eventId/stats/live';

  /// Public seat hold of one student (doc id = uid, no personal data).
  static String eventHolds(String eventId) => 'events/$eventId/holds';
  static String hold(String eventId, String uid) =>
      'events/$eventId/holds/$uid';
  static String eventWaitlist(String eventId) => 'events/$eventId/waitlist';
  static String waitlistEntry(String eventId, String uid) =>
      'events/$eventId/waitlist/$uid';
  static String eventFeedback(String eventId) => 'events/$eventId/feedback';
  static String feedback(String eventId, String uid) =>
      'events/$eventId/feedback/$uid';
  static String eventQuestions(String eventId) => 'events/$eventId/questions';
  static String question(String eventId, String qid) =>
      'events/$eventId/questions/$qid';
  static String questionReplies(String eventId, String qid) =>
      'events/$eventId/questions/$qid/replies';

  /// M12 — my ask counter for the hourly limit (doc id = uid).
  static String qaUser(String eventId, String uid) =>
      'events/$eventId/qaUsers/$uid';

  /// M23 — the pinned question ids (max 3) of an event.
  static String qaPins(String eventId) => 'events/$eventId/qaMeta/pins';
  static String reply(String eventId, String qid, String rid) =>
      'events/$eventId/questions/$qid/replies/$rid';

  // ---------- bookings / tickets / scans ----------
  static const String bookings = 'bookings';
  static String booking(String bookingId) => 'bookings/$bookingId';
  static const String tickets = 'tickets';
  static String ticket(String ticketId) => 'tickets/$ticketId';
  static const String scans = 'scans';

  // ---------- payments (M07) ----------
  /// `{method}_{TID}` — one wallet / bank transaction ID pays once.
  static String paymentRef(String key) => 'paymentRefs/$key';

  /// Organizer's receiving wallets / bank account (doc id = organizer uid).
  static String payoutAccount(String organizerId) =>
      'payoutAccounts/$organizerId';

  // ---------- notifications ----------
  static const String notifications = 'notifications';
  static String notification(String id) => 'notifications/$id';

  // ---------- support chat (M02) ----------
  /// One thread per user: `supportChats/{uid}` + `messages` sub-collection.
  static const String supportChats = 'supportChats';
  static String supportChat(String uid) => 'supportChats/$uid';
  static String supportMessages(String uid) => 'supportChats/$uid/messages';

  // ---------- volunteers ----------
  static const String volunteerAssignments = 'volunteerAssignments';
  static String volunteerAssignment(String eventId, String uid) =>
      'volunteerAssignments/${eventId}_$uid';
  static const String dutyLogs = 'dutyLogs';

  // ---------- audit & stats ----------
  static const String auditLogs = 'auditLogs';
  static const String stats = 'stats';
  static const String statsGlobal = 'stats/global';
  static String statsDaily(String dayKey) => 'stats/daily_$dayKey';
  static String statsMonthly(String monthKey) => 'stats/monthly_$monthKey';
}
