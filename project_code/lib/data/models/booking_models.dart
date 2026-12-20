import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import 'model_utils.dart';

/// `bookings.refund` — filled when the organizer processes a refund.
class RefundInfo extends Equatable {
  const RefundInfo({
    required this.amount,
    required this.reason,
    required this.processedBy,
    required this.processedAt,
    this.note,
  });

  final int amount;
  final String reason;
  final String? note;
  final String processedBy;
  final DateTime processedAt;

  factory RefundInfo.fromMap(Map<String, dynamic> m) => RefundInfo(
    amount: Fx.integer(m['amount']),
    reason: Fx.str(m['reason']),
    note: Fx.strOrNull(m['note']),
    processedBy: Fx.str(m['processedBy']),
    processedAt: Fx.date(m['processedAt']),
  );

  Map<String, dynamic> toMap() => {
    'amount': amount,
    'reason': reason,
    'note': note,
    'processedBy': processedBy,
    'processedAt': Fx.ts(processedAt),
  };

  @override
  List<Object?> get props => [amount, reason, note, processedBy, processedAt];
}

/// `bookings.payment` — live mode proof sent by the student: who paid,
/// from which account, the wallet / bank transaction ID and the receipt.
class PaymentProof extends Equatable {
  const PaymentProof({
    required this.payerName,
    required this.payerAccount,
    required this.reference,
    required this.proofUrl,
    required this.submittedAt,
  });

  final String payerName;
  final String payerAccount;

  /// Transaction ID (TID), always UPPERCASE.
  final String reference;
  final String proofUrl;
  final DateTime submittedAt;

  factory PaymentProof.fromMap(Map<String, dynamic> m) => PaymentProof(
    payerName: Fx.str(m['payerName']),
    payerAccount: Fx.str(m['payerAccount']),
    reference: Fx.str(m['reference']),
    proofUrl: Fx.str(m['proofUrl']),
    submittedAt: Fx.date(m['submittedAt']),
  );

  Map<String, dynamic> toMap() => {
    'payerName': payerName,
    'payerAccount': payerAccount,
    'reference': reference,
    'proofUrl': proofUrl,
    'submittedAt': Fx.ts(submittedAt),
  };

  @override
  List<Object?> get props => [
    payerName,
    payerAccount,
    reference,
    proofUrl,
    submittedAt,
  ];
}

/// `bookings/{eventId}_{uid}` — one order (can hold several seats/tickets).
class BookingModel extends Equatable {
  const BookingModel({
    required this.id,
    required this.bookingCode,
    required this.holderName,
    required this.eventId,
    required this.eventTitle,
    required this.eventStartAt,
    required this.tierId,
    required this.tierName,
    required this.createdAt,
    this.userId,
    this.orderId = '',
    this.organizerId,
    this.holderRoll,
    this.venueName = '',
    this.quantity = 1,
    this.pricingType = PricingType.student,
    this.unitPrice = 0,
    this.total = 0,
    this.channel = BookingChannel.online,
    this.paymentMethod = PaymentMethod.sandbox,
    this.paymentMode = PaymentMode.sandbox,
    this.transactionId,
    this.payment,
    this.status = BookingStatus.reserved,
    this.reservedUntil,
    this.fromWaitlist = false,
    this.refund,
    this.issuedBy,
    this.rejectionReason,
    this.verifiedBy,
    this.confirmedAt,
    this.updatedAt,
    this.cancelledSeats = 0,
  });

  final String id;
  final String bookingCode;

  /// Random id of this order — ticket ids are `{orderId}_{seat}`.
  final String orderId;

  /// Organizer of the event (verifies live payments).
  final String? organizerId;

  /// Null for walk-in guests without an account.
  final String? userId;
  final String holderName;
  final String? holderRoll;
  final String eventId;
  final String eventTitle;
  final DateTime eventStartAt;
  final String venueName;
  final String tierId;
  final String tierName;
  final int quantity;
  final PricingType pricingType;
  final int unitPrice;

  /// unitPrice × quantity (no discounts in this app).
  final int total;
  final BookingChannel channel;
  final PaymentMethod paymentMethod;
  final PaymentMode paymentMode;
  final String? transactionId;
  final PaymentProof? payment;
  final BookingStatus status;
  final DateTime? reservedUntil;
  final bool fromWaitlist;
  final RefundInfo? refund;

  /// Organizer uid who issued a walk-in ticket.
  final String? issuedBy;
  final String? rejectionReason;

  /// Organizer / admin uid who checked a live payment.
  final String? verifiedBy;
  final DateTime? confirmedAt;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// M08 — seats the student cancelled one by one (read-only here: the
  /// cancel transaction writes it, so it is not part of [toMap]).
  final int cancelledSeats;

