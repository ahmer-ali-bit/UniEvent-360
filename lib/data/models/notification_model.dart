import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import 'model_utils.dart';

/// `notifications/{id}` — in-app inbox item (free-plan replacement for push).
class NotificationModel extends Equatable {
  const NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.createdAt,
    this.type = 'general',
    this.category = NotificationCategory.system,
    this.route,
    this.data = const {},
    this.isRead = false,
    this.createdBy = '',
  });

  final String id;
  final String userId;
  final String title;
  final String body;

  /// Fine-grained type, e.g. `bookingConfirmed`, `eventApproved`.
  final String type;
  final NotificationCategory category;

  /// In-app route to open on tap, e.g. `/ticket/abc`.
  final String? route;
  final Map<String, dynamic> data;
  final bool isRead;
  final DateTime createdAt;
  final String createdBy;

  factory NotificationModel.fromMap(Map<String, dynamic> m, String id) =>
      NotificationModel(
        id: id,
        userId: Fx.str(m['userId']),
        title: Fx.str(m['title']),
        body: Fx.str(m['body']),
        type: Fx.str(m['type'], 'general'),
        category: NotificationCategory.fromValue(Fx.strOrNull(m['category'])),
        route: Fx.strOrNull(m['route']),
        data: Fx.map(m['data']),
        isRead: Fx.boolean(m['isRead']),
        createdAt: Fx.date(m['createdAt']),
        createdBy: Fx.str(m['createdBy']),
      );

  Map<String, dynamic> toMap() => {
    'userId': userId,
    'title': title,
    'body': body,
    'type': type,
    'category': category.value,
    'route': route,
    'data': data,
    'isRead': isRead,
    'createdAt': Fx.ts(createdAt),
    'createdBy': createdBy,
  };

  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
  };

  NotificationModel copyWith({bool? isRead}) => NotificationModel(
    id: id,
    userId: userId,
    title: title,
    body: body,
    type: type,
    category: category,
    route: route,
    data: data,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
    createdBy: createdBy,
  );

  @override
  List<Object?> get props => [
    id,
    userId,
    title,
    body,
    type,
    category,
    route,
    data,
    isRead,
    createdAt,
    createdBy,
  ];
}
