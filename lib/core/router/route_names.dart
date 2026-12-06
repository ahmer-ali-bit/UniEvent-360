import '../constants/enums.dart';

/// Every route path in the app (Context Section 9).
///
/// Use the constants for fixed paths and the helper methods for paths with
/// ids, e.g. `context.push(RouteNames.event(id))`. Never type paths by hand.
abstract final class RouteNames {
  // ── Auth & system ──────────────────────────────────────────────
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const register = '/register';
  static const verifyEmail = '/verify-email';
  static const forgotPassword = '/forgot-password';
  static const resetLinkSent = '/reset-link-sent';
  static const completeProfile = '/complete-profile';

  /// M29 — staff account created by an Admin: set own password first.
  static const setPassword = '/set-password';
  static const blocked = '/blocked';
  static const maintenance = '/maintenance';

  // ── Student shell (/s) ─────────────────────────────────────────
  static const studentHome = '/s/home';
  static const studentExplore = '/s/explore';
  static const studentTickets = '/s/tickets';
  static const studentBookmarks = '/s/bookmarks';
  static const studentProfile = '/s/profile';

  // ── Volunteer shell (/v) ───────────────────────────────────────
  static const volunteerScanner = '/v/scanner';
  static const volunteerAttendance = '/v/attendance';
  static const volunteerDuty = '/v/duty';
  static const volunteerProfile = '/v/profile';

  // ── Organizer shell (/o) ───────────────────────────────────────
  static const organizerDashboard = '/o/dashboard';
  static const organizerCreate = '/o/create';
  static const organizerBookings = '/o/bookings';
  static const organizerPayoutAccounts = '/o/payout-accounts';
  static const organizerPayments = '/o/payments';
  static const organizerReports = '/o/reports';
  static const organizerProfile = '/o/profile';

  // ── Admin shell (/a) ───────────────────────────────────────────
  static const adminDashboard = '/a/dashboard';
  static const adminApprovals = '/a/approvals';
  static const adminVenues = '/a/venues';
  static const adminUsers = '/a/users';
  static const adminProfile = '/a/profile';

  // ── Super Admin shell (/x) ─────────────────────────────────────
  static const superOverview = '/x/overview';
  static const superUsers = '/x/users';
  static const superApprovals = '/x/approvals';
  static const superAudit = '/x/audit';
  static const superSettings = '/x/settings';
  static const superAdminScopes = '/x/admin-scopes';

  // ── System tools (/system) — Admin AND Super Admin ─────────────
  // Super Admin also has Audit / Settings as tabs; Admin opens
  // the same screens from here (sidebar "SYSTEM" section, rail menu,
  // profile page). The route guard blocks everyone below Admin.
  static const systemPrefix = '/system/';
  static const systemSettings = '/system/settings';
  static const systemAudit = '/system/audit';
  static const systemAnalytics = '/system/analytics';
  static const systemReportsExport = '/system/reports-export';

  /// M02 — Support Inbox (all users' Live Chats + issue reports).
  static const systemSupport = '/system/support';

  // ── Shared (pushed on top of the shell) ────────────────────────
  static const notifications = '/notifications';
  static const editProfile = '/profile/edit';

  /// "My profile" as a pushed page — for roles WITHOUT a Profile tab
  /// (Super Admin) and for profile links on tablet/web menus.
  static const me = '/me';
  static const settings = '/settings';
  static const interests = '/interests';
  static const changePassword = '/change-password';
  static const help = '/help';
  static const helpContact = '/help/contact';
  static const helpChat = '/help/chat';
  static const helpReport = '/help/report';
  static const deleteAccount = '/delete-account';
  static const search = '/search';
  static const waitlist = '/waitlist';
  static const certificates = '/certificates';
  static const volunteerHistory = '/v/history';
  static const organizerNewEvent = '/o/event/new';
  static const organizerDrafts = '/o/drafts';
  static const adminOrganizers = '/a/organizers';
  static const adminNewVenue = '/a/venue/new';
  static const adminAnalytics = '/a/analytics';

  /// M04 — pick a point on the map (M27 Add/Edit Venue). Pass the
  /// current `PickedLocation` as `extra`; pops the new one.
  static const mapPicker = '/map-picker';

  /// Debug-only widget gallery (not registered in release builds).
  static const devGallery = '/dev/gallery';

  // ── Path patterns with parameters (used by the router) ─────────
  static const venueMapPattern = '/venue-map/:venueId';
  static const eventPattern = '/event/:id';
  static const eventGalleryPattern = '/event/:id/gallery';
  static const speakerPattern = '/event/:id/speaker/:sid';
  static const eventQaPattern = '/event/:id/qa';
  static const eventBookPattern = '/event/:id/book';
  static const paymentPattern = '/payment/:bookingId';
  static const paymentResultPattern = '/payment-result/:bookingId';
  static const bookingPattern = '/booking/:bookingId';
  static const ticketPattern = '/ticket/:ticketId';
  static const feedbackPattern = '/feedback/:eventId';
  static const certificatePattern = '/certificate/:ticketId';
  static const volunteerScanPattern = '/v/scan/:eventId';
  static const organizerEditEventPattern = '/o/event/:id/edit';
  static const organizerPreviewPattern = '/o/event/:id/preview';
  static const organizerStatusPattern = '/o/event/:id/status';
  static const organizerInventoryPattern = '/o/event/:id/inventory';
  static const organizerEventBookingsPattern = '/o/event/:id/bookings';
  static const organizerWalkInPattern = '/o/event/:id/walk-in';
  static const organizerRefundPattern = '/o/booking/:bookingId/refund';
  static const organizerVolunteersPattern = '/o/event/:id/volunteers';
  static const organizerAssignmentPattern = '/o/volunteer/:assignmentId';
  static const organizerPostponePattern = '/o/event/:id/postpone';
  static const organizerCancelPattern = '/o/event/:id/cancel';
  static const organizerQaPattern = '/o/event/:id/qa';
  static const organizerReportPattern = '/o/event/:id/report';
  static const adminReviewPattern = '/a/review/:eventId';

