import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import '../../core/utils/roll_number_parser.dart';
import 'model_utils.dart';

/// Per-user notification switches (`users.notificationPrefs`).
class NotificationPrefs extends Equatable {
  const NotificationPrefs({
    this.eventReminders = true,
    this.bookingUpdates = true,
    this.promotional = false,
    this.leaveNow = true,
  });

  final bool eventReminders;
  final bool bookingUpdates;
  final bool promotional;
  final bool leaveNow;

  factory NotificationPrefs.fromMap(Map<String, dynamic> m) =>
      NotificationPrefs(
        eventReminders: Fx.boolean(m['eventReminders'], true),
        bookingUpdates: Fx.boolean(m['bookingUpdates'], true),
        promotional: Fx.boolean(m['promotional']),
        leaveNow: Fx.boolean(m['leaveNow'], true),
      );

  Map<String, dynamic> toMap() => {
    'eventReminders': eventReminders,
    'bookingUpdates': bookingUpdates,
    'promotional': promotional,
    'leaveNow': leaveNow,
  };

  NotificationPrefs copyWith({
    bool? eventReminders,
    bool? bookingUpdates,
    bool? promotional,
    bool? leaveNow,
  }) => NotificationPrefs(
    eventReminders: eventReminders ?? this.eventReminders,
    bookingUpdates: bookingUpdates ?? this.bookingUpdates,
    promotional: promotional ?? this.promotional,
    leaveNow: leaveNow ?? this.leaveNow,
  );

  @override
  List<Object?> get props => [
    eventReminders,
    bookingUpdates,
    promotional,
    leaveNow,
  ];
}

/// `users/{uid}`
class UserModel extends Equatable {
  const UserModel({
    required this.uid,
    required this.name,
    required this.email,
    this.searchName = '',
    this.phone = '',
    this.photoUrl,
    this.rollNumber,
    this.isGuest = false,
    this.departmentCode,
    this.departmentName,
    this.facultyCode,
    this.facultyName,
    this.role = UserRole.student,
    this.isActive = true,
    this.interestTags = const [],
    this.notificationPrefs = const NotificationPrefs(),
    this.showProfile = true,
    this.eventsAttended = 0,
    this.certificatesCount = 0,
    this.createdBy,
    this.mustChangePassword = false,
    this.statusReason,
    this.eventsOrganized = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.organizerSince,
    this.scopeLevel,
    this.scopeCode,
    this.managerId,
    this.managerName,
    this.createdAt,
    this.updatedAt,
    this.lastLoginAt,
  });

  final String uid;
  final String name;
  final String searchName;
  final String email;
  final String phone;
  final String? photoUrl;
  final String? rollNumber;
  final bool isGuest;
  final String? departmentCode;
  final String? departmentName;
  final String? facultyCode;
  final String? facultyName;
  final UserRole role;
  final bool isActive;
  final List<String> interestTags;
  final NotificationPrefs notificationPrefs;
  final bool showProfile;
  final int eventsAttended;
  final int certificatesCount;

  /// M29 — uid of the Admin / Super Admin who created this staff account
  /// (null = self sign-up).
  final String? createdBy;

  /// M29 — staff account still uses its temporary password.
  final bool mustChangePassword;

  /// M29 — why the account was deactivated (shown on the Blocked screen).
  final String? statusReason;

  /// M26 — organizer stats. Kept up to date later by M25 (event approved)
  /// and M11 (feedback); 0 until then. Never written from the profile.
  final int eventsOrganized;
  final int ratingSum;
  final int ratingCount;

  /// M26 — when the user was made an Organizer (null = account created
  /// as Organizer → use [createdAt]).
  final DateTime? organizerSince;

  /// Approval scope. Admin: department / faculty it manages. Organizer:
  /// copied from its manager (university = Super Admin's organizer).
  /// Null for everyone else (and for admins not set up yet).
  final EventLevel? scopeLevel;

  /// Department or faculty code of [scopeLevel] (null for university).
  final String? scopeCode;

  /// Organizer only — the Admin / Super Admin who made this organizer and
  /// approves its events.
  final String? managerId;
  final String? managerName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastLoginAt;

  /// IUB student with a verified roll number.
  bool get isIubStudent => !isGuest && (rollNumber?.isNotEmpty ?? false);

  /// Batch from the roll number: `S23…` → "Spring 2023" (null = none).
  String? get batch => RollNumberParser.parse(rollNumber ?? '')?.sessionLabel;

  /// Created by staff (M29) → verifies its email, then sets a password.
  bool get isStaffCreated => createdBy != null;
  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  /// Average event rating (null = no ratings yet).
  double? get avgRating => ratingCount == 0 ? null : ratingSum / ratingCount;

