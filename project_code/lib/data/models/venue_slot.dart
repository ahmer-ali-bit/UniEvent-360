import 'package:equatable/equatable.dart';

import 'model_utils.dart';

/// One booked time range inside `venueSchedules/{venueId}_{dayKey}.slots[]`
/// (the anti-clash lock of M18).
class VenueSlot extends Equatable {
  const VenueSlot({
    required this.eventId,
    required this.title,
    required this.startAt,
    required this.endAt,
  });

  final String eventId;
  final String title;
  final DateTime startAt;
  final DateTime endAt;

  factory VenueSlot.fromMap(Map<String, dynamic> m) => VenueSlot(
    eventId: Fx.str(m['eventId']),
    title: Fx.str(m['title'], 'Another event'),
    startAt: Fx.date(m['startAt']),
    endAt: Fx.date(m['endAt']),
  );

  Map<String, dynamic> toMap() => {
    'eventId': eventId,
    'title': title,
    'startAt': Fx.ts(startAt),
    'endAt': Fx.ts(endAt),
  };

  @override
  List<Object?> get props => [eventId, title, startAt, endAt];
}
