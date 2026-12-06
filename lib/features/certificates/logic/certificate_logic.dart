import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';

/// One earned certificate. Nothing is stored: it is derived from a USED
/// ticket of a COMPLETED event and drawn on the device every time.
class CertificateModel extends Equatable {
  const CertificateModel({
    required this.ticketId,
    required this.eventId,
    required this.eventTitle,
    required this.holderName,
    required this.organizerName,
    required this.issuer,
    required this.date,
    required this.code,
  });

  final String ticketId;
  final String eventId;
  final String eventTitle;
  final String holderName;
  final String organizerName;

  /// Department / faculty / university that ran the event.
  final String issuer;

  /// Day of the event (its end).
  final DateTime date;

  /// `UE360-{yyyy}-{event6}-{ticket6}`.
  final String code;

  @override
  List<Object?> get props => [
    ticketId,
    eventId,
    eventTitle,
    holderName,
    organizerName,
    issuer,
    date,
    code,
  ];
}

/// Why a certificate link shows no certificate.
enum CertificateBlock { notFound, notYours, notAttended, notCompleted }

/// M14 — pure rules of My Certificates.
abstract final class CertificateLogic {
  static const university = 'The Islamia University of Bahawalpur';
  static const linkedInOrg = 'UniEvent 360 – IUB';

  /// Load more pages until the grid has this many cards (or no more).
  static const fillTarget = 6;

  /// At most this many automatic page loads per refresh.
  static const autoPages = 3;

  static String _part(String id) {
    final clean = id.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    return clean.length <= 6 ? clean : clean.substring(0, 6);
  }

  /// Deterministic, verifiable ID (look the ticket up to verify).
  static String code(String eventId, String ticketId, DateTime date) =>
      'UE360-${DateUtilsX.toPkt(date).year}-${_part(eventId)}-'
              '${_part(ticketId)}'
          .toUpperCase();

  /// The ticket that names the certificate: lowest seat, then id, so the
  /// same event always gives the same ID.
  static TicketModel? pick(Iterable<TicketModel> tickets) {
    TicketModel? best;
    for (final t in tickets) {
      if (!t.isUsed) continue;
      final b = best;
      if (b == null ||
          t.seat < b.seat ||
          (t.seat == b.seat && t.ticketId.compareTo(b.ticketId) < 0)) {
        best = t;
      }
    }
    return best;
  }

  static bool completed(EventModel? e, DateTime now) =>
      e != null && e.effectiveStatusAt(now) == EventStatus.completed;

  static String issuer(EventModel e) => switch (e.level) {
    EventLevel.university => university,
    EventLevel.faculty =>
      IubDirectory.faculty(e.facultyCode)?.name ?? university,
    EventLevel.department =>
      IubDirectory.department(e.departmentCode)?.name ?? university,
  };

  static CertificateModel of(TicketModel t, EventModel e, String holderName) {
    final name = holderName.trim();
    return CertificateModel(
      ticketId: t.ticketId,
      eventId: e.id,
      eventTitle: e.title.trim(),
      holderName: name.isEmpty ? t.holderName.trim() : name,
      organizerName: e.organizerName.trim().isEmpty
          ? 'Event Organizer'
          : e.organizerName.trim(),
      issuer: issuer(e),
      date: e.endAt,
      code: code(e.id, t.ticketId, e.endAt),
    );
  }

  /// One certificate per completed event (newest first).
  static List<CertificateModel> build({
    required Iterable<TicketModel> tickets,
    required Map<String, EventModel?> events,
    required String holderName,
    required DateTime now,
  }) {
    final byEvent = <String, List<TicketModel>>{};
    for (final t in tickets) {
      if (t.isUsed) (byEvent[t.eventId] ??= []).add(t);
    }
    final list = <CertificateModel>[];
    for (final MapEntry(key: id, value: group) in byEvent.entries) {
      final e = events[id];
      final t = pick(group);
      if (e == null || t == null || !completed(e, now)) continue;
      list.add(of(t, e, holderName));
    }
    list.sort((a, b) {
      final d = b.date.compareTo(a.date);
      return d != 0 ? d : a.eventTitle.compareTo(b.eventTitle);
    });
    return list;
  }

  /// Title, organizer, issuer or certificate ID.
  static List<CertificateModel> search(
    List<CertificateModel> list,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return [
      for (final c in list)
        if ([
          c.eventTitle,
          c.organizerName,
          c.issuer,
          c.code,
        ].any((s) => s.toLowerCase().contains(q)))
          c,
    ];
  }

  /// Opening `/certificate/:ticketId`: is there a certificate?
  static CertificateBlock? block({
    required TicketModel? ticket,
    required EventModel? event,
    required String uid,
    required DateTime now,
  }) {
    if (ticket == null) return CertificateBlock.notFound;
    if (ticket.userId != uid) return CertificateBlock.notYours;
    if (!ticket.isUsed) return CertificateBlock.notAttended;
    if (event == null) return CertificateBlock.notFound;
    if (!completed(event, now)) return CertificateBlock.notCompleted;
    return null;
  }

  static (String, String) message(CertificateBlock b) => switch (b) {
    CertificateBlock.notFound => (
      'Certificate not found',
      'This link is wrong or the event was removed.',
    ),
    CertificateBlock.notYours => (
      'Not your certificate',
      'Certificates are only shown to the person who attended.',
    ),
    CertificateBlock.notAttended => (
      'No certificate yet',
      'Your ticket was not scanned at the entrance, so there is no '
          'certificate for this event.',
    ),
    CertificateBlock.notCompleted => (
      'Almost there',
      'Your certificate appears here as soon as the event is completed.',
    ),
  };

  /// `October 20, 2025` (PKT).
  static String longDate(DateTime d) =>
      DateFormat('MMMM d, y').format(DateUtilsX.toPkt(d));

  static String earned(DateTime d) => 'Earned on ${Formatters.date(d)}';

  /// "7 certificates earned" / "20+ certificates earned".
  static String countLabel(int n, {bool more = false}) =>
      '$n${more ? '+' : ''} certificate${n == 1 && !more ? '' : 's'} earned';

  static String fileName(CertificateModel c) =>
      'UniEvent360-Certificate-${c.code}.pdf';

  static String shareText(CertificateModel c) =>
      'I received a Certificate of Participation for "${c.eventTitle}" '
      '(${longDate(c.date)}) from UniEvent 360 – IUB.\n'
      'Certificate ID: ${c.code}';

  /// LinkedIn "Add licence or certification" form, pre-filled (no API).
  static Uri linkedIn(CertificateModel c) {
    final d = DateUtilsX.toPkt(c.date);
    return Uri.https('www.linkedin.com', '/profile/add', {
      'startTask': 'CERTIFICATION_NAME',
      'name': 'Certificate of Participation – ${c.eventTitle}',
      'organizationName': linkedInOrg,
      'issueYear': '${d.year}',
      'issueMonth': '${d.month}',
      'certId': c.code,
    });
  }
}
