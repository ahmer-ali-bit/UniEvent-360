import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import 'model_utils.dart';

/// `users/{uid}/bookmarks/{eventId}` — small denormalized copy of the event.
class BookmarkModel extends Equatable {
  const BookmarkModel({
    required this.eventId,
    required this.title,
    required this.startAt,
    required this.createdAt,
    this.coverUrl = '',
    this.venueName = '',
  });

  final String eventId;
  final String title;
  final String coverUrl;
  final String venueName;
  final DateTime startAt;
  final DateTime createdAt;

  factory BookmarkModel.fromMap(Map<String, dynamic> m, String id) =>
      BookmarkModel(
        eventId: id,
        title: Fx.str(m['title']),
        coverUrl: Fx.str(m['coverUrl']),
        venueName: Fx.str(m['venueName']),
        startAt: Fx.date(m['startAt']),
        createdAt: Fx.date(m['createdAt']),
      );

  Map<String, dynamic> toCreateMap() => {
    'eventId': eventId,
    'title': title,
    'coverUrl': coverUrl,
    'venueName': venueName,
    'startAt': Fx.ts(startAt),
    'createdAt': FieldValue.serverTimestamp(),
  };

  @override
  List<Object?> get props => [
    eventId,
    title,
    coverUrl,
    venueName,
    startAt,
    createdAt,
  ];
}
