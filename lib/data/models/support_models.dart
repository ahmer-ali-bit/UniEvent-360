import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import 'model_utils.dart';

/// What one chat message carries.
enum SupportMessageType {
  text('text'),
  image('image'),
  location('location'),

  /// Structured "Report an Issue" form (category + description).
  report('report'),

  /// Grey centre line written by staff, e.g. "Marked as resolved".
  system('system');

  const SupportMessageType(this.value);
  final String value;

  static SupportMessageType fromValue(String? v) => values.firstWhere(
    (t) => t.value == v,
    orElse: () => SupportMessageType.text,
  );
}

/// Open = waiting for / talking with support. Resolved = closed by staff
/// (a new message from the user opens it again automatically).
enum SupportChatStatus {
  open('open', 'Open'),
  resolved('resolved', 'Resolved');

  const SupportChatStatus(this.value, this.label);
  final String value;
  final String label;

  static SupportChatStatus fromValue(String? v) =>
      v == 'resolved' ? SupportChatStatus.resolved : SupportChatStatus.open;
}

/// Categories of the "Report an Issue" form.
enum IssueCategory {
  bug('bug', 'App bug'),
  booking('booking', 'Booking / ticket'),
  payment('payment', 'Payment'),
  account('account', 'Account / login'),
  event('event', 'Event content'),
  other('other', 'Something else');

  const IssueCategory(this.value, this.label);
  final String value;
  final String label;

  static IssueCategory fromValue(String? v) =>
      values.firstWhere((c) => c.value == v, orElse: () => IssueCategory.other);
}

/// `supportChats/{uid}` — ONE support thread per user (doc id = user uid).
///
/// The summary fields (last message, unread counters) live on this doc so
/// the admin inbox shows every conversation with ONE query — no need to
/// read the messages (cheap on the free Spark plan).
class SupportChat extends Equatable {
  const SupportChat({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.userRole,
    this.userPhoto,
    this.status = SupportChatStatus.open,
    this.lastMessage = '',
    this.lastType = SupportMessageType.text,
    this.lastFromStaff = false,
    this.lastMessageAt,
    this.unreadForUser = 0,
    this.unreadForStaff = 0,
    this.staffName,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String userName;
  final String userEmail;

  /// Role value (`student`, `organizer`…) — shown as a badge to staff.
  final String userRole;
  final String? userPhoto;
  final SupportChatStatus status;

  /// Short preview, e.g. "📷 Photo" or the first 120 chars of the text.
  final String lastMessage;
  final SupportMessageType lastType;
  final bool lastFromStaff;
  final DateTime? lastMessageAt;

  /// Messages the user has not seen yet (staff replies).
  final int unreadForUser;

  /// Messages staff have not seen yet (user messages).
  final int unreadForStaff;

  /// Last staff member who replied (shown to the user as the agent name).
  final String? staffName;
  final DateTime? createdAt;

  bool get isOpen => status == SupportChatStatus.open;
  bool get isResolved => status == SupportChatStatus.resolved;

  factory SupportChat.fromMap(Map<String, dynamic> m, String id) => SupportChat(
    id: id,
    userId: Fx.str(m['userId'], id),
    userName: Fx.str(m['userName'], 'User'),
    userEmail: Fx.str(m['userEmail']),
    userRole: Fx.str(m['userRole'], 'student'),
    userPhoto: Fx.strOrNull(m['userPhoto']),
    status: SupportChatStatus.fromValue(Fx.strOrNull(m['status'])),
    lastMessage: Fx.str(m['lastMessage']),
    lastType: SupportMessageType.fromValue(Fx.strOrNull(m['lastType'])),
    lastFromStaff: Fx.boolean(m['lastFromStaff']),
    lastMessageAt: Fx.dateOrNull(m['lastMessageAt']),
    unreadForUser: Fx.integer(m['unreadForUser']),
    unreadForStaff: Fx.integer(m['unreadForStaff']),
    staffName: Fx.strOrNull(m['staffName']),
    createdAt: Fx.dateOrNull(m['createdAt']),
  );

  factory SupportChat.fromSnap(DocumentSnapshot<Map<String, dynamic>> s) =>
      SupportChat.fromMap(s.data() ?? const {}, s.id);

  SupportChat copyWith({
    String? userName,
    String? userPhoto,
    SupportChatStatus? status,
    String? lastMessage,
    SupportMessageType? lastType,
    bool? lastFromStaff,
    DateTime? lastMessageAt,
    int? unreadForUser,
    int? unreadForStaff,
    String? staffName,
  }) => SupportChat(
    id: id,
    userId: userId,
    userName: userName ?? this.userName,
    userEmail: userEmail,
    userRole: userRole,
    userPhoto: userPhoto ?? this.userPhoto,
    status: status ?? this.status,
    lastMessage: lastMessage ?? this.lastMessage,
    lastType: lastType ?? this.lastType,
    lastFromStaff: lastFromStaff ?? this.lastFromStaff,
    lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    unreadForUser: unreadForUser ?? this.unreadForUser,
    unreadForStaff: unreadForStaff ?? this.unreadForStaff,
    staffName: staffName ?? this.staffName,
    createdAt: createdAt,
  );

  @override
  List<Object?> get props => [
    id,
    userId,
    userName,
    userEmail,
    userRole,
    userPhoto,
    status,
    lastMessage,
    lastType,
    lastFromStaff,
    lastMessageAt,
    unreadForUser,
    unreadForStaff,
    staffName,
    createdAt,
  ];
}

/// `supportChats/{uid}/messages/{id}` — one chat bubble. Never edited or
/// deleted (rules), so the history is trustworthy.
class SupportMessage extends Equatable {
  const SupportMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.fromStaff,
    required this.type,
    required this.createdAt,
    this.text = '',
    this.imageUrl,
    this.lat,
    this.lng,
    this.category,
    this.pending = false,
  });

