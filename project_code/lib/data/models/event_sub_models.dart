import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import 'model_utils.dart';

/// `events/{id}/inventory/{tierId}` — live seat counts for one tier.
class InventoryModel extends Equatable {
  const InventoryModel({
    required this.tierId,
    required this.name,
    this.capacity = 0,
    this.sold = 0,
    this.onlineSold = 0,
    this.walkInSold = 0,
    this.heldForWaitlist = 0,
    this.updatedAt,
  });

  final String tierId;
  final String name;
  final int capacity;
  final int sold;
  final int onlineSold;
  final int walkInSold;
  final int heldForWaitlist;
  final DateTime? updatedAt;

  /// Seats a new buyer can take right now (never negative).
  int get available {
    final left = capacity - sold - heldForWaitlist;
    return left < 0 ? 0 : left;
  }

  bool get isSoldOut => available == 0;
  double get soldRatio =>
      capacity == 0 ? 0 : (sold / capacity).clamp(0, 1).toDouble();

  factory InventoryModel.fromMap(Map<String, dynamic> m, String id) =>
      InventoryModel(
        tierId: id,
        name: Fx.str(m['name'], 'General'),
        capacity: Fx.integer(m['capacity']),
        sold: Fx.integer(m['sold']),
        onlineSold: Fx.integer(m['onlineSold']),
        walkInSold: Fx.integer(m['walkInSold']),
        heldForWaitlist: Fx.integer(m['heldForWaitlist']),
        updatedAt: Fx.dateOrNull(m['updatedAt']),
      );

  Map<String, dynamic> toMap() => {
    'tierId': tierId,
    'name': name,
    'capacity': capacity,
    'sold': sold,
    'onlineSold': onlineSold,
    'walkInSold': walkInSold,
    'heldForWaitlist': heldForWaitlist,
    'updatedAt': FieldValue.serverTimestamp(),
  };

  InventoryModel copyWith({
    String? name,
    int? capacity,
    int? sold,
    int? onlineSold,
    int? walkInSold,
    int? heldForWaitlist,
  }) => InventoryModel(
    tierId: tierId,
    name: name ?? this.name,
    capacity: capacity ?? this.capacity,
    sold: sold ?? this.sold,
    onlineSold: onlineSold ?? this.onlineSold,
    walkInSold: walkInSold ?? this.walkInSold,
    heldForWaitlist: heldForWaitlist ?? this.heldForWaitlist,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    tierId,
    name,
    capacity,
    sold,
    onlineSold,
    walkInSold,
    heldForWaitlist,
    updatedAt,
  ];
}

/// `events/{id}/stats/live` — gate scanning + revenue counters for one event.
class LiveStatsModel extends Equatable {
  const LiveStatsModel({
    this.scanned = 0,
    this.valid = 0,
    this.rejected = 0,
    this.walkIns = 0,
    this.gateCounts = const {},
    this.hourly = const {},
    this.revenueLive = 0,
    this.revenueSandbox = 0,
    this.revenueCash = 0,
    this.refundsTotal = 0,
    this.updatedAt,
  });

  static const LiveStatsModel empty = LiveStatsModel();

  final int scanned;
  final int valid;
  final int rejected;
  final int walkIns;
  final Map<String, int> gateCounts;

  /// Key = PKT hour "HH" (e.g. "14"), value = valid scans in that hour.
  final Map<String, int> hourly;
  final int revenueLive;
  final int revenueSandbox;
  final int revenueCash;
  final int refundsTotal;
  final DateTime? updatedAt;

  int get totalRevenue =>
      revenueLive + revenueSandbox + revenueCash - refundsTotal;

  factory LiveStatsModel.fromMap(Map<String, dynamic> m) => LiveStatsModel(
    scanned: Fx.integer(m['scanned']),
    valid: Fx.integer(m['valid']),
    rejected: Fx.integer(m['rejected']),
    walkIns: Fx.integer(m['walkIns']),
    gateCounts: Fx.intMap(m['gateCounts']),
    hourly: Fx.intMap(m['hourly']),
    revenueLive: Fx.integer(m['revenueLive']),
    revenueSandbox: Fx.integer(m['revenueSandbox']),
    revenueCash: Fx.integer(m['revenueCash']),
    refundsTotal: Fx.integer(m['refundsTotal']),
    updatedAt: Fx.dateOrNull(m['updatedAt']),
  );

  Map<String, dynamic> toMap() => {
    'scanned': scanned,
    'valid': valid,
    'rejected': rejected,
    'walkIns': walkIns,
    'gateCounts': gateCounts,
    'hourly': hourly,
    'revenueLive': revenueLive,
    'revenueSandbox': revenueSandbox,
    'revenueCash': revenueCash,
    'refundsTotal': refundsTotal,
    'updatedAt': FieldValue.serverTimestamp(),
  };

