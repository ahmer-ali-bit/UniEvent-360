import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/departments.dart';
import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/logger.dart';
import '../../features/reports/logic/export_logic.dart';
import '../../features/reports/logic/report_builders.dart';
import '../models/audit_log_model.dart';
import '../models/booking_models.dart';
import '../models/event_model.dart';
import '../models/export_models.dart';
import '../models/model_utils.dart';
import '../models/stats_models.dart';
import '../models/user_model.dart';
import '../models/volunteer_models.dart';
import 'audit_repository.dart';
import 'base_repository.dart';
import 'organizer_scope.dart';

/// M33 — reads the documents of one export. Every list query asks for
/// [ExportLogic.cap] + 1 docs: the extra one only tells that the report
/// was truncated. Indexes:
/// - bookings (organizerId, status, createdAt) — one query per organizer
///   the viewer manages (private data, #11)
/// - auditLogs (actorId, createdAt DESC); the rest use single fields.
class ReportExportRepository extends BaseRepository {
  ReportExportRepository({super.firestore, AuditRepository? audit})
    : _audit = audit ?? AuditRepository(firestore: firestore);

  final AuditRepository _audit;

  static final List<String> _held = [
    BookingStatus.confirmed.value,
    BookingStatus.refunded.value,
    BookingStatus.cancelled.value,
  ];

  Query<Map<String, dynamic>> _range(
    Query<Map<String, dynamic>> q,
    String field,
    ExportWindow w, {
    bool newest = false,
  }) => q
      .where(field, isGreaterThanOrEqualTo: Fx.ts(w.start))
      .where(field, isLessThan: Fx.ts(w.end))
      .orderBy(field, descending: newest);

  Future<List<Query<Map<String, dynamic>>>> _bookings(ExportQuery q) async {
    final pick = q.filters.organizers.keys.toSet();
    return [
      for (final id in await managedOrganizerIds(db, q.viewer))
        if (pick.isEmpty || pick.contains(id))
          _range(
            db
                .collection(FirestorePaths.bookings)
                .where('organizerId', isEqualTo: id)
                .where('status', whereIn: _held),
            'createdAt',
            q.window,
          ),
    ];
  }