  /// Seats that still hold a ticket.
  int get activeSeats => quantity - cancelledSeats;

  /// Money already given back (self-cancel or an earlier refund).
  int get refundedAmount => refund?.amount ?? 0;

  /// A reserved (unpaid) booking whose hold time has passed (lazy expiry).
  bool isReservationExpiredAt(DateTime now) =>
      status == BookingStatus.reserved &&
      reservedUntil != null &&
      !reservedUntil!.isAfter(now);

  bool get isConfirmed => status == BookingStatus.confirmed;
  bool get isPending => status == BookingStatus.pending;

  factory BookingModel.fromMap(
    Map<String, dynamic> m,
    String id,
  ) => BookingModel(
    id: id,
    bookingCode: Fx.str(m['bookingCode']),
    orderId: Fx.str(m['orderId']),
    organizerId: Fx.strOrNull(m['organizerId']),
    userId: Fx.strOrNull(m['userId']),
    holderName: Fx.str(m['holderName']),
    holderRoll: Fx.strOrNull(m['holderRoll']),
    eventId: Fx.str(m['eventId']),
    eventTitle: Fx.str(m['eventTitle']),
    eventStartAt: Fx.date(m['eventStartAt']),
    venueName: Fx.str(m['venueName']),
    tierId: Fx.str(m['tierId']),
    tierName: Fx.str(m['tierName']),
    quantity: Fx.integer(m['quantity'], 1),
    pricingType: PricingType.fromValue(Fx.strOrNull(m['pricingType'])),
    unitPrice: Fx.integer(m['unitPrice']),
    total: Fx.integer(m['total']),
    channel: BookingChannel.fromValue(Fx.strOrNull(m['channel'])),
    paymentMethod: PaymentMethod.fromValue(Fx.strOrNull(m['paymentMethod'])),
    paymentMode: PaymentMode.fromValue(Fx.strOrNull(m['paymentMode'])),
    transactionId: Fx.strOrNull(m['transactionId']),
    payment: m['payment'] is Map
        ? PaymentProof.fromMap(Fx.map(m['payment']))
        : null,
    status: BookingStatus.fromValue(Fx.strOrNull(m['status'])),
    reservedUntil: Fx.dateOrNull(m['reservedUntil']),
    fromWaitlist: Fx.boolean(m['fromWaitlist']),
    refund: m['refund'] is Map ? RefundInfo.fromMap(Fx.map(m['refund'])) : null,
    issuedBy: Fx.strOrNull(m['issuedBy']),
    rejectionReason: Fx.strOrNull(m['rejectionReason']),
    verifiedBy: Fx.strOrNull(m['verifiedBy']),
    confirmedAt: Fx.dateOrNull(m['confirmedAt']),
    createdAt: Fx.date(m['createdAt']),
    updatedAt: Fx.dateOrNull(m['updatedAt']),
    cancelledSeats: Fx.integer(m['cancelledSeats']),
  );

  /// Exactly the keys allowed by `firestore.rules` (validReserve).
  Map<String, dynamic> toMap() => {
    'bookingCode': bookingCode,
    'orderId': orderId,
    'userId': userId,
    'organizerId': organizerId,
    'holderName': holderName,
    'holderRoll': holderRoll,
    'eventId': eventId,
    'eventTitle': eventTitle,
    'eventStartAt': Fx.ts(eventStartAt),
    'venueName': venueName,
    'tierId': tierId,
    'tierName': tierName,
    'quantity': quantity,
    'pricingType': pricingType.value,
    'unitPrice': unitPrice,
    'total': total,
    'channel': channel.value,
    'paymentMethod': paymentMethod.value,
    'paymentMode': paymentMode.value,
    'transactionId': transactionId,
    'payment': payment?.toMap(),
    'status': status.value,
    'reservedUntil': Fx.tsOrNull(reservedUntil),
    'fromWaitlist': fromWaitlist,
    'refund': refund?.toMap(),
    'issuedBy': issuedBy,
    'rejectionReason': rejectionReason,
    'verifiedBy': verifiedBy,
    'confirmedAt': Fx.tsOrNull(confirmedAt),
    'createdAt': Fx.ts(createdAt),
    'updatedAt': Fx.tsOrNull(updatedAt),
  };

  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  BookingModel copyWith({
    BookingStatus? status,
    PaymentMethod? paymentMethod,
    PaymentMode? paymentMode,
    String? transactionId,
    PaymentProof? payment,
    DateTime? reservedUntil,
    RefundInfo? refund,
    String? rejectionReason,
  }) => BookingModel(
    id: id,
    bookingCode: bookingCode,
    orderId: orderId,
    organizerId: organizerId,
    userId: userId,
    holderName: holderName,
    holderRoll: holderRoll,
    eventId: eventId,
    eventTitle: eventTitle,
    eventStartAt: eventStartAt,
    venueName: venueName,
    tierId: tierId,
    tierName: tierName,
    quantity: quantity,
    pricingType: pricingType,
    unitPrice: unitPrice,
    total: total,
    channel: channel,
    paymentMethod: paymentMethod ?? this.paymentMethod,
    paymentMode: paymentMode ?? this.paymentMode,
    transactionId: transactionId ?? this.transactionId,
    payment: payment ?? this.payment,
    status: status ?? this.status,
    reservedUntil: reservedUntil ?? this.reservedUntil,
    fromWaitlist: fromWaitlist,
    refund: refund ?? this.refund,
    issuedBy: issuedBy,
    rejectionReason: rejectionReason ?? this.rejectionReason,
    verifiedBy: verifiedBy,
    confirmedAt: confirmedAt,
    createdAt: createdAt,
    updatedAt: updatedAt,
    cancelledSeats: cancelledSeats,
  );