  @override
  List<Object?> get props => [
    scanned,
    valid,
    rejected,
    walkIns,
    gateCounts,
    hourly,
    revenueLive,
    revenueSandbox,
    revenueCash,
    refundsTotal,
    updatedAt,
  ];
}

/// `events/{id}/waitlist/{uid}` — one queue place per student per event.
/// Holds no personal data (any student may count the queue).
class WaitlistEntry extends Equatable {
  const WaitlistEntry({
    required this.uid,
    required this.eventId,
    required this.tierId,
    required this.tierName,
    required this.joinedAt,
    this.quantity = 1,
    this.status = WaitlistStatus.waiting,
    this.offeredAt,
    this.offerExpiresAt,
  });

  final String uid;
  final String eventId;
  final String tierId;
  final String tierName;
  final int quantity;
  final WaitlistStatus status;
  final DateTime joinedAt;
  final DateTime? offeredAt;
  final DateTime? offerExpiresAt;

  bool get isWaiting => status == WaitlistStatus.waiting;

  /// Offer is still claimable (lazy expiry — checked whenever data is read).
  bool isOfferActiveAt(DateTime now) =>
      status == WaitlistStatus.offered &&
      offerExpiresAt != null &&
      offerExpiresAt!.isAfter(now);

  /// Offered, but the time is over (not yet passed on).
  bool isOfferOverAt(DateTime now) =>
      status == WaitlistStatus.offered && !isOfferActiveAt(now);

  factory WaitlistEntry.fromMap(Map<String, dynamic> m, String id) =>
      WaitlistEntry(
        uid: id,
        eventId: Fx.str(m['eventId']),
        tierId: Fx.str(m['tierId']),
        tierName: Fx.str(m['tierName'], 'General'),
        quantity: Fx.integer(m['quantity'], 1),
        status: WaitlistStatus.fromValue(Fx.strOrNull(m['status'])),
        joinedAt: Fx.date(m['joinedAt']),
        offeredAt: Fx.dateOrNull(m['offeredAt']),
        offerExpiresAt: Fx.dateOrNull(m['offerExpiresAt']),
      );

  /// New / re-joined place (server time decides the order).
  Map<String, dynamic> toJoinMap() => {
    'uid': uid,
    'eventId': eventId,
    'tierId': tierId,
    'tierName': tierName,
    'quantity': quantity,
    'status': WaitlistStatus.waiting.value,
    'joinedAt': FieldValue.serverTimestamp(),
    'offeredAt': null,
    'offerExpiresAt': null,
  };

  @override
  List<Object?> get props => [
    uid,
    eventId,
    tierId,
    tierName,
    quantity,
    status,
    joinedAt,
    offeredAt,
    offerExpiresAt,
  ];
}

/// `events/{id}/feedback/{uid}` — one rating per user per event (M11).
/// [ticketId] = the attendee's USED ticket (the rules check it).
class FeedbackModel extends Equatable {
  const FeedbackModel({
    required this.uid,
    required this.name,
    required this.rating,
    required this.ticketId,
    required this.createdAt,
    this.review,
    this.quickTags = const [],
    this.updatedAt,
  });

  final String uid;
  final String name;
  final int rating;
  final String ticketId;
  final String? review;
  final List<String> quickTags;
  final DateTime createdAt;
  final DateTime? updatedAt;

  factory FeedbackModel.fromMap(Map<String, dynamic> m, String id) =>
      FeedbackModel(
        uid: id,
        name: Fx.str(m['name']),
        rating: Fx.integer(m['rating']).clamp(1, 5),
        ticketId: Fx.str(m['ticketId']),
        review: Fx.strOrNull(m['review']),
        quickTags: Fx.strList(m['quickTags']),
        createdAt: Fx.date(m['createdAt']),
        updatedAt: Fx.dateOrNull(m['updatedAt']),
      );

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'name': name,
    'rating': rating,
    'ticketId': ticketId,
    'review': review,
    'quickTags': quickTags,
    'createdAt': Fx.ts(createdAt),
    'updatedAt': Fx.tsOrNull(updatedAt),
  };

  @override
  List<Object?> get props => [
    uid,
    name,
    rating,
    ticketId,
    review,
    quickTags,
    createdAt,
    updatedAt,
  ];
}