  /// Bookings of every allowed organizer, oldest first, capped.
  Future<(List<BookingModel>, bool)> _bookingRows(ExportQuery q) async {
    final snaps = await Future.wait([
      for (final x in await _bookings(q)) x.limit(ExportLogic.cap + 1).get(),
    ]);
    final all = [
      for (final s in snaps)
        for (final d in s.docs) BookingModel.fromMap(d.data(), d.id),
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return (all.take(ExportLogic.cap).toList(), all.length > ExportLogic.cap);
  }

  Query<Map<String, dynamic>> _events(ExportQuery q) =>
      _range(db.collection(FirestorePaths.events), 'startAt', q.window);

  Query<Map<String, dynamic>> _users(ExportQuery q) =>
      _range(db.collection(FirestorePaths.users), 'createdAt', q.window);

  Query<Map<String, dynamic>> _logs(ExportQuery q) {
    Query<Map<String, dynamic>> x = db.collection(FirestorePaths.auditLogs);
    final actors = q.filters.organizers.keys.toList();
    if (actors.isNotEmpty) x = x.where('actorId', whereIn: actors);
    return _range(x, 'createdAt', q.window, newest: true);
  }

  /// Docs of the type's main source (`count()`: 1 read per 1,000).
  Future<int> estimate(ExportQuery q) => switch (q.type) {
    ExportType.financial || ExportType.departments => safeCall(() async {
      final n = await Future.wait([
        for (final x in await _bookings(q)) count(x),
      ]);
      return n.fold<int>(0, (a, b) => a + b);
    }),
    ExportType.events || ExportType.volunteers => count(_events(q)),
    ExportType.users => count(_users(q)),
    ExportType.audit => count(_logs(q)),
  };

  Future<(List<T>, bool)> _capped<T>(
    Query<Map<String, dynamic>> q,
    T Function(Map<String, dynamic>, String) from,
  ) async {
    final s = await q.limit(ExportLogic.cap + 1).get();
    final docs = s.docs.take(ExportLogic.cap);
    return (
      [for (final d in docs) from(d.data(), d.id)],
      s.docs.length > ExportLogic.cap,
    );
  }

  Future<List<DailyStats>> _daily(ExportWindow w) async {
    final s = await db
        .collection(FirestorePaths.stats)
        .where('date', isGreaterThanOrEqualTo: DateUtilsX.dayKey(w.start))
        .where('date', isLessThanOrEqualTo: DateUtilsX.dayKey(w.lastDay))
        .get();
    return [for (final d in s.docs) DailyStats.fromMap(d.data(), d.id)];
  }

  Future<Map<String, int>> _departmentUsers(ExportFilters f) async {
    final users = db.collection(FirestorePaths.users);
    final list = [
      for (final d in IubDirectory.departments)
        if (f.departments.isEmpty || f.departments.contains(d.code)) d.code,
    ];
    final n = await Future.wait([
      for (final c in list) count(users.where('departmentCode', isEqualTo: c)),
    ]);
    return {for (final (i, c) in list.indexed) c: n[i]};
  }

  Future<List<EventModel>> _eventsById(Iterable<String> ids) async {
    final list = ids.toList();
    final snaps = await Future.wait([
      for (var i = 0; i < list.length; i += ExportLogic.chunk)
        db
            .collection(FirestorePaths.events)
            .where(
              FieldPath.documentId,
              whereIn: list.sublist(
                i,
                i + ExportLogic.chunk > list.length
                    ? list.length
                    : i + ExportLogic.chunk,
              ),
            )
            .get(),
    ]);
    return [
      for (final s in snaps)
        for (final d in s.docs) EventModel.fromMap(d.data(), d.id),
    ];
  }

  Future<(List<VolunteerAssignment>, bool)> _assignments(
    List<String> eventIds,
  ) async {
    final out = <VolunteerAssignment>[];
    for (var i = 0; i < eventIds.length; i += ExportLogic.chunk) {
      final end = i + ExportLogic.chunk > eventIds.length
          ? eventIds.length
          : i + ExportLogic.chunk;
      final s = await db
          .collection(FirestorePaths.volunteerAssignments)
          .where('eventId', whereIn: eventIds.sublist(i, end))
          .limit(ExportLogic.cap + 1 - out.length)
          .get();
      out.addAll([
        for (final d in s.docs) VolunteerAssignment.fromMap(d.data(), d.id),
      ]);
      if (out.length > ExportLogic.cap) {
        return (out.sublist(0, ExportLogic.cap), true);
      }
    }
    return (out, false);
  }

  /// Every source the type's builder needs. [onProgress] gets 0 → 1.
  Future<ExportData> fetch(
    ExportQuery q, {
    void Function(double done)? onProgress,
  }) => safeCall(() async {
    final need = ReportBuilder.of(q.type).sources(q.filters);
    final truncated = <ExportSource>{};
    var done = 0;
    Future<T> step<T>(Future<T> f, int total) async {
      final v = await f;
      onProgress?.call(0.7 * ++done / total);
      return v;
    }

    final jobs = <ExportSource, Future<Object>>{};
    final n = need.contains(ExportSource.assignments)
        ? need.length - 1
        : need.length;
    for (final s in need) {
      final Future<Object>? job = switch (s) {
        ExportSource.bookings => _bookingRows(q),
        ExportSource.events => _capped(_events(q), EventModel.fromMap),
        ExportSource.users => _capped(_users(q), UserModel.fromMap),
        ExportSource.logs => _capped(_logs(q), AuditLogModel.fromMap),
        ExportSource.daily => _daily(q.window),
        ExportSource.departmentUsers => _departmentUsers(q.filters),
        ExportSource.assignments => null,
      };
      if (job != null) jobs[s] = step(job, n);
    }
    final results = <ExportSource, Object>{};
    for (final e in jobs.entries) {
      results[e.key] = await e.value;
    }

    List<T> list<T>(ExportSource s) {
      final r = results[s];
      if (r is (List<T>, bool)) {
        if (r.$2) truncated.add(s);
        return r.$1;
      }
      return const [];
    }

    final bookings = list<BookingModel>(ExportSource.bookings);
    final inRange = [
      for (final e in list<EventModel>(ExportSource.events))
        if (e.status != EventStatus.draft) e,
    ];
    final events = {for (final e in inRange) e.id: e};
    final missing = {
      for (final b in bookings)
        if (!events.containsKey(b.eventId) && b.eventId.isNotEmpty) b.eventId,
    };
    for (final e in await _eventsById(missing)) {
      events[e.id] = e;
    }
    onProgress?.call(0.85);
    var assignments = const <VolunteerAssignment>[];
    if (need.contains(ExportSource.assignments)) {
      final (a, cut) = await _assignments([
        for (final e in inRange)
          if (ReportBuilder.matches(e, q.filters)) e.id,
      ]);
      assignments = a;
      if (cut) truncated.add(ExportSource.assignments);
    }
    onProgress?.call(1);
    AppLogger.d(
      'Export ${q.type.name}: ${bookings.length} bookings, '
      '${inRange.length} events, ${assignments.length} assignments',
      tag: 'M33',
    );
    return ExportData(
      query: q,
      bookings: bookings,
      events: events,
      inRange: inRange,
      users: list<UserModel>(ExportSource.users),
      daily: switch (results[ExportSource.daily]) {
        final List<DailyStats> d => d,
        _ => const [],
      },
      assignments: assignments,
      logs: list<AuditLogModel>(ExportSource.logs),
      departmentUsers: switch (results[ExportSource.departmentUsers]) {
        final Map<String, int> m => m,
        _ => const {},
      },
      truncated: truncated,
    );
  });

  /// Organizer / actor picker: staff by name prefix (first 30 A–Z).
  /// Index: users (role, searchName).
  Future<List<UserModel>> organizers(String raw) => safeCall(() async {
    final q = raw.trim().toLowerCase();
    Query<Map<String, dynamic>> x = db
        .collection(FirestorePaths.users)
        .where(
          'role',
          whereIn: [
            UserRole.organizer.value,
            UserRole.admin.value,
            UserRole.superAdmin.value,
          ],
        );
    if (q.isNotEmpty) {
      x = x
          .where('searchName', isGreaterThanOrEqualTo: q)
          .where('searchName', isLessThan: '$q\uf8ff');
    }
    final s = await x.orderBy('searchName').limit(30).get();
    return [for (final d in s.docs) UserModel.fromMap(d.data(), d.id)];
  });

  /// Audit entry of a finished export. A failure is only logged: the
  /// file is already on the device.
  Future<void> logExport({
    required AuditActor actor,
    required ExportQuery query,
    required ExportResult result,
  }) async {
    try {
      await _audit.log(
        actor: actor,
        action: AuditAction.reportExported,
        targetType: 'report',
        targetId: query.type.slug,
        targetName: '${query.type.label} · ${query.window.label}',
        newValue: {
          'format': query.format.files,
          'rows': result.rows,
          'files': [for (final f in result.files) f.name],
        },
        meta: {
          'scope': ExportLogic.scope(query.type, query.filters),
          'truncated': result.warning != null,
        },
      );
    } catch (e) {
      AppLogger.d('Export audit log not saved: $e', tag: 'M33');
    }
  }
}
