import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/data/models/payment_models.dart';
import 'package:unievent_360/data/services/cloudinary_service.dart';
import 'package:unievent_360/data/services/payment_gateway.dart';
import 'package:unievent_360/providers/settings_provider.dart';

import 'discovery_fakes.dart';
import 'event_details_fakes.dart';

/// Rich event owned by organizer 'org'.
EventModel bookableEvent({String id = 'ai', bool free = false}) {
  final e = richEvent(id: id).copyWith(organizerId: 'org', isFree: free);
  return free
      ? e.copyWith(
          tiers: {
            for (final t in e.tiers.values)
              t.id: TicketTier(
                id: t.id,
                name: t.name,
                studentPrice: 0,
                outsiderPrice: 0,
                capacity: t.capacity,
                order: t.order,
              ),
          },
        )
      : e;
}

/// Event + inventory (+ settings) in a fresh fake Firestore.
Future<FakeFirebaseFirestore> seedBookingDb({
  EventModel? event,
  AppSettings settings = const AppSettings(),
  Map<String, int> sold = const {},
}) async {
  final db = FakeFirebaseFirestore();
  final e = event ?? bookableEvent();
  await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  for (final t in e.tiers.values) {
    await db
        .doc(FirestorePaths.inventoryTier(e.id, t.id))
        .set(
          InventoryModel(
            tierId: t.id,
            name: t.name,
            capacity: t.capacity,
            sold: sold[t.id] ?? 0,
          ).toMap(),
        );
  }
  await db.doc(FirestorePaths.settingsApp).set(settings.toMap());
  return db;
}

/// Receipt uploads without the network.
/// [offline] returns '' so widget tests never load a network image.
class FakeCloudinary extends CloudinaryService {
  FakeCloudinary({this.offline = false});

  final bool offline;
  int uploads = 0;

  @override
  Future<String> uploadImage(XFile file, {String folder = 'misc'}) async {
    uploads++;
    if (offline) return '';
    return 'https://res.cloudinary.com/demo/$folder/receipt$uploads.jpg';
  }
}

/// Gateway that answers instantly.
class InstantGateway implements PaymentGateway {
  InstantGateway({this.failure});

  final PaymentFailure? failure;

  @override
  Future<PaymentResult> pay(PaymentRequest request) async => PaymentResult(
    transactionId: 'TXN_TEST_1',
    at: discoNow,
    failure: failure,
  );
}

/// A booking of event 'ai' by 'stu' (2 × General, Rs. 1000).
BookingModel paidBooking({
  BookingStatus status = BookingStatus.reserved,
  DateTime? reservedUntil,
  PaymentProof? payment,
  String? rejectionReason,
  int total = 1000,
  String holderRoll = 'S23BINFT1M01017',
}) => BookingModel(
  id: 'ai_stu',
  bookingCode: 'UE2510254789',
  orderId: 'order1',
  organizerId: 'org',
  holderName: 'Ahmer Ali',
  holderRoll: holderRoll,
  userId: 'stu',
  eventId: 'ai',
  eventTitle: 'AI for Tomorrow',
  eventStartAt: nov(5, 15),
  venueName: 'IUB Main Auditorium',
  tierId: 'general',
  tierName: 'General',
  quantity: 2,
  unitPrice: total ~/ 2,
  total: total,
  status: status,
  reservedUntil: reservedUntil ?? discoNow.add(const Duration(minutes: 10)),
  payment: payment,
  rejectionReason: rejectionReason,
  createdAt: discoNow,
);

PaymentProof proof({String reference = 'TID12345'}) => PaymentProof(
  payerName: 'Ahmer Ali',
  payerAccount: '03001234567',
  reference: reference,
  proofUrl: 'https://res.cloudinary.com/demo/payments/r.jpg',
  submittedAt: discoNow,
);

const payoutAll = PayoutAccounts(
  organizerId: 'org',
  organizerName: 'CS Society',
  jazzcash: WalletAccount(number: '03001112223', title: 'CS Society'),
  bank: BankAccount(
    bankName: 'HBL',
    title: 'CS Society',
    iban: 'PK36SCBL0000001123456702',
  ),
);

/// Settings without a Firestore listener; change them with [set].
class FakeSettings extends SettingsProvider {
  FakeSettings(super.repo, [this._now = const AppSettings()])
    : super(enabled: false);

  AppSettings _now;

  @override
  AppSettings get settings => _now;

  void set(AppSettings s) {
    _now = s;
    notifyListeners();
  }
}
