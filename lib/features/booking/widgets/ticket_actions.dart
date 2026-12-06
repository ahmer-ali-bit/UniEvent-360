import 'package:add_2_calendar/add_2_calendar.dart' as cal;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/services/ticket_pdf_service.dart';
import '../logic/booking_logic.dart';
import 'booking_widgets.dart';

/// M07 / M08 — ticket actions shared by Your Ticket and Ticket Details.

/// Builds the PDF and opens the system share sheet ("Save to Files").
Future<void> saveTicketPdf(
  BuildContext context, {
  required BookingModel booking,
  required List<TicketModel> tickets,
  required List<String?> qr,
  DateTime? endAt,
}) async {
  if (tickets.isEmpty || qr.contains(null)) {
    context.showToast('Ticket QR is not ready yet', type: ToastType.warning);
    return;
  }
  try {
    final pdf = TicketPdfService();
    final bytes = await pdf.build(
      booking: booking,
      tickets: tickets,
      qr: qr.cast<String>(),
      endAt: endAt,
    );
    final name = tickets.length == 1 && booking.quantity > 1
        ? 'UniEvent360-${booking.bookingCode}-${tickets.first.seat}.pdf'
        : 'UniEvent360-${booking.bookingCode}.pdf';
    await pdf.share(bytes, name);
  } catch (_) {
    if (context.mounted) {
      context.showToast('Could not create the PDF', type: ToastType.error);
    }
  }
}

/// Device calendar on phones, Google Calendar in the browser otherwise.
Future<void> addTicketToCalendar(
  BuildContext context, {
  required String title,
  required DateTime start,
  required DateTime end,
  required String venue,
  required String details,
}) async {
  var added = false;
  if (!kIsWeb) {
    try {
      added = await cal.Add2Calendar.addEvent2Cal(
        cal.Event(
          title: title,
          description: details,
          location: venue,
          startDate: start,
          endDate: end,
        ),
      );
    } catch (_) {
      added = false;
    }
  }
  if (added) return;
  final ok = await launchUrl(
    BookingLogic.googleCalendarUrl(
      title: title,
      start: start,
      end: end,
      location: venue,
      details: details,
    ),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) {
    context.showToast('Could not open the calendar', type: ToastType.error);
  }
}

/// System share sheet (anchored to [anchor] on iPad), copy on web.
Future<void> shareTicket(
  BuildContext context,
  BookingModel booking,
  GlobalKey anchor,
) async {
  final text = BookingLogic.shareText(booking);
  if (!kIsWeb) {
    final box = anchor.currentContext?.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: booking.eventTitle,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      return;
    } catch (_) {
      // falls through to copy
    }
  }
  if (context.mounted) await copyText(context, text, 'Ticket details');
}
