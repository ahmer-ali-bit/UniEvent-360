import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/pref_keys.dart';
import '../models/notification_model.dart';

/// One scheduled local reminder (event reminder, leave now, test).
class ReminderEntry {
  const ReminderEntry({
    required this.id,
    required this.eventId,
    required this.type,
    required this.title,
    required this.body,
    required this.at,
    this.route,
    this.read = false,
  });

  /// Local notification id (stable hash of event + type).
  final int id;
  final String eventId;
  final String type;
  final String title;
  final String body;
  final String? route;

  /// When it fires.
  final DateTime at;
  final bool read;

  factory ReminderEntry.fromJson(Map<String, dynamic> m) => ReminderEntry(
    id: (m['id'] as num?)?.toInt() ?? 0,
    eventId: m['eventId'] as String? ?? '',
    type: m['type'] as String? ?? '',
    title: m['title'] as String? ?? '',
    body: m['body'] as String? ?? '',
    route: m['route'] as String?,
    at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num?)?.toInt() ?? 0),
    read: m['read'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'type': type,
    'title': title,
    'body': body,
    'route': route,
    'at': at.millisecondsSinceEpoch,
    'read': read,
  };

  /// Shown in the Notification Center once it has fired.
  NotificationModel toModel(String uid) => NotificationModel(
    id: '${ReminderLog.idPrefix}$id',
    userId: uid,
    title: title,
    body: body,
    type: type,
    category: NotificationCategory.reminders,
    route: route,
    isRead: read,
    createdAt: at,
  );

  ReminderEntry copyWith({bool? read}) => ReminderEntry(
    id: id,
    eventId: eventId,
    type: type,
    title: title,
    body: body,
    route: route,
    at: at,
    read: read ?? this.read,
  );
}

/// Device-only list of scheduled reminders. Local reminders fire without
/// the app (no Firestore doc, no writes), so this log lets the Notification
/// Center show them after they fired — free, and private to this phone.
class ReminderLog {
  ReminderLog(this._prefs);

  final SharedPreferences _prefs;

  /// Ids of reminder items in the Notification Center start with this.
  static const String idPrefix = 'local-';

  /// Keep the newest N only.
  static const int maxEntries = 64;

  List<ReminderEntry> all() {
    final raw = _prefs.getString(PrefKeys.reminderLog);
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(ReminderEntry.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Reminders that already fired.
  List<ReminderEntry> delivered(DateTime now) =>
      all().where((e) => !e.at.isAfter(now)).toList(growable: false);

  Future<void> _save(List<ReminderEntry> list) {
    final sorted = [...list]..sort((a, b) => b.at.compareTo(a.at));
    final kept = sorted.take(maxEntries).map((e) => e.toJson()).toList();
    return _prefs.setString(PrefKeys.reminderLog, jsonEncode(kept));
  }

  /// Adds or replaces (same id = rescheduled).
  Future<void> put(ReminderEntry entry) =>
      _save([...all().where((e) => e.id != entry.id), entry]);

  Future<void> remove(int id) => _save(all().where((e) => e.id != id).toList());

  /// Removes and returns the ids of an event's reminders (to cancel them).
  Future<List<int>> removeEvent(String eventId) async {
    final list = all();
    final ids = [
      for (final e in list)
        if (e.eventId == eventId) e.id,
    ];
    await _save(list.where((e) => e.eventId != eventId).toList());
    return ids;
  }

  Future<void> markRead(int id) =>
      _save([for (final e in all()) e.id == id ? e.copyWith(read: true) : e]);

  Future<void> markAllRead(DateTime now) => _save([
    for (final e in all()) e.at.isAfter(now) ? e : e.copyWith(read: true),
  ]);

  /// Removes the fired ones (future reminders stay scheduled).
  Future<void> clearDelivered(DateTime now) =>
      _save(all().where((e) => e.at.isAfter(now)).toList());

  Future<void> clear() => _prefs.remove(PrefKeys.reminderLog);
}
