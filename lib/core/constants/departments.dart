/// IUB faculties, departments and roll-number program codes.
///
/// Roll number example: `S23BINFT1M01017` → program code `BINFT`
/// → BS Information Technology → Department of IT → Faculty of Computing.
///
/// Only `BINFT` is confirmed. Every other code is a best guess and must be
/// verified against real IUB roll numbers before release.
library;

class Faculty {
  const Faculty(this.code, this.name);
  final String code;
  final String name;
}

class Department {
  const Department({
    required this.code,
    required this.name,
    required this.faculty,
  });
  final String code;
  final String name;
  final Faculty faculty;

  String get facultyCode => faculty.code;
  String get facultyName => faculty.name;
}

class Program {
  const Program({
    required this.code,
    required this.name,
    required this.department,
  });
  final String code;
  final String name;
  final Department department;
}

abstract final class IubDirectory {
  // ---------- faculties ----------
  static const computing = Faculty('FOC', 'Faculty of Computing');
  static const engineering = Faculty(
    'FET',
    'Faculty of Engineering & Technology',
  );
  static const science = Faculty('FOS', 'Faculty of Science');
  static const management = Faculty('FMS', 'Faculty of Management Sciences');
  static const socialSciences = Faculty('FSS', 'Faculty of Social Sciences');
  static const arts = Faculty('FAL', 'Faculty of Arts & Languages');

  static const List<Faculty> faculties = [
    computing,
    engineering,
    science,
    management,
    socialSciences,
    arts,
  ];

  // ---------- departments ----------
  static const it = Department(
    code: 'IT',
    name: 'Department of Information Technology',
    faculty: computing,
  );
  static const cs = Department(
    code: 'CS',
    name: 'Department of Computer Science',
    faculty: computing,
  );
  static const se = Department(
    code: 'SE',
    name: 'Department of Software Engineering',
    faculty: computing,
  );
  static const ai = Department(
    code: 'AI',
    name: 'Department of Artificial Intelligence',
    faculty: computing,
  );
  static const ee = Department(
    code: 'EE',
    name: 'Department of Electrical Engineering',
    faculty: engineering,
  );
  static const math = Department(
    code: 'MATH',
    name: 'Department of Mathematics',
    faculty: science,
  );
  static const physics = Department(
    code: 'PHY',
    name: 'Department of Physics',
    faculty: science,
  );
  static const chemistry = Department(
    code: 'CHEM',
    name: 'Department of Chemistry',
    faculty: science,
  );
  static const business = Department(
    code: 'BA',
    name: 'Department of Business Administration',
    faculty: management,
  );
  static const commerce = Department(
    code: 'COM',
    name: 'Department of Commerce',
    faculty: management,
  );
  static const economics = Department(
    code: 'ECO',
    name: 'Department of Economics',
    faculty: socialSciences,
  );
  static const psychology = Department(
    code: 'PSY',
    name: 'Department of Psychology',
    faculty: socialSciences,
  );
  static const english = Department(
    code: 'ENG',
    name: 'Department of English',
    faculty: arts,
  );

  static const List<Department> departments = [
    it,
    cs,
    se,
    ai,
    ee,
    math,
    physics,
    chemistry,
    business,
    commerce,
    economics,
    psychology,
    english,
  ];

  // ---------- program codes (from roll numbers) ----------
  static const Map<String, Program> programs = {
    'BINFT': Program(
      code: 'BINFT',
      name: 'BS Information Technology',
      department: it,
    ), // ✅ confirmed
    'BCSF': Program(
      code: 'BCSF',
      name: 'BS Computer Science',
      department: cs,
    ), // TODO: verify IUB code
    'BSWE': Program(
      code: 'BSWE',
      name: 'BS Software Engineering',
      department: se,
    ), // TODO: verify IUB code
    'BARIN': Program(
      code: 'BARIN',
      name: 'BS Artificial Intelligence',
      department: ai,
    ), // TODO: verify IUB code
    'BDSC': Program(
      code: 'BDSC',
      name: 'BS Data Science',
      department: cs,
    ), // TODO: verify IUB code
    'BELEE': Program(
      code: 'BELEE',
      name: 'BS Electrical Engineering',
      department: ee,
    ), // TODO: verify IUB code
    'BMATH': Program(
      code: 'BMATH',
      name: 'BS Mathematics',
      department: math,
    ), // TODO: verify IUB code
    'BPHYS': Program(
      code: 'BPHYS',
      name: 'BS Physics',
      department: physics,
    ), // TODO: verify IUB code
    'BCHEM': Program(
      code: 'BCHEM',
      name: 'BS Chemistry',
      department: chemistry,
    ), // TODO: verify IUB code
    'BBAHN': Program(
      code: 'BBAHN',
      name: 'BBA (Hons)',
      department: business,
    ), // TODO: verify IUB code
    'BCOMH': Program(
      code: 'BCOMH',
      name: 'BS Commerce',
      department: commerce,
    ), // TODO: verify IUB code
    'BECON': Program(
      code: 'BECON',
      name: 'BS Economics',
      department: economics,
    ), // TODO: verify IUB code
    'BPSYC': Program(
      code: 'BPSYC',
      name: 'BS Psychology',
      department: psychology,
    ), // TODO: verify IUB code
    'BENGL': Program(
      code: 'BENGL',
      name: 'BS English',
      department: english,
    ), // TODO: verify IUB code
  };

  static Program? program(String code) => programs[code.trim().toUpperCase()];

  static Department? department(String? code) {
    if (code == null) return null;
    for (final d in departments) {
      if (d.code == code) return d;
    }
    return null;
  }

  static Faculty? faculty(String? code) {
    if (code == null) return null;
    for (final f in faculties) {
      if (f.code == code) return f;
    }
    return null;
  }

  static List<Department> departmentsOf(String facultyCode) => departments
      .where((d) => d.faculty.code == facultyCode)
      .toList(growable: false);
}