  final String id;
  final String senderId;
  final String senderName;
  final bool fromStaff;
  final SupportMessageType type;

  /// Message text / caption / report description / system line.
  final String text;
  final String? imageUrl;
  final double? lat;
  final double? lng;

  /// Report category (only for [SupportMessageType.report]).
  final IssueCategory? category;
  final DateTime createdAt;

  /// Still on this device only (offline / not confirmed by the server).
  final bool pending;

  bool get hasLocation => lat != null && lng != null;

  factory SupportMessage.fromMap(
    Map<String, dynamic> m,
    String id, {
    bool pending = false,
  }) {
    final type = SupportMessageType.fromValue(Fx.strOrNull(m['type']));
    return SupportMessage(
      id: id,
      senderId: Fx.str(m['senderId']),
      senderName: Fx.str(m['senderName']),
      fromStaff: Fx.boolean(m['fromStaff']),
      type: type,
      text: Fx.str(m['text']),
      imageUrl: Fx.strOrNull(m['imageUrl']),
      lat: Fx.dblOrNull(m['lat']),
      lng: Fx.dblOrNull(m['lng']),
      category: type == SupportMessageType.report
          ? IssueCategory.fromValue(Fx.strOrNull(m['category']))
          : null,
      createdAt: Fx.date(m['createdAt']),
      pending: pending,
    );
  }

  /// A message still waiting for the server has no `createdAt` yet →
  /// [Fx.date] shows it as "now" (and [pending] = true → clock icon).
  factory SupportMessage.fromSnap(DocumentSnapshot<Map<String, dynamic>> s) =>
      SupportMessage.fromMap(
        s.data() ?? const {},
        s.id,
        pending: s.metadata.hasPendingWrites,
      );

  /// Firestore body for a NEW message (server time, exact rule keys).
  Map<String, dynamic> toCreateMap() => {
    'senderId': senderId,
    'senderName': senderName,
    'fromStaff': fromStaff,
    'type': type.value,
    'text': text,
    'imageUrl': imageUrl,
    'lat': lat,
    'lng': lng,
    'category': category?.value,
    'createdAt': FieldValue.serverTimestamp(),
  };

  SupportMessage copyWith({String? id, bool? pending, DateTime? createdAt}) =>
      SupportMessage(
        id: id ?? this.id,
        senderId: senderId,
        senderName: senderName,
        fromStaff: fromStaff,
        type: type,
        text: text,
        imageUrl: imageUrl,
        lat: lat,
        lng: lng,
        category: category,
        createdAt: createdAt ?? this.createdAt,
        pending: pending ?? this.pending,
      );

  @override
  List<Object?> get props => [
    id,
    senderId,
    senderName,
    fromStaff,
    type,
    text,
    imageUrl,
    lat,
    lng,
    category,
    createdAt,
    pending,
  ];
}
