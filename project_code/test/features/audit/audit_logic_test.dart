import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/services/device_meta_service.dart';
import 'package:unievent_360/features/audit/logic/audit_logic.dart';

AuditLogModel _log(
  AuditAction action, {
  Object? oldValue,
  Object? newValue,
  String? reason,
  Map<String, dynamic> meta = const {},
  String targetType = 'user',
  String targetName = 'Ahmer Ali',
}) => AuditLogModel(
  id: 'id1',
  actorId: 'sa',
  actorName: 'Super Admin',
  actorRole: UserRole.superAdmin,
  action: action,
  targetType: targetType,
  targetId: 't1',
  targetName: targetName,
  oldValue: oldValue,
  newValue: newValue,
  reason: reason,
  meta: meta,
  createdAt: DateTime.utc(2026, 10, 25, 10, 45),
);

void main() {
  group('kind / title / verb', () {
    test('role changes: promotion, demotion, scope, volunteer duty', () {
      final up = _log(
        AuditAction.roleChanged,
        oldValue: 'student',
        newValue: 'admin',
      );
      expect(AuditLogic.kind(up), AuditKind.promotion);
      expect(AuditLogic.title(up), 'Admin Promotion');
      expect(AuditLogic.verb(up), 'promoted');

      final down = _log(
        AuditAction.roleChanged,
        oldValue: 'organizer',
        newValue: 'student',
      );
      expect(AuditLogic.kind(down), AuditKind.demotion);
      expect(AuditLogic.title(down), 'Role Demotion');

      final scope = _log(
        AuditAction.roleChanged,
        oldValue: 'admin',
        newValue: 'admin',
        reason: 'Scope: Dept IT',
      );
      expect(AuditLogic.kind(scope), AuditKind.scope);
      expect(AuditLogic.detail(scope), ('Scope', 'Dept IT'));

      final duty = _log(
        AuditAction.roleChanged,
        oldValue: 'student',
        newValue: 'volunteer',
        meta: {'eventId': 'e1'},
      );
      expect(AuditLogic.title(duty), 'Volunteer Assigned');
      expect(AuditLogic.verb(duty), 'assigned as volunteer');
    });

    test('every action has a kind and a title', () {
      for (final a in AuditAction.values) {
        final l = _log(a, oldValue: 'student', newValue: 'admin');
        expect(AuditLogic.title(l), isNotEmpty);
        expect(AuditLogic.verb(l), isNotEmpty);
        expect(AuditLogic.kind(l), isA<AuditKind>());
      }
      expect(
        AuditLogic.kind(_log(AuditAction.refundProcessed)),
        AuditKind.refund,
      );
      expect(
        AuditLogic.kind(_log(AuditAction.bookingCancelled)),
        AuditKind.cancellation,
      );
      expect(
        AuditLogic.kind(_log(AuditAction.userDeactivated)),
        AuditKind.deactivation,
      );
      expect(
        AuditLogic.kind(_log(AuditAction.eventApproved)),
        AuditKind.approval,
      );
    });
  });

  group('detail / description', () {
    test('role line, amount, reason, target fallback', () {
      expect(
        AuditLogic.detail(
          _log(AuditAction.roleChanged, oldValue: 'student', newValue: 'admin'),
        ),
        ('Role', 'Student → Admin'),
      );
      expect(
        AuditLogic.detail(
          _log(AuditAction.refundProcessed, meta: {'amount': 4500}),
        ),
        ('Amount', 'Rs. 4,500'),
      );
      expect(
        AuditLogic.detail(
          _log(AuditAction.userDeactivated, reason: 'Violation of terms'),
        ),
        ('Reason', 'Violation of terms'),
      );
      expect(
        AuditLogic.detail(_log(AuditAction.eventApproved, targetType: 'event')),
        ('Target', 'Event'),
      );
      expect(
        AuditLogic.detail(
          _log(
            AuditAction.paymentModeChanged,
            oldValue: 'sandbox',
            newValue: 'live',
          ),
        ),
        ('Mode', 'Sandbox (test) → Live'),
      );
      final export = _log(
        AuditAction.reportExported,
        targetType: 'report',
        targetName: 'Financial Report · Oct 1 – Oct 25, 2026',
        newValue: {'format': 'PDF + CSV', 'rows': 120, 'files': <String>[]},
      );
      expect(AuditLogic.detail(export), ('Format', 'PDF + CSV · 120 rows'));
      expect(AuditLogic.title(export), 'Report Exported');
      expect(AuditLogic.kind(export), AuditKind.settings);
      expect(
        AuditLogic.description(export),
        'Super Admin exported Financial Report · Oct 1 – Oct 25, 2026.',
      );
    });

    test('description sentence', () {
      expect(
        AuditLogic.description(
          _log(AuditAction.roleChanged, oldValue: 'student', newValue: 'admin'),
        ),
        'Super Admin promoted Ahmer Ali from Student to Admin.',
      );
      expect(
        AuditLogic.description(
          _log(AuditAction.userDeactivated, reason: 'Spam'),
        ),
        'Super Admin deactivated user Ahmer Ali. Reason: Spam',
      );
    });
  });

  group('diff', () {
    test('maps: only changed keys, humanized, skips updatedAt', () {
      final d = AuditLogic.diff(
        _log(
          AuditAction.settingsChanged,
          oldValue: {'holdMinutes': 10, 'paymentMode': 'live', 'updatedAt': 1},
          newValue: {'holdMinutes': 15, 'paymentMode': 'live', 'updatedAt': 2},
        ),
      );
      expect(d, hasLength(1));
      expect(d.single.field, 'Hold minutes');
      expect(d.single.oldValue, '10');
      expect(d.single.newValue, '15');
    });

    test('scalars per action', () {
      final role = AuditLogic.diff(
        _log(AuditAction.roleChanged, oldValue: 'student', newValue: 'admin'),
      );
      expect(role.single.field, 'Role');
      expect(role.single.newValue, 'Admin');

      final active = AuditLogic.diff(
        _log(AuditAction.userDeactivated, oldValue: true, newValue: false),
      );
      expect(active.single.oldValue, 'Active');
      expect(active.single.newValue, 'Deactivated');

      final refund = AuditLogic.diff(
        _log(
          AuditAction.refundProcessed,
          oldValue: 'confirmed',
          newValue: 'refunded',
          meta: {'amount': 500, 'seats': 2},
        ),
      );
      expect(refund.map((c) => c.field), ['Booking status', 'Seats', 'Refund']);

      final start = Timestamp.fromDate(DateTime.utc(2026, 11, 2, 5));
      final post = AuditLogic.diff(
        _log(AuditAction.postponeApproved, oldValue: start, newValue: start),
      );
      expect(post.single.field, 'Start time');
      expect(post.single.newValue, 'Nov 2, 2026 • 10:00 AM');

      final venue = AuditLogic.diff(
        _log(
          AuditAction.venueUpdated,
          meta: {
            'fields': ['capacity', 'mapLink'],
          },
        ),
      );
      expect(venue.map((c) => c.field), ['Capacity', 'Map link']);

      expect(AuditLogic.diff(_log(AuditAction.eventCompleted)), isEmpty);
    });

    test('value formatting', () {
      expect(AuditLogic.value(null), '—');
      expect(AuditLogic.value(''), '—');
      expect(AuditLogic.value(true), 'Yes');
      expect(AuditLogic.value(12500), '12,500');
      expect(AuditLogic.value(['a', 'b']), 'a, b');
      expect(AuditLogic.value({'a': 1}), 'a: 1');
      expect(AuditLogic.value('x' * 200).length, 120);
    });
  });

  group('search & filter', () {
    test('search parse: name prefix vs exact id', () {
      expect(AuditSearch.parse('  '), AuditSearch.none);
      final name = AuditSearch.parse('Ahmer Ali');
      expect(name.kind, AuditSearchKind.name);
      expect(name.value, 'ahmer ali');
      final id = AuditSearch.parse('e4f8b2c97a914d3e9f1c');
      expect(id.kind, AuditSearchKind.id);
      expect(id.value, 'e4f8b2c97a914d3e9f1c');
      expect(AuditSearch.parse('Ahmer').kind, AuditSearchKind.name);
    });

    test('windows in PKT', () {
      final now = DateTime.utc(2026, 10, 20, 10); // 3 PM PKT
      final month = const AuditFilter().window(now);
      expect(month.start, DateTime.utc(2026, 9, 30, 19));
      expect(month.end, isNull);

      final today = const AuditFilter(span: AuditSpan.today).window(now);
      expect(today.start, DateTime.utc(2026, 10, 19, 19));

      final week = const AuditFilter(span: AuditSpan.last7).window(now);
      expect(week.start, DateTime.utc(2026, 10, 13, 19));

      expect(
        const AuditFilter(span: AuditSpan.allTime).window(now).start,
        isNull,
      );

      final custom = const AuditFilter().withSpan(
        AuditSpan.custom,
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 5),
      );
      final w = custom.window(now);
      expect(w.start, DateTime.utc(2026, 9, 30, 19));
      expect(w.end, DateTime.utc(2026, 10, 5, 19));
      expect(custom.rangeLabel(now), 'Oct 1, 2026 - Oct 5, 2026');
    });

    test('labels and equality', () {
      final now = DateTime.utc(2026, 10, 20, 10);
      expect(const AuditFilter().rangeLabel(now), 'Oct 1, 2026 - Oct 20, 2026');
      expect(
        const AuditFilter(span: AuditSpan.allTime).rangeLabel(now),
        'All time',
      );
      const a = AuditFilter();
      final b = a.withAction(AuditAction.roleChanged);
      expect(b == a, isFalse);
      expect(b.withAction(null), a);
      expect(b.narrowed, isTrue);
      expect(a.withSearch(AuditSearch.parse('x')).searching, isTrue);
      // A non-custom span drops custom dates.
      final c = a.withSpan(
        AuditSpan.custom,
        from: DateTime(2026),
        to: DateTime(2026, 2),
      );
      expect(c.withSpan(AuditSpan.thisMonth), a);
    });
  });

  test('csv + file name', () {
    final csv = AuditLogic.csv([
      _log(
        AuditAction.userDeactivated,
        reason: 'Spam, abuse',
        meta: {'device': 'Pixel 8 · Android 15'},
      ),
    ]);
    final lines = csv.trim().split('\n');
    expect(lines.first, startsWith('Event ID,Time (PKT),Action'));
    expect(lines.last, contains('2026-10-25T15:45:00'));
    expect(lines.last, contains('"Spam, abuse"'));
    expect(lines.last, contains('Pixel 8 · Android 15'));
    expect(
      AuditLogic.fileName(DateTime.utc(2026, 10, 25, 20), 'csv'),
      'unievent-audit-logs-20261026.csv',
    );
  });

  test('time labels in PKT (full and phone)', () {
    final d = DateTime.utc(2026, 10, 25, 20, 5);
    expect(AuditLogic.when(d), startsWith('Oct 26, 2026 at 1:05'));
    expect(AuditLogic.whenShort(d), startsWith('26 Oct · 1:05'));
  });

  test('device label', () {
    expect(
      DeviceMeta.format('iPhone 16 Pro', 'iOS 18.2', '1.0.0', '3'),
      'iPhone 16 Pro · iOS 18.2 · v1.0.0 (3)',
    );
    expect(
      DeviceMeta.format('Chrome', 'Web', '1.0.0', '1.0.0'),
      'Chrome · Web · v1.0.0',
    );
    expect(DeviceMeta.format('Pixel', '', '', ''), 'Pixel');
    expect(AuditLogic.device(_log(AuditAction.eventApproved)), 'Not recorded');
  });
}