  factory UserModel.fromMap(Map<String, dynamic> m, String id) => UserModel(
    uid: id,
    name: Fx.str(m['name'], 'User'),
    searchName: Fx.str(m['searchName']),
    email: Fx.str(m['email']),
    phone: Fx.str(m['phone']),
    photoUrl: Fx.strOrNull(m['photoUrl']),
    rollNumber: Fx.strOrNull(m['rollNumber']),
    isGuest: Fx.boolean(m['isGuest']),
    departmentCode: Fx.strOrNull(m['departmentCode']),
    departmentName: Fx.strOrNull(m['departmentName']),
    facultyCode: Fx.strOrNull(m['facultyCode']),
    facultyName: Fx.strOrNull(m['facultyName']),
    role: UserRole.fromValue(Fx.strOrNull(m['role'])),
    isActive: Fx.boolean(m['isActive'], true),
    interestTags: Fx.strList(m['interestTags']),
    notificationPrefs: NotificationPrefs.fromMap(
      Fx.map(m['notificationPrefs']),
    ),
    showProfile: Fx.boolean(m['showProfile'], true),
    eventsAttended: Fx.integer(m['eventsAttended']),
    certificatesCount: Fx.integer(m['certificatesCount']),
    createdBy: Fx.strOrNull(m['createdBy']),
    mustChangePassword: Fx.boolean(m['mustChangePassword']),
    statusReason: Fx.strOrNull(m['statusReason']),
    eventsOrganized: Fx.integer(m['eventsOrganized']),
    ratingSum: Fx.integer(m['ratingSum']),
    ratingCount: Fx.integer(m['ratingCount']),
    organizerSince: Fx.dateOrNull(m['organizerSince']),
    scopeLevel: switch (Fx.strOrNull(m['scopeLevel'])) {
      final v? => EventLevel.fromValue(v),
      null => null,
    },
    scopeCode: Fx.strOrNull(m['scopeCode']),
    managerId: Fx.strOrNull(m['managerId']),
    managerName: Fx.strOrNull(m['managerName']),
    createdAt: Fx.dateOrNull(m['createdAt']),
    updatedAt: Fx.dateOrNull(m['updatedAt']),
    lastLoginAt: Fx.dateOrNull(m['lastLoginAt']),
  );

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'name': name,
    'searchName': searchName.isEmpty ? name.toLowerCase() : searchName,
    'email': email,
    'phone': phone,
    'photoUrl': photoUrl,
    'rollNumber': rollNumber,
    'isGuest': isGuest,
    'departmentCode': departmentCode,
    'departmentName': departmentName,
    'facultyCode': facultyCode,
    'facultyName': facultyName,
    'role': role.value,
    'isActive': isActive,
    'interestTags': interestTags,
    'notificationPrefs': notificationPrefs.toMap(),
    'showProfile': showProfile,
    'eventsAttended': eventsAttended,
    'certificatesCount': certificatesCount,
    'createdBy': createdBy,
    'mustChangePassword': mustChangePassword,
    'statusReason': statusReason,
    'scopeLevel': scopeLevel?.value,
    'scopeCode': scopeCode,
    'managerId': managerId,
    'managerName': managerName,
    'createdAt': Fx.tsOrNull(createdAt),
    'updatedAt': Fx.tsOrNull(updatedAt),
    'lastLoginAt': Fx.tsOrNull(lastLoginAt),
  };

  /// For the first write: server timestamps instead of device time.
  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
    'lastLoginAt': FieldValue.serverTimestamp(),
  };

  UserModel copyWith({
    String? name,
    String? email,
    String? phone,
    String? photoUrl,
    String? rollNumber,
    bool? isGuest,
    String? departmentCode,
    String? departmentName,
    String? facultyCode,
    String? facultyName,
    UserRole? role,
    bool? isActive,
    List<String>? interestTags,
    NotificationPrefs? notificationPrefs,
    bool? showProfile,
    int? eventsAttended,
    int? certificatesCount,
    bool? mustChangePassword,
    String? statusReason,
    DateTime? updatedAt,
    DateTime? lastLoginAt,
  }) => UserModel(
    uid: uid,
    name: name ?? this.name,
    searchName: name != null ? name.toLowerCase() : searchName,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    photoUrl: photoUrl ?? this.photoUrl,
    rollNumber: rollNumber ?? this.rollNumber,
    isGuest: isGuest ?? this.isGuest,
    departmentCode: departmentCode ?? this.departmentCode,
    departmentName: departmentName ?? this.departmentName,
    facultyCode: facultyCode ?? this.facultyCode,
    facultyName: facultyName ?? this.facultyName,
    role: role ?? this.role,
    isActive: isActive ?? this.isActive,
    interestTags: interestTags ?? this.interestTags,
    notificationPrefs: notificationPrefs ?? this.notificationPrefs,
    showProfile: showProfile ?? this.showProfile,
    eventsAttended: eventsAttended ?? this.eventsAttended,
    certificatesCount: certificatesCount ?? this.certificatesCount,
    createdBy: createdBy,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
    statusReason: statusReason ?? this.statusReason,
    eventsOrganized: eventsOrganized,
    ratingSum: ratingSum,
    ratingCount: ratingCount,
    organizerSince: organizerSince,
    scopeLevel: scopeLevel,
    scopeCode: scopeCode,
    managerId: managerId,
    managerName: managerName,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastLoginAt: lastLoginAt ?? this.lastLoginAt,
  );

  @override
  List<Object?> get props => [
    uid,
    name,
    searchName,
    email,
    phone,
    photoUrl,
    rollNumber,
    isGuest,
    departmentCode,
    departmentName,
    facultyCode,
    facultyName,
    role,
    isActive,
    interestTags,
    notificationPrefs,
    showProfile,
    eventsAttended,
    certificatesCount,
    createdBy,
    mustChangePassword,
    statusReason,
    eventsOrganized,
    ratingSum,
    ratingCount,
    organizerSince,
    scopeLevel,
    scopeCode,
    managerId,
    managerName,
    createdAt,
    updatedAt,
    lastLoginAt,
  ];
}
