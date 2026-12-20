import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import '../../core/utils/formatters.dart';
import 'model_utils.dart';

/// One speaker inside `events.speakers[]`.
class SpeakerModel extends Equatable {
  const SpeakerModel({
    required this.id,
    required this.name,
    this.designation = '',
    this.organization = '',
    this.bio = '',
    this.topic = '',
    this.photoUrl = '',
    this.linkedin,
    this.twitter,
    this.website,
  });

  final String id;
  final String name;
  final String designation;
  final String organization;
  final String bio;
  final String topic;
  final String photoUrl;
  final String? linkedin;
  final String? twitter;
  final String? website;

  factory SpeakerModel.fromMap(Map<String, dynamic> m) => SpeakerModel(
    id: Fx.str(m['id']),
    name: Fx.str(m['name'], 'Speaker'),
    designation: Fx.str(m['designation']),
    organization: Fx.str(m['organization']),
    bio: Fx.str(m['bio']),
    topic: Fx.str(m['topic']),
    photoUrl: Fx.str(m['photoUrl']),
    linkedin: Fx.strOrNull(m['linkedin']),
    twitter: Fx.strOrNull(m['twitter']),
    website: Fx.strOrNull(m['website']),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'designation': designation,
    'organization': organization,
    'bio': bio,
    'topic': topic,
    'photoUrl': photoUrl,
    'linkedin': linkedin,
    'twitter': twitter,
    'website': website,
  };

  SpeakerModel copyWith({
    String? name,
    String? designation,
    String? organization,
    String? bio,
    String? topic,
    String? photoUrl,
    String? linkedin,
    String? twitter,
    String? website,
  }) => SpeakerModel(
    id: id,
    name: name ?? this.name,
    designation: designation ?? this.designation,
    organization: organization ?? this.organization,
    bio: bio ?? this.bio,
    topic: topic ?? this.topic,
    photoUrl: photoUrl ?? this.photoUrl,
    linkedin: linkedin ?? this.linkedin,
    twitter: twitter ?? this.twitter,
    website: website ?? this.website,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    designation,
    organization,
    bio,
    topic,
    photoUrl,
    linkedin,
    twitter,
    website,
  ];
}

/// One ticket tier inside `events.tiers{tierId: ...}`. Prices are whole rupees.
class TicketTier extends Equatable {
  const TicketTier({
    required this.id,
    required this.name,
    this.studentPrice = 0,
    this.outsiderPrice = 0,
    this.capacity = 0,
    this.perks = const [],
    this.order = 0,
  });

  final String id;
  final String name;
  final int studentPrice;
  final int outsiderPrice;
  final int capacity;
  final List<String> perks;
  final int order;

  bool get isFree => studentPrice == 0 && outsiderPrice == 0;

  factory TicketTier.fromMap(Map<String, dynamic> m, String id) => TicketTier(
    id: id,
    name: Fx.str(m['name'], 'General'),
    studentPrice: Fx.integer(m['studentPrice']),
    outsiderPrice: Fx.integer(m['outsiderPrice']),
    capacity: Fx.integer(m['capacity']),
    perks: Fx.strList(m['perks']),
    order: Fx.integer(m['order']),
  );

  Map<String, dynamic> toMap() => {
    'name': name,
    'studentPrice': studentPrice,
    'outsiderPrice': outsiderPrice,
    'capacity': capacity,
    'perks': perks,
    'order': order,
  };

  TicketTier copyWith({
    String? name,
    int? studentPrice,
    int? outsiderPrice,
    int? capacity,
    List<String>? perks,
    int? order,
  }) => TicketTier(
    id: id,
    name: name ?? this.name,
    studentPrice: studentPrice ?? this.studentPrice,
    outsiderPrice: outsiderPrice ?? this.outsiderPrice,
    capacity: capacity ?? this.capacity,
    perks: perks ?? this.perks,
    order: order ?? this.order,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    studentPrice,
    outsiderPrice,
    capacity,
    perks,
    order,
  ];
}

/// One entry inside `events.statusHistory[]`.
class StatusHistoryEntry extends Equatable {
  const StatusHistoryEntry({
    required this.status,
    required this.at,
    required this.byUid,
    required this.byName,
    this.note,
  });

  final EventStatus status;
  final DateTime at;
  final String byUid;
  final String byName;
  final String? note;

  factory StatusHistoryEntry.fromMap(Map<String, dynamic> m) =>
      StatusHistoryEntry(
        status: EventStatus.fromValue(Fx.strOrNull(m['status'])),
        at: Fx.date(m['at']),
        byUid: Fx.str(m['byUid']),
        byName: Fx.str(m['byName']),
        note: Fx.strOrNull(m['note']),
      );

