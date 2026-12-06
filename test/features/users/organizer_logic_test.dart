import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/users/logic/organizer_logic.dart';
import 'package:unievent_360/features/users/logic/user_admin_logic.dart';

import '../../helpers/user_admin_fakes.dart';

UserModel org(
  String uid, {
  bool active = true,
  int events = 0,
  int sum = 0,
  int count = 0,
  DateTime? since,
  String? name,
}) => UserModel.fromMap({
  ...testUser(uid, UserRole.organizer, name: name, active: active).toMap(),
  'eventsOrganized': events,
  'ratingSum': sum,
  'ratingCount': count,
  'organizerSince': since == null ? null : Timestamp.fromDate(since),
}, uid);

EventModel event(String id, EventStatus status, DateTime start) => EventModel(
  id: id,
  title: id,
  startAt: start,
  endAt: start.add(const Duration(hours: 2)),
  status: status,
);

AuditLogModel log(String email) => AuditLogModel(
  id: 'l1',
  actorId: 'ad',
  actorName: 'Admin',
  actorRole: UserRole.admin,
  action: AuditAction.roleChanged,
  targetType: 'user',
  targetId: 's1',
  targetName: 'Riya Khan',
  createdAt: DateTime.utc(2026, 10, 1),
  newValue: 'organizer',
  meta: {'email': email},
);

void main() {
  final riya = org(
    'r',
    name: 'Riya',
    events: 24,
    sum: 110,
    count: 24,
    since: DateTime.utc(2024, 10, 5),
  );
  final ali = org(
    'a',
    name: 'Ali',
    events: 20,
    sum: 98,
    count: 20,
    since: DateTime.utc(2024, 11, 2),
  );
  final off = org(
    'o',
    name: 'Off',
    active: false,
    events: 99,
    sum: 5,
    count: 1,
  );
  final fresh = org('f', name: 'Fresh');

  test('labels', () {
    expect(OrganizerLogic.sinceLabel(riya), 'Since Oct 2024');
    expect(OrganizerLogic.ratingLabel(riya.avgRating), '4.6');
    expect(OrganizerLogic.ratingLabel(fresh.avgRating), '—');
    expect(OrganizerLogic.eventsLabel(1), '1 event');
    expect(OrganizerLogic.eventsLabel(24), '24 events');
  });

  test('since falls back to the account date', () {
    expect(OrganizerLogic.since(fresh), fresh.createdAt);
  });

  test('sorted: active first, then the chosen order', () {
    final list = [off, fresh, ali, riya];
    List<String> names(OrganizerSort s) =>
        OrganizerLogic.sorted(list, s).map((u) => u.name).toList();
    expect(names(OrganizerSort.events), ['Riya', 'Ali', 'Fresh', 'Off']);
    expect(names(OrganizerSort.rating), ['Ali', 'Riya', 'Fresh', 'Off']);
    expect(names(OrganizerSort.added), ['Fresh', 'Ali', 'Riya', 'Off']);
  });

  test('summary counts active organizers with a weighted rating', () {
    final s = OrganizerLogic.summary([riya, ali, off, fresh]);
    expect(s.active, 3);
    expect(s.events, 44);
    expect(s.avgRating, closeTo(208 / 44, 1e-9));
    expect(
      OrganizerLogic.summaryLine(s),
      "They've organized 44 events with an avg. rating of 4.7",
    );
    expect(
      OrganizerLogic.summaryLine(OrganizerLogic.summary([fresh])),
      "They've organized 0 events · no ratings yet",
    );
  });

  test('activeUpcoming keeps live / upcoming venue-holding events', () {
    final now = DateTime.utc(2026, 10, 19, 12);
    final list = OrganizerLogic.activeUpcoming([
      event('later', EventStatus.approved, now.add(const Duration(days: 9))),
      event('soon', EventStatus.pending, now.add(const Duration(days: 1))),
      event(
        'live',
        EventStatus.approved,
        now.subtract(const Duration(hours: 1)),
      ),
      event(
        'past',
        EventStatus.approved,
        now.subtract(const Duration(days: 3)),
      ),
      event('gone', EventStatus.cancelled, now.add(const Duration(days: 2))),
    ], now);
    expect(list.map((e) => e.id), ['live', 'soon', 'later']);
  });

  test('suggestion reasons', () {
    UserModel member(UserRole role, int n) => UserModel.fromMap({
      ...testUser('m', role).toMap(),
      'eventsAttended': n,
    }, 'm');
    expect(
      OrganizerLogic.suggestionReason(member(UserRole.student, 7)),
      'High event attendance',
    );
    expect(
      OrganizerLogic.suggestionReason(member(UserRole.student, 1)),
      'Attended 1 event',
    );
    expect(
      OrganizerLogic.suggestionReason(member(UserRole.student, 0)),
      'Active student',
    );
    expect(
      OrganizerLogic.suggestionReason(member(UserRole.volunteer, 6)),
      'Helped in 6 events',
    );
  });

  test('promotion line shows the roll from the email', () {
    expect(
      OrganizerLogic.promotionLine(log('s23bscs1m01009@iub.edu.pk')),
      'You promoted Riya Khan (S23BSCS1M01009) to Organizer',
    );
    expect(
      OrganizerLogic.promotionLine(log('riya@gmail.com')),
      'You promoted Riya Khan to Organizer',
    );
  });

  group('Make Organizer / Demote rules', () {
    final admin = testUser('ad', UserRole.admin);
    final sa = testUser('sa', UserRole.superAdmin);
    final student = testUser('s', UserRole.student);
    final volunteer = testUser('v', UserRole.volunteer);
    final organizer = testUser('o', UserRole.organizer);

    test('admin makes students / volunteers organizers', () {
      expect(
        UserAdminLogic.allowed(admin, student, UserAction.makeOrganizer),
        isTrue,
      );
      expect(
        UserAdminLogic.allowed(admin, volunteer, UserAction.makeOrganizer),
        isTrue,
      );
      expect(
        UserAdminLogic.allowed(admin, organizer, UserAction.makeOrganizer),
        isFalse,
      );
      expect(
        UserAdminLogic.allowed(admin, sa, UserAction.makeOrganizer),
        isFalse,
      );
    });

    test('only organizers can be demoted', () {
      expect(
        UserAdminLogic.allowed(admin, organizer, UserAction.demote),
        isTrue,
      );
      expect(
        UserAdminLogic.allowed(admin, student, UserAction.demote),
        isFalse,
      );
      expect(UserAdminLogic.allowed(sa, organizer, UserAction.demote), isTrue);
    });

    test('roleFor picks the fixed role', () {
      expect(UserAction.makeOrganizer.roleFor(null), UserRole.organizer);
      expect(UserAction.demote.roleFor(null), UserRole.student);
      expect(
        UserAction.changeRole.roleFor(UserRole.volunteer),
        UserRole.volunteer,
      );
      expect(UserAction.deactivate.roleFor(null), isNull);
    });
  });
}
