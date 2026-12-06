import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/features/reports/logic/export_logic.dart';

import '../../helpers/export_fakes.dart';
import '../../helpers/report_fakes.dart';
import '../../helpers/test_clock.dart';

void main() {
  group('ExportLogic.window', () {
    test('presets use whole PKT days and months', () {
      final w7 = ExportLogic.window(ExportRange.last7, reportNow);
      expect(w7.start, pkt(10, 19, 0));
      expect(w7.end, pkt(10, 26, 0));
      expect(w7.days, 7);

      final month = ExportLogic.window(ExportRange.lastMonth, reportNow);
      expect(month.start, pkt(9, 1, 0));
      expect(month.end, pkt(10, 1, 0));
      expect(
        month.label,
        ExportWindow(shiftPkt(9, 1), shiftPkt(10, 1)).label,
      );

      final q = ExportLogic.window(ExportRange.last3Months, reportNow);
      expect(q.start, pkt(7, 1, 0));
      expect(q.end, pkt(10, 1, 0));

      final year = ExportLogic.window(ExportRange.thisYear, reportNow);
      expect(year.start, pkt(1, 1, 0));
      expect(year.end, pkt(10, 26, 0));
    });

    test('January "last month" is December of last year', () {
      final jan = pkt(12, 10, 0).add(const Duration(days: 26)); // 5 Jan, next year
      final w = ExportLogic.window(ExportRange.lastMonth, jan);
      final dec = DateUtilsX.fromPkt(
        DateUtilsX.toPkt(jan).year - 1,
        12,
        1,
      );
      expect(w.start, dec);
      expect(w.days, 31);
      expect(w.label, ExportWindow(dec, dec.add(const Duration(days: 31))).label);
    });

    test('custom covers both picked days; one day shows one date', () {
      final w = ExportLogic.window(
        ExportRange.custom,
        reportNow,
        from: pkt(10, 5, 23),
        to: pkt(10, 5, 1),
      );
      expect(w.days, 1);
      expect(w.label, ExportWindow(shiftPkt(10, 5), shiftPkt(10, 6)).label);
    });
  });

  test('customError checks order, future and the 366-day limit', () {
    expect(ExportLogic.customError(null, pkt(10, 1), reportNow), isNotNull);
    expect(
      ExportLogic.customError(pkt(10, 9), pkt(10, 2), reportNow),
      contains('"To"'),
    );
    expect(
      ExportLogic.customError(pkt(10, 1), pkt(10, 30), reportNow),
      contains('future'),
    );
    expect(
      ExportLogic.customError(
        DateUtilsX.fromPkt(2025, 1, 1),
        pkt(10, 1),
        reportNow,
      ),
      contains('366'),
    );
    expect(ExportLogic.customError(pkt(10, 1), pkt(10, 25), reportNow), isNull);
  });

  test('file name, monthly switch and size text', () {
    expect(
      ExportLogic.fileName(ExportType.financial, octWindow, 'pdf'),
      'unievent-financial-report-${shiftDayKey(10, 1)}-${shiftDayKey(10, 25)}.pdf',
    );
    expect(ExportLogic.monthly(octWindow), isFalse);
    expect(
      ExportLogic.monthly(
        ExportLogic.window(ExportRange.last3Months, reportNow),
      ),
      isTrue,
    );
    expect(ExportLogic.size(500), '1 KB');
    expect(ExportLogic.size(640 * 1024), '640 KB');
    expect(ExportLogic.size(2516582), '2.4 MB');
  });

  test('estimate grows with rows, formats add up, cap is respected', () {
    final pdf = ExportLogic.estimate(
      ExportType.events,
      ExportFormat.pdf,
      octWindow,
      100,
    );
    final both = ExportLogic.estimate(
      ExportType.events,
      ExportFormat.both,
      octWindow,
      100,
    );
    final csv = ExportLogic.estimate(
      ExportType.events,
      ExportFormat.csv,
      octWindow,
      100,
    );
    expect(both.bytes, pdf.bytes + csv.bytes);
    expect(pdf.pages, 6);
    expect(
      ExportLogic.estimate(
        ExportType.events,
        ExportFormat.pdf,
        octWindow,
        9000,
      ).bytes,
      ExportLogic.estimate(
        ExportType.events,
        ExportFormat.pdf,
        octWindow,
        ExportLogic.cap,
      ).bytes,
    );
  });

  test('filters keep only what the type uses; scope in words', () {
    const f = ExportFilters(
      departments: {'IT'},
      categories: {'workshop'},
      organizers: {'o1': 'Ali'},
    );
    final users = f.only(ExportType.users.filters);
    expect(users.departments, {'IT'});
    expect(users.categories, isEmpty);
    expect(users.organizers, isEmpty);
    expect(
      ExportLogic.scope(ExportType.financial, f),
      'Department of Information Technology · Workshop · Ali',
    );
    expect(
      ExportLogic.scope(ExportType.audit, const ExportFilters()),
      'All actors',
    );
    expect(ExportLogic.departmentLabel(null), 'University-wide');
  });

  test('CSV: BOM, CRLF, quoting and formula guard', () {
    final out = ExportLogic.csv([
      ['Name', 'Note', 'Amount'],
      ['Ali, Raza', 'He said "hi"', 1200],
      ['=HYPERLINK("x")', '-5', -5],
    ]);
    expect(out.startsWith('\uFEFF'), isTrue);
    expect(
      out.substring(1),
      'Name,Note,Amount\r\n'
      '"Ali, Raza","He said ""hi""",1200\r\n'
      '"\'=HYPERLINK(""x"")",-5,-5\r\n',
    );
    expect(ExportLogic.cell('-abc'), "'-abc");
    expect(ExportLogic.cell(null), '');
  });

  test('format labels and files', () {
    expect(ExportFormat.both.files, 'PDF + CSV');
    expect(ExportFormat.pdf.hasCsv, isFalse);
    expect(ExportFormat.csv.hasPdf, isFalse);
    expect(ExportType.volunteers.slug, isNotEmpty);
  });
}
