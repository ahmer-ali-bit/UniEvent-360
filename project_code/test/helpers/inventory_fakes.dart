import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/roll_number_parser.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/features/inventory/logic/inventory_logic.dart';

import 'discovery_fakes.dart';
import 'ticket_fakes.dart';

/// Organizer 'org' (owner of `bookableEvent()`).
final staff = student(
  uid: 'org',
).copyWith(name: 'CS Society', role: UserRole.organizer);

/// A walk-in holder without an app account.
WalkInHolder rollHolder(String roll, [String name = 'Hina Fatima']) =>
    WalkInHolder.fromRoll(RollNumberParser.parse(roll)!, name);

/// `walletBooking()` sold at the counter for cash.
BookingModel walkInBooking({int total = 1000, int cancelled = 0}) =>
    BookingModel.fromMap({
      ...walletBooking(total: total).toMap(),
      'channel': 'walkIn',
      'paymentMethod': 'cash',
      'paymentMode': 'offline',
      'cancelledSeats': cancelled,
    }, 'ai_stu');