  @override
  List<Object?> get props => [
    id,
    bookingCode,
    orderId,
    organizerId,
    userId,
    holderName,
    holderRoll,
    eventId,
    eventTitle,
    eventStartAt,
    venueName,
    tierId,
    tierName,
    quantity,
    pricingType,
    unitPrice,
    total,
    channel,
    paymentMethod,
    paymentMode,
    transactionId,
    payment,
    status,
    reservedUntil,
    fromWaitlist,
    refund,
    issuedBy,
    rejectionReason,
    verifiedBy,
    confirmedAt,
    createdAt,
    updatedAt,
    cancelledSeats,
  ];
}

/// `tickets/{ticketId}` — one seat = one ticket = one QR code.
class TicketModel extends Equatable {
  const TicketModel({
    required this.ticketId,
    required this.bookingId,
    required this.bookingCode,
    required this.eventId,
    required this.eventTitle,
    required this.eventStartAt,
    required this.holderName,
    required this.tierId,
    required this.tierName,
    required this.createdAt,
    this.venueName = '',
    this.userId,
    this.organizerId,
    this.price = 0,
    this.seat = 1,
    this.isGuest = false,
    this.walkIn = false,
    this.status = TicketStatus.active,
    this.usedAt,
    this.usedBy,
    this.usedGate,
  });

  final String ticketId;
  final String bookingId;
  final String bookingCode;
  final String eventId;
  final String eventTitle;
  final DateTime eventStartAt;
  final String venueName;
  final String? userId;
  final String? organizerId;
  final String holderName;
  final String tierId;
  final String tierName;
  final int price;

  /// 1-based seat number inside the order.
  final int seat;
  final bool isGuest;

  /// M17: sold at the venue (M20 walk-in) → "Walk-in" in the live feed.
  final bool walkIn;
  final TicketStatus status;
  final DateTime? usedAt;
  final String? usedBy;
  final String? usedGate;
  final DateTime createdAt;

  bool get isActive => status == TicketStatus.active;
  bool get isUsed => status == TicketStatus.used;

  factory TicketModel.fromMap(Map<String, dynamic> m, String id) => TicketModel(
    ticketId: id,
    bookingId: Fx.str(m['bookingId']),
    bookingCode: Fx.str(m['bookingCode']),
    eventId: Fx.str(m['eventId']),
    eventTitle: Fx.str(m['eventTitle']),
    eventStartAt: Fx.date(m['eventStartAt']),
    venueName: Fx.str(m['venueName']),
    userId: Fx.strOrNull(m['userId']),
    organizerId: Fx.strOrNull(m['organizerId']),
    holderName: Fx.str(m['holderName']),
    tierId: Fx.str(m['tierId']),
    tierName: Fx.str(m['tierName']),
    price: Fx.integer(m['price']),
    seat: Fx.integer(m['seat'], 1),
    isGuest: Fx.boolean(m['isGuest']),
    walkIn: Fx.boolean(m['walkIn']),
    status: TicketStatus.fromValue(Fx.strOrNull(m['status'])),
    usedAt: Fx.dateOrNull(m['usedAt']),
    usedBy: Fx.strOrNull(m['usedBy']),
    usedGate: Fx.strOrNull(m['usedGate']),
    createdAt: Fx.date(m['createdAt']),
  );