  /// Array items can't use serverTimestamp, so device time is used here.
  Map<String, dynamic> toMap() => {
    'status': status.value,
    'at': Fx.ts(at),
    'byUid': byUid,
    'byName': byName,
    'note': note,
  };

  @override
  List<Object?> get props => [status, at, byUid, byName, note];
}

/// `events.pendingChange` — organizer's postpone/cancel request waiting for admin.
class PendingChange extends Equatable {
  const PendingChange({
    required this.type,
    required this.reason,
    required this.requestedAt,
    required this.requestedBy,
    this.notes,
    this.newStartAt,
    this.newEndAt,
    this.newVenueId,
    this.newVenueName,
  });

  final PendingChangeType type;
  final String reason;
  final String? notes;
  final DateTime? newStartAt;
  final DateTime? newEndAt;
  final String? newVenueId;

  /// Shown to the admin (M22); null for a cancel request.
  final String? newVenueName;
  final DateTime requestedAt;
  final String requestedBy;

  factory PendingChange.fromMap(Map<String, dynamic> m) => PendingChange(
    type: PendingChangeType.fromValue(Fx.strOrNull(m['type'])),
    reason: Fx.str(m['reason']),
    notes: Fx.strOrNull(m['notes']),
    newStartAt: Fx.dateOrNull(m['newStartAt']),
    newEndAt: Fx.dateOrNull(m['newEndAt']),
    newVenueId: Fx.strOrNull(m['newVenueId']),
    newVenueName: Fx.strOrNull(m['newVenueName']),
    requestedAt: Fx.date(m['requestedAt']),
    requestedBy: Fx.str(m['requestedBy']),
  );

  Map<String, dynamic> toMap() => {
    'type': type.value,
    'reason': reason,
    'notes': notes,
    'newStartAt': Fx.tsOrNull(newStartAt),
    'newEndAt': Fx.tsOrNull(newEndAt),
    'newVenueId': newVenueId,
    'newVenueName': newVenueName,
    'requestedAt': Fx.ts(requestedAt),
    'requestedBy': requestedBy,
  };

  @override
  List<Object?> get props => [
    type,
    reason,
    notes,
    newStartAt,
    newEndAt,
    newVenueId,
    newVenueName,
    requestedAt,
    requestedBy,
  ];
}

/// `events.counters` — denormalized counts (updated with FieldValue.increment).
class EventCounters extends Equatable {
  const EventCounters({
    this.bookings = 0,
    this.waitlist = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.scanned = 0,
    this.bookmarks = 0,
  });

  final int bookings;
  final int waitlist;
  final int ratingSum;
  final int ratingCount;
  final int scanned;
  final int bookmarks;

  double get averageRating => ratingCount == 0 ? 0 : ratingSum / ratingCount;

  factory EventCounters.fromMap(Map<String, dynamic> m) => EventCounters(
    bookings: Fx.integer(m['bookings']),
    waitlist: Fx.integer(m['waitlist']),
    ratingSum: Fx.integer(m['ratingSum']),
    ratingCount: Fx.integer(m['ratingCount']),
    scanned: Fx.integer(m['scanned']),
    bookmarks: Fx.integer(m['bookmarks']),
  );

  Map<String, dynamic> toMap() => {
    'bookings': bookings,
    'waitlist': waitlist,
    'ratingSum': ratingSum,
    'ratingCount': ratingCount,
    'scanned': scanned,
    'bookmarks': bookmarks,
  };

  @override
  List<Object?> get props => [
    bookings,
    waitlist,
    ratingSum,
    ratingCount,
    scanned,
    bookmarks,
  ];
}

