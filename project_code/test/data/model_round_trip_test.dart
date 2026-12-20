import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/models.dart';

/// toMap() → fromMap() must give back the SAME object.
/// Catches typos in field names (the #1 cause of "data not showing" bugs).
void main() {
  // Local times: Firestore Timestamps always come back as LOCAL DateTimes.
  final t1 = DateTime(2026, 10, 20, 9);
  final t2 = DateTime(2026, 10, 20, 13);

  test('UserModel', () {
    const u = UserModel(
      uid: 'u1',
      name: 'Ahmer Ali',
      searchName: 'ahmer ali',
      email: 'a@iub.edu.pk',
      phone: '03001234567',
      rollNumber: 'S23BINFT1M01017',
      departmentCode: 'IT',
      departmentName: 'Department of Information Technology',
      facultyCode: 'FOC',
      facultyName: 'Faculty of Computing',
      role: UserRole.organizer,
      interestTags: ['tech', 'sports'],
      eventsAttended: 3,
      certificatesCount: 2,
    );
    expect(UserModel.fromMap(u.toMap(), 'u1'), u);
  });

  test('EventModel with tiers and speakers', () {
    final e = EventModel(
      id: 'e1',
      title: 'Tech Fest',
      description: 'Biggest IT event',
      category: 'tech',
      level: EventLevel.department,
      departmentCode: 'IT',
      organizerId: 'o1',
      organizerName: 'IT Society',
      venueId: 'v1',
      venueName: 'Main Auditorium',
      venueLat: 29.37,
      venueLng: 71.76,
      startAt: t1,
      endAt: t2,
      ticketMode: TicketMode.tiers,
      tiers: const {
        'vip': TicketTier(
          id: 'vip',
          name: 'VIP',
          studentPrice: 500,
          outsiderPrice: 800,
          capacity: 50,
          perks: ['Front row'],
        ),
      },
      totalCapacity: 50,
      speakers: const [SpeakerModel(id: 's1', name: 'Sir Wahaj Ali')],
      interestTags: const ['tech'],
      status: EventStatus.approved,
    );
    expect(EventModel.fromMap(e.toMap(), 'e1'), e);
  });

  test('BookingModel', () {
    final b = BookingModel(
      id: 'b1',
      bookingCode: 'UE2610201234',
      holderName: 'Ahmer Ali',
      eventId: 'e1',
      eventTitle: 'Tech Fest',
      eventStartAt: t1,
      tierId: 'vip',
      tierName: 'VIP',
      createdAt: t1,
      userId: 'u1',
      quantity: 2,
      unitPrice: 500,
      total: 1000,
      transactionId: 'TXN_261020_K7Q2M',
      status: BookingStatus.confirmed,
    );
    expect(BookingModel.fromMap(b.toMap(), 'b1'), b);
  });

  test('TicketModel', () {
    final t = TicketModel(
      ticketId: 'tk1',
      bookingId: 'b1',
      bookingCode: 'UE2610201234',
      eventId: 'e1',
      eventTitle: 'Tech Fest',
      eventStartAt: t1,
      holderName: 'Ahmer Ali',
      tierId: 'vip',
      tierName: 'VIP',
      createdAt: t1,
      userId: 'u1',
      price: 450,
      status: TicketStatus.used,
      usedAt: t2,
      usedBy: 'vol1',
    );
    expect(TicketModel.fromMap(t.toMap(), 'tk1'), t);
  });

  test('NotificationModel', () {
    final n = NotificationModel(
      id: 'n1',
      userId: 'u1',
      title: 'Booking confirmed',
      body: 'See you at Tech Fest!',
      createdAt: t1,
      type: 'bookingConfirmed',
      category: NotificationCategory.bookings,
      route: '/ticket/tk1',
      data: const {'eventId': 'e1'},
      createdBy: 'u1',
    );
    expect(NotificationModel.fromMap(n.toMap(), 'n1'), n);
  });

  test('AppSettings: round trip, and missing doc gives defaults', () {
    final s = AppSettings.defaults.copyWith(
      paymentMode: PaymentMode.live,
      maintenanceMode: true,
      maxTicketsPerUserPerEvent: 3,
    );
    expect(AppSettings.fromMap(s.toMap()), s);
    expect(AppSettings.fromMap(const {}), AppSettings.defaults);
    expect(s.publicPart.maintenanceMode, isTrue);
  });

  test('Unknown enum values fall back safely', () {
    expect(UserRole.fromValue('hacker'), UserRole.student);
    expect(EventStatus.fromValue(null), EventStatus.draft);
  });
}
