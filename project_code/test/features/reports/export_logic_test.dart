import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/features/reports/logic/export_logic.dart';

import '../../helpers/export_fakes.dart';
import '../../helpers/report_fakes.dart';
import '../../helpers/test_clock.dart';

void main() {
  group('ExportLogic.window', () {
    test('presets use whole PKT days and months', () {
      final p = DateUtilsX.toPkt(reportNow);
      final tomorrow = DateUtilsX.fromPkt(p.year, p.month, p.day + 1);
      DateTime monthStart(int back) =>
          DateUtilsX.fromPkt(p.year, p.month - back, 1);

      final w7 = ExportLogic.window(ExportRange.last7, reportNow);
      expect(w7.start, tomorrow.subtract(const Duration(days: 7)));
      expect(w7.end, tomorrow);
      expect(w7.days, 7);

      final month = ExportLogic.window(ExportRange.lastMonth, reportNow);
      expect(month.start, monthStart(1));
      expect(month.end, monthStart(0));
      expect(month.label, endsWith(month.end.year.toString()));

      final q = ExportLogic.window(ExportRange.last3Months, reportNow);
      expect(q.start, monthStart(3));
      expect(q.end, monthStart(0));

      final year = ExportLogic.window(ExportRange.thisYear, reportNow);
      expect(year.start, DateUtilsX.fromPkt(p.year, 1, 1));
      expect(year.end, tomorrow);
    });

    test('January "last month" is December of last year', () {
      // 5 Jan (shifted) → "last month" is December of the previous year.
      final p = DateUtilsX.toPkt(reportNow);
      final jan = DateUtilsX.fromPkt(p.year + 1, 1, 5, 12);
      final w = ExportLogic.window(ExportRange.lastMonth, jan);
      expect(w.start, DateUtilsX.fromPkt(p.year, 12, 1));
      expect(w.end, DateUtilsX.fromPkt(p.year + 1, 1, 1));
      expect(w.days, 31);
      expect(w.label, 'Dec 1 – Dec 31, ${p.year}');
    });

    test('custom covers both picked days; one day shows one date', () {
      final w = ExportLogic.window(
        ExportRange.custom,
        reportNow,
        from: shiftPkt(10, 5, 23),
        to: shiftPkt(10, 5, 1),
      );
      expect(w.days, 1);
      expect(w.label, contains('5'));
      expect(w.label, isNot(contains('–')));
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
