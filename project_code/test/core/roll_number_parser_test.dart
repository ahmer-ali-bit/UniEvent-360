import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/roll_number_parser.dart';

void main() {
  group('RollNumberParser', () {
    test('parses a real IUB roll number', () {
      final info = RollNumberParser.parse('S23BINFT1M01017');
      expect(info, isNotNull);
      expect(info!.normalized, 'S23BINFT1M01017');
      expect(info.sessionLabel, 'Spring 2023');
      expect(info.programCode, 'BINFT');
      expect(info.shift, 'Morning');
      expect(info.serial, '01017');
    });

    test('normalizes case, spaces and dashes', () {
      expect(
        RollNumberParser.normalize(' s23-binft 1m/01017 '),
        'S23BINFT1M01017',
      );
      expect(RollNumberParser.isValid('s23binft1m01017'), isTrue);
    });

    test('reads Fall + Evening', () {
      final info = RollNumberParser.parse('F22BSCS2E00045')!;
      expect(info.session, 'Fall');
      expect(info.year, 2022);
      expect(info.shift, 'Evening');
    });

    test('rejects bad formats', () {
      for (final bad in [
        '',
        'ABC',
        'X23BINFT1M01017',
        'S23BINFT1M0101',
        'S23BINFT1Q01017',
        'S2BINFT1M01017',
      ]) {
        expect(RollNumberParser.isValid(bad), isFalse, reason: bad);
      }
    });
  });
}
