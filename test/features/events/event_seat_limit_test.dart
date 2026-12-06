import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/features/events/logic/event_form_logic.dart';

/// M32 — "Max seats per event" in the tickets step.
void main() {
  final tiers = {
    for (final id in [EventFormLogic.vip, EventFormLogic.general])
      id: EventFormLogic.presetTier(id).copyWith(capacity: 600),
  };

  TierCheck check(int limit) => EventFormLogic.checkTiers(
    tiers: tiers,
    isFree: true,
    venueCapacity: 0,
    level: EventLevel.university,
    seatLimit: limit,
  );

  test('total above the limit is blocked', () {
    expect(
      check(1000).formError,
      'Total seats (1200) are more than the limit of 1,000 per event',
    );
  });

  test('at the limit, or no limit, is fine', () {
    expect(check(1200).formError, isNull);
    expect(check(0).formError, isNull);
  });
}
