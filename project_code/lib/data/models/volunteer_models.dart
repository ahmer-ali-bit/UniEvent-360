import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import 'model_utils.dart';

/// `volunteerAssignments/{eventId}_{uid}` — volunteer ↔ event + gate.
class VolunteerAssignment extends Equatable {
  const VolunteerAssignment({
    required this.id,
    required this.eventId,
    required this.eventTitle,
    required this.eventStartAt,
    required this.eventEndAt,
    required this.organizerId,
    required this.volunteerId,
    required this.volunteerName,
    required this.gate,
    required this.createdAt,
    this.venueName = '',
    this.venueLat = 0,
    this.venueLng = 0,
    this.rollNumber = '',
    this.assignedBy = '',
    this.isActive = true,
    this.scanCount = 0,
    this.openLogId = '',
  });

  final String id;
  final String eventId;
  final String eventTitle;
  final DateTime eventStartAt;
  final DateTime eventEndAt;
  final String venueName;
  final double venueLat;
  final double venueLng;

  /// Owner of the event (rules + organizer queries).
  final String organizerId;
  final String volunteerId;
  final String volunteerName;
  final String rollNumber;
  final String gate;
  final String assignedBy;
  final bool isActive;
  final int scanCount;

  /// M16: my open `dutyLogs` id while checked in ('' = off duty). Only
  /// check-in / check-out write it, so it is never part of [toMap].
  final String openLogId;
  final DateTime createdAt;

  factory VolunteerAssignment.fromMap(Map<String, dynamic> m, String id) =>
      VolunteerAssignment(
        id: id,
        eventId: Fx.str(m['eventId']),
        eventTitle: Fx.str(m['eventTitle']),
        eventStartAt: Fx.date(m['eventStartAt']),
        eventEndAt: Fx.date(m['eventEndAt']),
        venueName: Fx.str(m['venueName']),
        venueLat: Fx.dbl(m['venueLat']),
        venueLng: Fx.dbl(m['venueLng']),
        organizerId: Fx.str(m['organizerId']),
        volunteerId: Fx.str(m['volunteerId']),
        volunteerName: Fx.str(m['volunteerName']),
        rollNumber: Fx.str(m['rollNumber']),
        gate: Fx.str(m['gate'], 'Gate 1'),
        assignedBy: Fx.str(m['assignedBy']),
        isActive: Fx.boolean(m['isActive'], true),
        scanCount: Fx.integer(m['scanCount']),
        openLogId: Fx.str(m['openLogId']),
        createdAt: Fx.date(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
    'eventId': eventId,
    'eventTitle': eventTitle,
    'eventStartAt': Fx.ts(eventStartAt),
    'eventEndAt': Fx.ts(eventEndAt),
    'venueName': venueName,
    'venueLat': venueLat,
    'venueLng': venueLng,
    'organizerId': organizerId,
    'volunteerId': volunteerId,
    'volunteerName': volunteerName,
    'rollNumber': rollNumber,
    'gate': gate,
    'assignedBy': assignedBy,
    'isActive': isActive,
    'scanCount': scanCount,
    'createdAt': Fx.ts(createdAt),
  };

  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
  };

  VolunteerAssignment copyWith({
    String? gate,
    bool? isActive,
    int? scanCount,
  }) => VolunteerAssignment(
    id: id,
    eventId: eventId,
    eventTitle: eventTitle,
    eventStartAt: eventStartAt,
    eventEndAt: eventEndAt,
    venueName: venueName,
    venueLat: venueLat,
    venueLng: venueLng,
    organizerId: organizerId,
    volunteerId: volunteerId,
    volunteerName: volunteerName,
    rollNumber: rollNumber,
    gate: gate ?? this.gate,
    assignedBy: assignedBy,
    isActive: isActive ?? this.isActive,
    scanCount: scanCount ?? this.scanCount,
    openLogId: openLogId,
    createdAt: createdAt,
  );

