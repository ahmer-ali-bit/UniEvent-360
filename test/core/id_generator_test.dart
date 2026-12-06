import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/id_generator.dart';

void main() {
  // 25 May 2025 20:00 UTC = 26 May 01:00 PKT → date part must be 250526.
  final at = DateTime.utc(2025, 5, 25, 20);

  test('bookingCode = UE + PKT yyMMdd + 4 digits', () {
    final code = IdGenerator.bookingCode(now: at, random: Random(1));
    expect(code, matches(RegExp(r'^UE250526\d{4}$')));
  });

  test('transactionId = TXN_yyMMdd_XXXXX without confusing chars', () {
    final id = IdGenerator.transactionId(now: at, random: Random(2));
    expect(id, matches(RegExp(r'^TXN_250526_[A-HJ-NP-Z2-9]{5}$')));
  });

  test('uuid is v4 and unique', () {
    final a = IdGenerator.uuid();
    expect(
      a,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(IdGenerator.uuid(), isNot(a));
  });
}
