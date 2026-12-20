import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

/// One upcoming confirmed ticket, cached on the device for Leave Now
/// (M04). M07/M08 save these with `LeaveNowProvider.cacheUpcomingTickets`.
class UpcomingTrip extends Equatable {
  const UpcomingTrip({
    required this.eventId,
    required this.title,
    required this.startAt,
    required this.venueLat,
    required this.venueLng,
    this.venueName = '',
  });

  final String eventId;
  final String title;
  final DateTime startAt;
  final double venueLat;
  final double venueLng;
  final String venueName;

  LatLng get venue => LatLng(venueLat, venueLng);
  bool get hasLocation => venueLat != 0 || venueLng != 0;

  factory UpcomingTrip.fromJson(Map<String, dynamic> m) => UpcomingTrip(
    eventId: m['eventId'] as String? ?? '',
    title: m['title'] as String? ?? '',
    startAt: DateTime.fromMillisecondsSinceEpoch(
      (m['startAt'] as num?)?.toInt() ?? 0,
    ),
    venueLat: (m['venueLat'] as num?)?.toDouble() ?? 0,
    venueLng: (m['venueLng'] as num?)?.toDouble() ?? 0,
    venueName: m['venueName'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'eventId': eventId,
    'title': title,
    'startAt': startAt.millisecondsSinceEpoch,
    'venueLat': venueLat,
    'venueLng': venueLng,
    'venueName': venueName,
  };

  @override
  List<Object?> get props => [
    eventId,
    title,
    startAt,
    venueLat,
    venueLng,
    venueName,
  ];
}