  @override
  List<Object?> get props => [
    id,
    eventId,
    eventTitle,
    eventStartAt,
    eventEndAt,
    venueName,
    venueLat,
    venueLng,
    organizerId,
    volunteerId,
    volunteerName,
    rollNumber,
    gate,
    assignedBy,
    isActive,
    scanCount,
    openLogId,
    createdAt,
  ];
}

/// `dutyLogs/{id}` — one check-in / check-out session of a volunteer.
class DutyLog extends Equatable {
  const DutyLog({
    required this.id,
    required this.volunteerId,
    required this.eventId,
    required this.gate,
    required this.checkInAt,
    this.organizerId = '',
    this.checkInLat = 0,
    this.checkInLng = 0,
    this.locationVerified = false,
    this.distanceMeters,
    this.checkOutAt,
    this.durationMinutes,
    this.autoClosed = false,
  });

  final String id;
  final String volunteerId;
  final String eventId;

  /// Owner of the event (rules + organizer queries).
  final String organizerId;
  final String gate;
  final DateTime checkInAt;
  final double checkInLat;
  final double checkInLng;
  final bool locationVerified;

  /// Metres from the venue at check-in (null = no GPS fix).
  final int? distanceMeters;
  final DateTime? checkOutAt;
  final int? durationMinutes;

  /// Closed by the app at the event end (volunteer forgot to check out).
  final bool autoClosed;

  bool get isOnDuty => checkOutAt == null;

  factory DutyLog.fromMap(Map<String, dynamic> m, String id) => DutyLog(
    id: id,
    volunteerId: Fx.str(m['volunteerId']),
    eventId: Fx.str(m['eventId']),
    organizerId: Fx.str(m['organizerId']),
    gate: Fx.str(m['gate']),
    checkInAt: Fx.date(m['checkInAt']),
    checkInLat: Fx.dbl(m['checkInLat']),
    checkInLng: Fx.dbl(m['checkInLng']),
    locationVerified: Fx.boolean(m['locationVerified']),
    distanceMeters: m['distanceMeters'] == null
        ? null
        : Fx.integer(m['distanceMeters']),
    checkOutAt: Fx.dateOrNull(m['checkOutAt']),
    durationMinutes: m['durationMinutes'] == null
        ? null
        : Fx.integer(m['durationMinutes']),
    autoClosed: Fx.boolean(m['autoClosed']),
  );

  Map<String, dynamic> toMap() => {
    'volunteerId': volunteerId,
    'eventId': eventId,
    'organizerId': organizerId,
    'gate': gate,
    'checkInAt': Fx.ts(checkInAt),
    'checkInLat': checkInLat,
    'checkInLng': checkInLng,
    'locationVerified': locationVerified,
    'distanceMeters': distanceMeters,
    'checkOutAt': Fx.tsOrNull(checkOutAt),
    'durationMinutes': durationMinutes,
    'autoClosed': autoClosed,
  };

  /// Check-in write: server time, still open.
  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'checkInAt': FieldValue.serverTimestamp(),
    'checkOutAt': null,
    'durationMinutes': null,
    'autoClosed': false,
  };

  DutyLog close(DateTime at, {bool auto = false}) => DutyLog(
    id: id,
    volunteerId: volunteerId,
    eventId: eventId,
    organizerId: organizerId,
    gate: gate,
    checkInAt: checkInAt,
    checkInLat: checkInLat,
    checkInLng: checkInLng,
    locationVerified: locationVerified,
    distanceMeters: distanceMeters,
    checkOutAt: at,
    durationMinutes: at.isBefore(checkInAt)
        ? 0
        : at.difference(checkInAt).inMinutes,
    autoClosed: auto,
  );

  @override
  List<Object?> get props => [
    id,
    volunteerId,
    eventId,
    organizerId,
    gate,
    checkInAt,
    checkInLat,
    checkInLng,
    locationVerified,
    distanceMeters,
    checkOutAt,
    durationMinutes,
    autoClosed,
  ];
}