  Map<String, dynamic> toMap() => {
    'ticketId': ticketId,
    'bookingId': bookingId,
    'bookingCode': bookingCode,
    'eventId': eventId,
    'eventTitle': eventTitle,
    'eventStartAt': Fx.ts(eventStartAt),
    'venueName': venueName,
    'userId': userId,
    'organizerId': organizerId,
    'holderName': holderName,
    'tierId': tierId,
    'tierName': tierName,
    'price': price,
    'seat': seat,
    'isGuest': isGuest,
    'walkIn': walkIn,
    'status': status.value,
    'usedAt': Fx.tsOrNull(usedAt),
    'usedBy': usedBy,
    'usedGate': usedGate,
    'createdAt': Fx.ts(createdAt),
  };

  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
  };

  TicketModel copyWith({
    TicketStatus? status,
    DateTime? usedAt,
    String? usedBy,
    String? usedGate,
  }) => TicketModel(
    ticketId: ticketId,
    bookingId: bookingId,
    bookingCode: bookingCode,
    eventId: eventId,
    eventTitle: eventTitle,
    eventStartAt: eventStartAt,
    venueName: venueName,
    userId: userId,
    organizerId: organizerId,
    holderName: holderName,
    tierId: tierId,
    tierName: tierName,
    price: price,
    seat: seat,
    isGuest: isGuest,
    walkIn: walkIn,
    status: status ?? this.status,
    usedAt: usedAt ?? this.usedAt,
    usedBy: usedBy ?? this.usedBy,
    usedGate: usedGate ?? this.usedGate,
    createdAt: createdAt,
  );

  @override
  List<Object?> get props => [
    ticketId,
    bookingId,
    bookingCode,
    eventId,
    eventTitle,
    eventStartAt,
    venueName,
    userId,
    organizerId,
    holderName,
    tierId,
    tierName,
    price,
    seat,
    isGuest,
    walkIn,
    status,
    usedAt,
    usedBy,
    usedGate,
    createdAt,
  ];
}

/// `scans/{id}` — every gate scan attempt (valid or not). Immutable log.
/// M15: a VALID scan uses the ticket id as its doc id (one per ticket).
class ScanModel extends Equatable {
  const ScanModel({
    required this.id,
    required this.eventId,
    required this.volunteerId,
    required this.volunteerName,
    required this.gate,
    required this.result,
    required this.at,
    this.organizerId = '',
    this.ticketId,
    this.ticketCode,
    this.holderName,
    this.tierName,
    this.note,
    this.walkIn = false,
  });

  final String id;
  final String eventId;

  /// Owner of the event (rules + organizer queries).
  final String organizerId;
  final String? ticketId;

  /// `UE2510254789-1` — booking code + seat (what the holder can read out).
  final String? ticketCode;
  final String volunteerId;
  final String volunteerName;
  final String gate;
  final ScanResult result;
  final String? holderName;
  final String? tierName;

  /// Extra line for the result, e.g. "Gate 1 · 3:12 PM" or the other
  /// event's title.
  final String? note;

  /// M17: a valid entry of a walk-in ticket.
  final bool walkIn;
  final DateTime at;

  factory ScanModel.fromMap(Map<String, dynamic> m, String id) => ScanModel(
    id: id,
    eventId: Fx.str(m['eventId']),
    organizerId: Fx.str(m['organizerId']),
    ticketId: Fx.strOrNull(m['ticketId']),
    ticketCode: Fx.strOrNull(m['ticketCode']),
    volunteerId: Fx.str(m['volunteerId']),
    volunteerName: Fx.str(m['volunteerName']),
    gate: Fx.str(m['gate']),
    result: ScanResult.fromValue(Fx.strOrNull(m['result'])),
    holderName: Fx.strOrNull(m['holderName']),
    tierName: Fx.strOrNull(m['tierName']),
    note: Fx.strOrNull(m['note']),
    walkIn: Fx.boolean(m['walkIn']),
    at: Fx.date(m['at']),
  );

  Map<String, dynamic> toMap() => {
    'eventId': eventId,
    'organizerId': organizerId,
    'ticketId': ticketId,
    'ticketCode': ticketCode,
    'volunteerId': volunteerId,
    'volunteerName': volunteerName,
    'gate': gate,
    'result': result.value,
    'holderName': holderName,
    'tierName': tierName,
    'note': note,
    'walkIn': walkIn,
    'at': Fx.ts(at),
  };

  @override
  List<Object?> get props => [
    id,
    eventId,
    organizerId,
    ticketId,
    ticketCode,
    volunteerId,
    volunteerName,
    gate,
    result,
    holderName,
    tierName,
    note,
    walkIn,
    at,
  ];
}