  /// M23 — Admin / Super Admin moderate any event's Q&A.
  static const adminQaPattern = '/a/review/:eventId/qa';
  static const adminEditVenuePattern = '/a/venue/:id/edit';
  static const adminReportPattern = '/a/report/:metric';
  static const systemUserActivityPattern = '/system/user/:uid/activity';
  static const systemSupportChatPattern = '/system/support/:chatId';

  // ── Helpers that build real paths ──────────────────────────────
  static String venueMap(String venueId, {String? eventId}) => eventId == null
      ? '/venue-map/$venueId'
      : '/venue-map/$venueId?eventId=${Uri.encodeQueryComponent(eventId)}';

  /// Map of an event's own pin (no venue in the database).
  static const eventPlace = 'event-place';
  static String eventPlaceMap(String eventId) =>
      venueMap(eventPlace, eventId: eventId);
  static String event(String id) => '/event/$id';
  static String eventGallery(String id, {int index = 0}) =>
      index <= 0 ? '/event/$id/gallery' : '/event/$id/gallery?index=$index';
  static String speaker(String id, String sid) => '/event/$id/speaker/$sid';
  static String eventQa(String id) => '/event/$id/qa';
  static String eventBook(String id) => '/event/$id/book';
  static String payment(String bookingId) => '/payment/$bookingId';
  static String paymentResult(String bookingId) => '/payment-result/$bookingId';
  static String booking(String bookingId) => '/booking/$bookingId';
  static String ticket(String ticketId) => '/ticket/$ticketId';
  static String feedback(String eventId) => '/feedback/$eventId';
  static String certificate(String ticketId) => '/certificate/$ticketId';
  static String volunteerScan(String eventId) => '/v/scan/$eventId';
  static String organizerEditEvent(String id) => '/o/event/$id/edit';
  static String organizerPreview(String id) => '/o/event/$id/preview';
  static String organizerStatus(String id) => '/o/event/$id/status';
  static String organizerInventory(String id) => '/o/event/$id/inventory';
  static String organizerEventBookings(String id) => '/o/event/$id/bookings';
  static String organizerWalkIn(String id) => '/o/event/$id/walk-in';
  static String organizerRefund(String bookingId) =>
      '/o/booking/$bookingId/refund';
  static String organizerVolunteers(String id) => '/o/event/$id/volunteers';
  static String organizerAssignment(String assignmentId) =>
      '/o/volunteer/$assignmentId';
  static String organizerPostpone(String id) => '/o/event/$id/postpone';
  static String organizerCancel(String id) => '/o/event/$id/cancel';
  static String organizerQa(String id) => '/o/event/$id/qa';
  static String organizerReport(String id) => '/o/event/$id/report';
  static String adminReview(String eventId) => '/a/review/$eventId';
  static String adminQa(String eventId) => '/a/review/$eventId/qa';
  static String adminEditVenue(String id) => '/a/venue/$id/edit';
  static String adminReport(String metric) => '/a/report/$metric';
  static String systemUserActivity(String uid) => '/system/user/$uid/activity';
  static String systemSupportChat(String chatId) => '/system/support/$chatId';

  // ── Groups used by the route guard ─────────────────────────────
  /// Pages a signed-OUT person may open.
  static const Set<String> publicRoutes = {
    onboarding,
    login,
    register,
    forgotPassword,
    resetLinkSent,
  };

  /// The "first tab" each role lands on.
  static String homeFor(UserRole role) => switch (role) {
    UserRole.student => studentHome,
    UserRole.volunteer => volunteerScanner,
    UserRole.organizer => organizerDashboard,
    UserRole.admin => adminDashboard,
    UserRole.superAdmin => superOverview,
  };

  /// The private path prefix of each role ("/s/", "/v/", ...).
  static String prefixFor(UserRole role) => switch (role) {
    UserRole.student => '/s/',
    UserRole.volunteer => '/v/',
    UserRole.organizer => '/o/',
    UserRole.admin => '/a/',
    UserRole.superAdmin => '/x/',
  };

  /// Review Event is shared by Admin and Super Admin.
  static const _reviewPrefix = '/a/review/';

  /// True for `/system/...` pages and Review Event (Admin + Super Admin
  /// only).
  static bool isSystemPath(String path) =>
      path.startsWith(systemPrefix) || path.startsWith(_reviewPrefix);

  /// Which role owns [path], or null for shared/public paths.
  static UserRole? ownerOf(String path) {
    if (path.startsWith(_reviewPrefix)) return null;
    for (final role in UserRole.values) {
      if (path.startsWith(prefixFor(role))) return role;
    }
    return null;
  }
}