/// `events/{eventId}`
class EventModel extends Equatable {
  const EventModel({
    required this.id,
    required this.title,
    required this.startAt,
    required this.endAt,
    this.description = '',
    this.category = 'other',
    this.level = EventLevel.university,
    this.departmentCode,
    this.facultyCode,
    this.organizerId = '',
    this.organizerName = '',
    this.approverId = '',
    this.venueId = '',
    this.venueName = '',
    this.venueAddress = '',
    this.venueLat = 0,
    this.venueLng = 0,
    this.coverUrl = '',
    this.galleryUrls = const [],
    this.speakers = const [],
    this.interestTags = const [],
    this.searchKeywords = const [],
    this.ticketMode = TicketMode.simple,
    this.isFree = false,
    this.tiers = const {},
    this.totalCapacity = 0,
    this.bookingMode = BookingMode.both,
    this.onlineBookingEnabled = true,
    this.allowOutsiders = true,
    this.refundAllowed = false,
    this.refundCutoffHours = defaultRefundCutoffHours,
    this.refundNote = '',
    this.status = EventStatus.draft,
    this.statusHistory = const [],
    this.rejectionReason,
    this.adminFeedback,
    this.draftStep = 0,
    this.pendingChange,
    this.refundOptOutUntil,
    this.publishedAt,
    this.completedAt,
    this.counters = const EventCounters(),
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final EventLevel level;
  final String? departmentCode;
  final String? facultyCode;
  final String organizerId;
  final String organizerName;

  /// Admin who must approve this event = the organizer's manager
  /// (`users.managerId`). Empty = Super Admin only.
  final String approverId;
  final String venueId;
  final String venueName;
  final String venueAddress;
  final double venueLat;
  final double venueLng;
  final DateTime startAt;
  final DateTime endAt;
  final String coverUrl;
  final List<String> galleryUrls;
  final List<SpeakerModel> speakers;
  final List<String> interestTags;
  final List<String> searchKeywords;
  final TicketMode ticketMode;
  final bool isFree;
  final Map<String, TicketTier> tiers;
  final int totalCapacity;
  final BookingMode bookingMode;
  final bool onlineBookingEnabled;
  final bool allowOutsiders;
  final bool refundAllowed;

  /// Refunds close this many hours before the start.
  final int refundCutoffHours;

  /// Organizer's refund note shown to students ('' = none).
  final String refundNote;
  final EventStatus status;
  final List<StatusHistoryEntry> statusHistory;
  final String? rejectionReason;
  final String? adminFeedback;
  final int draftStep;
  final PendingChange? pendingChange;
  final DateTime? refundOptOutUntil;
  final DateTime? publishedAt;
  final DateTime? completedAt;
  final EventCounters counters;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  // ---------------- helpers ----------------

  /// Tiers sorted by `order` (then name) for display.
  List<TicketTier> get sortedTiers {
    final list = tiers.values.toList()
      ..sort(
        (a, b) => a.order != b.order
            ? a.order.compareTo(b.order)
            : a.name.compareTo(b.name),
      );
    return list;
  }

  /// Status after lazy completion (approved/postponed + ended → completed).
  EventStatus effectiveStatusAt(DateTime now) {
    if ((status == EventStatus.approved || status == EventStatus.postponed) &&
        !endAt.isAfter(now)) {
      return EventStatus.completed;
    }
    return status;
  }

  EventStatus get effectiveStatus => effectiveStatusAt(DateTime.now());

  bool isUpcomingAt(DateTime now) =>
      (status == EventStatus.approved || status == EventStatus.postponed) &&
      startAt.isAfter(now);

  bool isLiveAt(DateTime now) =>
      (status == EventStatus.approved || status == EventStatus.postponed) &&
      !startAt.isAfter(now) &&
      endAt.isAfter(now);

  bool get isUpcoming => isUpcomingAt(DateTime.now());
  bool get isLive => isLiveAt(DateTime.now());
  bool get isCompletedEffective => effectiveStatus == EventStatus.completed;

  /// Cheapest price a student could pay (0 when free).
  int get minPrice {
    if (isFree || tiers.isEmpty) return 0;
    var min = tiers.values.first.studentPrice;
    for (final t in tiers.values) {
      if (t.studentPrice < min) min = t.studentPrice;
    }
    return min;
  }

  /// "Free" or "From Rs. 500" (or "Rs. 500" when there is a single tier).
  String get priceLabel {
    if (isFree || tiers.isEmpty || tiers.values.every((t) => t.isFree)) {
      return 'Free';
    }
    final price = Formatters.currency(minPrice);
    return tiers.length == 1 ? price : 'From $price';
  }

  double get averageRating => counters.averageRating;
  bool get hasPendingChange => pendingChange != null;

  static const int defaultRefundCutoffHours = 24;

  /// Self-cancel closes this long before the start (same as the rules).
  Duration get cancelWindow => Duration(
    hours: refundAllowed ? refundCutoffHours : defaultRefundCutoffHours,
  );

  // ---------------- mapping ----------------

  factory EventModel.fromMap(Map<String, dynamic> m, String id) {
    final tiersMap = Fx.map(m['tiers']);
    final start = Fx.date(m['startAt']);
    return EventModel(
      id: id,
      title: Fx.str(m['title'], 'Untitled event'),
      description: Fx.str(m['description']),
      category: Fx.str(m['category'], 'other'),
      level: EventLevel.fromValue(Fx.strOrNull(m['level'])),
      departmentCode: Fx.strOrNull(m['departmentCode']),
      facultyCode: Fx.strOrNull(m['facultyCode']),
      organizerId: Fx.str(m['organizerId']),
      organizerName: Fx.str(m['organizerName']),
      approverId: Fx.str(m['approverId']),
      venueId: Fx.str(m['venueId']),
      venueName: Fx.str(m['venueName']),
      venueAddress: Fx.str(m['venueAddress']),
      venueLat: Fx.dbl(m['venueLat']),
      venueLng: Fx.dbl(m['venueLng']),
      startAt: start,
      endAt: Fx.dateOrNull(m['endAt']) ?? start.add(const Duration(hours: 2)),
      coverUrl: Fx.str(m['coverUrl']),
      galleryUrls: Fx.strList(m['galleryUrls']),
      speakers: Fx.mapList(
        m['speakers'],
      ).map(SpeakerModel.fromMap).toList(growable: false),
      interestTags: Fx.strList(m['interestTags']),
      searchKeywords: Fx.strList(m['searchKeywords']),
      ticketMode: TicketMode.fromValue(Fx.strOrNull(m['ticketMode'])),
      isFree: Fx.boolean(m['isFree']),
      tiers: {
        for (final e in tiersMap.entries)
          e.key: TicketTier.fromMap(Fx.map(e.value), e.key),
      },
      totalCapacity: Fx.integer(m['totalCapacity']),
      bookingMode: BookingMode.fromValue(Fx.strOrNull(m['bookingMode'])),
      onlineBookingEnabled: Fx.boolean(m['onlineBookingEnabled'], true),
      allowOutsiders: Fx.boolean(m['allowOutsiders'], true),
      refundAllowed: Fx.boolean(m['refundAllowed']),
      refundCutoffHours: Fx.integer(
        m['refundCutoffHours'],
        defaultRefundCutoffHours,
      ),
      refundNote: Fx.str(m['refundNote']),
      status: EventStatus.fromValue(Fx.strOrNull(m['status'])),
      statusHistory: Fx.mapList(
        m['statusHistory'],
      ).map(StatusHistoryEntry.fromMap).toList(growable: false),
      rejectionReason: Fx.strOrNull(m['rejectionReason']),
      adminFeedback: Fx.strOrNull(m['adminFeedback']),
      draftStep: Fx.integer(m['draftStep']),
      pendingChange: m['pendingChange'] is Map
          ? PendingChange.fromMap(Fx.map(m['pendingChange']))
          : null,
      refundOptOutUntil: Fx.dateOrNull(m['refundOptOutUntil']),
      publishedAt: Fx.dateOrNull(m['publishedAt']),
      completedAt: Fx.dateOrNull(m['completedAt']),
      counters: EventCounters.fromMap(Fx.map(m['counters'])),
      createdAt: Fx.dateOrNull(m['createdAt']),
      updatedAt: Fx.dateOrNull(m['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
    'title': title,
    'description': description,
    'category': category,
    'level': level.value,
    'departmentCode': departmentCode,
    'facultyCode': facultyCode,
    'organizerId': organizerId,
    'organizerName': organizerName,
    'approverId': approverId,
    'venueId': venueId,
    'venueName': venueName,
    'venueAddress': venueAddress,
    'venueLat': venueLat,
    'venueLng': venueLng,
    'startAt': Fx.ts(startAt),
    'endAt': Fx.ts(endAt),
    'coverUrl': coverUrl,
    'galleryUrls': galleryUrls,
    'speakers': speakers.map((s) => s.toMap()).toList(),
    'interestTags': interestTags,
    'searchKeywords': searchKeywords,
    'ticketMode': ticketMode.value,
    'isFree': isFree,
    'tiers': {for (final e in tiers.entries) e.key: e.value.toMap()},
    'totalCapacity': totalCapacity,
    'bookingMode': bookingMode.value,
    'onlineBookingEnabled': onlineBookingEnabled,
    'allowOutsiders': allowOutsiders,
    'refundAllowed': refundAllowed,
    'refundCutoffHours': refundCutoffHours,
    'refundNote': refundNote,
    'status': status.value,
    'statusHistory': statusHistory.map((e) => e.toMap()).toList(),
    'rejectionReason': rejectionReason,
    'adminFeedback': adminFeedback,
    'draftStep': draftStep,
    'pendingChange': pendingChange?.toMap(),
    'refundOptOutUntil': Fx.tsOrNull(refundOptOutUntil),
    'publishedAt': Fx.tsOrNull(publishedAt),
    'completedAt': Fx.tsOrNull(completedAt),
    'counters': counters.toMap(),
    'createdAt': Fx.tsOrNull(createdAt),
    'updatedAt': Fx.tsOrNull(updatedAt),
  };

  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  EventModel copyWith({
    String? title,
    String? description,
    String? category,
    EventLevel? level,
    String? departmentCode,
    String? facultyCode,
    String? organizerId,
    String? organizerName,
    String? approverId,
    String? venueId,
    String? venueName,
    String? venueAddress,
    double? venueLat,
    double? venueLng,
    DateTime? startAt,
    DateTime? endAt,
    String? coverUrl,
    List<String>? galleryUrls,
    List<SpeakerModel>? speakers,
    List<String>? interestTags,
    List<String>? searchKeywords,
    TicketMode? ticketMode,
    bool? isFree,
    Map<String, TicketTier>? tiers,
    int? totalCapacity,
    BookingMode? bookingMode,
    bool? onlineBookingEnabled,
    bool? allowOutsiders,
    bool? refundAllowed,
    int? refundCutoffHours,
    String? refundNote,
    EventStatus? status,
    List<StatusHistoryEntry>? statusHistory,
    String? rejectionReason,
    String? adminFeedback,
    int? draftStep,
    PendingChange? pendingChange,
    DateTime? refundOptOutUntil,
    DateTime? publishedAt,
    DateTime? completedAt,
    EventCounters? counters,
  }) => EventModel(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    category: category ?? this.category,
    level: level ?? this.level,
    departmentCode: departmentCode ?? this.departmentCode,
    facultyCode: facultyCode ?? this.facultyCode,
    organizerId: organizerId ?? this.organizerId,
    organizerName: organizerName ?? this.organizerName,
    approverId: approverId ?? this.approverId,
    venueId: venueId ?? this.venueId,
    venueName: venueName ?? this.venueName,
    venueAddress: venueAddress ?? this.venueAddress,
    venueLat: venueLat ?? this.venueLat,
    venueLng: venueLng ?? this.venueLng,
    startAt: startAt ?? this.startAt,
    endAt: endAt ?? this.endAt,
    coverUrl: coverUrl ?? this.coverUrl,
    galleryUrls: galleryUrls ?? this.galleryUrls,
    speakers: speakers ?? this.speakers,
    interestTags: interestTags ?? this.interestTags,
    searchKeywords: searchKeywords ?? this.searchKeywords,
    ticketMode: ticketMode ?? this.ticketMode,
    isFree: isFree ?? this.isFree,
    tiers: tiers ?? this.tiers,
    totalCapacity: totalCapacity ?? this.totalCapacity,
    bookingMode: bookingMode ?? this.bookingMode,
    onlineBookingEnabled: onlineBookingEnabled ?? this.onlineBookingEnabled,
    allowOutsiders: allowOutsiders ?? this.allowOutsiders,
    refundAllowed: refundAllowed ?? this.refundAllowed,
    refundCutoffHours: refundCutoffHours ?? this.refundCutoffHours,
    refundNote: refundNote ?? this.refundNote,
    status: status ?? this.status,
    statusHistory: statusHistory ?? this.statusHistory,
    rejectionReason: rejectionReason ?? this.rejectionReason,
    adminFeedback: adminFeedback ?? this.adminFeedback,
    draftStep: draftStep ?? this.draftStep,
    pendingChange: pendingChange ?? this.pendingChange,
    refundOptOutUntil: refundOptOutUntil ?? this.refundOptOutUntil,
    publishedAt: publishedAt ?? this.publishedAt,
    completedAt: completedAt ?? this.completedAt,
    counters: counters ?? this.counters,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    description,
    category,
    level,
    departmentCode,
    facultyCode,
    organizerId,
    organizerName,
    approverId,
    venueId,
    venueName,
    venueAddress,
    venueLat,
    venueLng,
    startAt,
    endAt,
    coverUrl,
    galleryUrls,
    speakers,
    interestTags,
    searchKeywords,
    ticketMode,
    isFree,
    tiers,
    totalCapacity,
    bookingMode,
    onlineBookingEnabled,
    allowOutsiders,
    refundAllowed,
    refundCutoffHours,
    refundNote,
    status,
    statusHistory,
    rejectionReason,
    adminFeedback,
    draftStep,
    pendingChange,
    refundOptOutUntil,
    publishedAt,
    completedAt,
    counters,
    createdAt,
    updatedAt,
  ];
}