/// `events/{id}/questions/{qid}` — M12 (students ask, like, report) and
/// M23 (the organizer replies, pins, hides).
class QuestionModel extends Equatable {
  const QuestionModel({
    required this.id,
    required this.uid,
    required this.name,
    required this.text,
    required this.createdAt,
    this.photoUrl,
    this.likes = 0,
    this.likedBy = const [],
    this.isPinned = false,
    this.isHidden = false,
    this.reportCount = 0,
    this.reportedBy = const [],
    this.reportReasons = const {},
    this.replyCount = 0,
    this.lastReply,
  });

  final String id;
  final String uid;
  final String name;
  final String? photoUrl;
  final String text;
  final int likes;
  final List<String> likedBy;
  final bool isPinned;
  final bool isHidden;
  final int reportCount;
  final List<String> reportedBy;

  /// Reports per reason (`spam` / `offensive` / `offTopic`), for M23.
  final Map<String, int> reportReasons;
  final int replyCount;

  /// Newest organizer reply, copied here so cards need no extra read.
  final ReplyModel? lastReply;
  final DateTime createdAt;

  bool isLikedBy(String uid) => likedBy.contains(uid);
  bool isReportedBy(String uid) => reportedBy.contains(uid);

  factory QuestionModel.fromMap(Map<String, dynamic> m, String id) {
    final last = Fx.map(m['lastReply']);
    return QuestionModel(
      id: id,
      uid: Fx.str(m['uid']),
      name: Fx.str(m['name']),
      photoUrl: Fx.strOrNull(m['photoUrl']),
      text: Fx.str(m['text']),
      likes: Fx.integer(m['likes']),
      likedBy: Fx.strList(m['likedBy']),
      isPinned: Fx.boolean(m['isPinned']),
      isHidden: Fx.boolean(m['isHidden']),
      reportCount: Fx.integer(m['reportCount']),
      reportedBy: Fx.strList(m['reportedBy']),
      reportReasons: Fx.intMap(m['reportReasons']),
      replyCount: Fx.integer(m['replyCount']),
      lastReply: last.isEmpty
          ? null
          : ReplyModel.fromMap(last, Fx.str(last['id'])),
      createdAt: Fx.date(m['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'name': name,
    'photoUrl': photoUrl,
    'text': text,
    'likes': likes,
    'likedBy': likedBy,
    'isPinned': isPinned,
    'isHidden': isHidden,
    'reportCount': reportCount,
    'reportedBy': reportedBy,
    'reportReasons': reportReasons,
    'replyCount': replyCount,
    'lastReply': switch (lastReply) {
      final r? => {...r.toMap(), 'id': r.id},
      null => null,
    },
    'createdAt': Fx.ts(createdAt),
  };

  QuestionModel copyWith({
    int? likes,
    List<String>? likedBy,
    bool? isHidden,
    int? reportCount,
    List<String>? reportedBy,
  }) => QuestionModel(
    id: id,
    uid: uid,
    name: name,
    photoUrl: photoUrl,
    text: text,
    likes: likes ?? this.likes,
    likedBy: likedBy ?? this.likedBy,
    isPinned: isPinned,
    isHidden: isHidden ?? this.isHidden,
    reportCount: reportCount ?? this.reportCount,
    reportedBy: reportedBy ?? this.reportedBy,
    reportReasons: reportReasons,
    replyCount: replyCount,
    lastReply: lastReply,
    createdAt: createdAt,
  );

  @override
  List<Object?> get props => [
    id,
    uid,
    name,
    photoUrl,
    text,
    likes,
    likedBy,
    isPinned,
    isHidden,
    reportCount,
    reportedBy,
    reportReasons,
    replyCount,
    lastReply,
    createdAt,
  ];
}

/// `events/{id}/questions/{qid}/replies/{rid}`
class ReplyModel extends Equatable {
  const ReplyModel({
    required this.id,
    required this.uid,
    required this.name,
    required this.role,
    required this.text,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String uid;
  final String name;
  final UserRole role;
  final String text;
  final DateTime createdAt;
  final DateTime? updatedAt;

  factory ReplyModel.fromMap(Map<String, dynamic> m, String id) => ReplyModel(
    id: id,
    uid: Fx.str(m['uid']),
    name: Fx.str(m['name']),
    role: UserRole.fromValue(Fx.strOrNull(m['role'])),
    text: Fx.str(m['text']),
    createdAt: Fx.date(m['createdAt']),
    updatedAt: Fx.dateOrNull(m['updatedAt']),
  );

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'name': name,
    'role': role.value,
    'text': text,
    'createdAt': Fx.ts(createdAt),
    'updatedAt': Fx.tsOrNull(updatedAt),
  };

  @override
  List<Object?> get props => [id, uid, name, role, text, createdAt, updatedAt];
}
