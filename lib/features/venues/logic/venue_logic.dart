import '../../../core/utils/formatters.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/venue_model.dart';

/// Editable lists of the venue form (M27).
abstract final class VenueCatalog {
  static const List<String> campuses = [
    'Baghdad-ul-Jadeed Campus',
    'Abbasia Campus',
    'Khawaja Fareed Campus',
    'Bahawalnagar Campus',
    'Rahim Yar Khan Campus',
  ];

  static const List<String> types = [
    'Auditorium',
    'Seminar Hall',
    'Lab',
    'Classroom',
    'Sports Ground',
    'Open Air',
    'Multipurpose Hall',
  ];

  static const List<String> facilities = [
    'Wi-Fi',
    'AC',
    'Projector',
    'Sound System',
    'Parking',
    'Catering',
    'Stage',
    'Lift',
    'Green Room',
    'Power Backup',
  ];
}

/// What a venue card shows.
enum VenueStatus {
  active('Active'),
  maintenance('Maintenance'),
  inactive('Inactive');

  const VenueStatus(this.label);
  final String label;
}

/// Totals of the summary chips.
typedef VenueSummary = ({int total, int active, int maintenance, int inactive});

/// Pure rules of Venue Database Management (no Flutter, no Firestore).
abstract final class VenueLogic {
  static const int maxVenues = 500;
  static const int nameMin = 2;
  static const int nameMax = 60;
  static const int descriptionMax = 300;
  static const int addressMax = 200;
  static const int capacityMax = 20000;
  static const int eventsLimit = 20;

  /// Trimmed, single spaces ("  Main   Hall " → "Main Hall").
  static String cleanName(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Lower-case key for search + duplicate checks (= `searchName`).
  static String searchKey(String raw) => cleanName(raw).toLowerCase();

  static String? nameError(String? raw) {
    final n = cleanName(raw ?? '');
    if (n.isEmpty) return 'Venue name is required';
    if (n.length < nameMin) return 'At least $nameMin characters';
    if (n.length > nameMax) return 'At most $nameMax characters';
    return null;
  }

  static String? capacityError(String? raw) {
    final v = int.tryParse((raw ?? '').trim());
    if ((raw ?? '').trim().isEmpty) return 'Capacity is required';
    if (v == null || v < 1) return 'Enter a number above 0';
    if (v > capacityMax) return 'Max ${Formatters.number(capacityMax)}';
    return null;
  }

  /// [current] ± [delta], kept inside 1…[capacityMax].
  static int stepCapacity(int? current, int delta) =>
      ((current ?? 0) + delta).clamp(1, capacityMax);

  static String campusLabel(String campus) =>
      campus.isEmpty || campus.startsWith('IUB') ? campus : 'IUB $campus';

  static String seatsLabel(int n) =>
      n == 1 ? '1 seat' : '${Formatters.number(n)} seats';

  static VenueStatus statusOf(VenueModel v) => !v.isActive
      ? VenueStatus.inactive
      : v.isUnderMaintenance
      ? VenueStatus.maintenance
      : VenueStatus.active;

  /// Search (name / type / facility, any word order) + campus + status.
  static bool matches(
    VenueModel v, {
    String query = '',
    String? campus,
    VenueStatus? status,
  }) {
    if (campus != null && v.campus != campus) return false;
    if (status != null && statusOf(v) != status) return false;
    final words = searchKey(query).split(' ').where((w) => w.isNotEmpty);
    if (words.isEmpty) return true;
    final hay = [v.name, v.type, ...v.facilities].join(' ').toLowerCase();
    return words.every(hay.contains);
  }

  /// A–Z by name.
  static List<VenueModel> sorted(Iterable<VenueModel> list) =>
      [...list]..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name)));

  static VenueSummary summary(Iterable<VenueModel> list) {
    var active = 0, maintenance = 0, inactive = 0;
    for (final v in list) {
      switch (statusOf(v)) {
        case VenueStatus.active:
          active++;
        case VenueStatus.maintenance:
          maintenance++;
        case VenueStatus.inactive:
          inactive++;
      }
    }
    return (
      total: active + maintenance + inactive,
      active: active,
      maintenance: maintenance,
      inactive: inactive,
    );
  }

  /// Same name (case / spaces ignored) in the same campus, other venue.
  static bool isDuplicate(
    Iterable<VenueModel> sameName, {
    required String campus,
    String? exceptId,
  }) => sameName.any((v) => v.campus == campus && v.id != exceptId);

  /// Events that still hold the venue (pending / approved / postponed and
  /// not over yet), soonest first.
  static List<EventModel> holdingEvents(
    Iterable<EventModel> events,
    DateTime now,
  ) =>
      events.where((e) => e.status.holdsVenue && e.endAt.isAfter(now)).toList()
        ..sort((a, b) => a.startAt.compareTo(b.startAt));

  /// True when saving [after] hides a venue that was bookable.
  static bool losesBooking(VenueModel? before, VenueModel after) =>
      before != null && before.isBookable && !after.isBookable;

  static const _ignored = {'createdAt', 'updatedAt', 'createdBy'};

  /// Firestore fields that differ (the update writes only these).
  static Map<String, dynamic> changes(VenueModel before, VenueModel after) {
    final a = before.toMap();
    final b = after.toMap();
    return {
      for (final k in b.keys)
        if (!_ignored.contains(k) && !_same(a[k], b[k])) k: b[k],
    };
  }

  static bool _same(Object? x, Object? y) {
    if (x is List && y is List) {
      if (x.length != y.length) return false;
      for (var i = 0; i < x.length; i++) {
        if (x[i] != y[i]) return false;
      }
      return true;
    }
    return x == y;
  }

  /// Toast after (de)activating.
  static String activeToast(VenueModel v, bool active) =>
      '${v.name} ${active ? 'activated' : 'deactivated'}';

  /// "1 upcoming event uses this venue" / "N upcoming events…".
  static String holdingTitle(int n) => n == 1
      ? '1 upcoming event uses this venue'
      : '$n upcoming events use this venue';

  /// Debug seed — 6 IUB Baghdad-ul-Jadeed venues (approx. coordinates).
  static List<VenueModel> seed(String uid) {
    const campus = 'Baghdad-ul-Jadeed Campus';
    const address = 'Baghdad-ul-Jadeed Campus, IUB, Bahawalpur, Punjab';
    VenueModel v(
      String name,
      String type,
      int seats,
      double lat,
      double lng,
      List<String> facilities, {
      bool maintenance = false,
    }) => VenueModel(
      id: '',
      name: name,
      searchName: searchKey(name),
      campus: campus,
      description: '$type at IUB Baghdad-ul-Jadeed Campus.',
      capacity: seats,
      type: type,
      facilities: facilities,
      lat: lat,
      lng: lng,
      address: address,
      isUnderMaintenance: maintenance,
      createdBy: uid,
    );
    return [
      v('Main Auditorium', 'Auditorium', 500, 29.3779, 71.7631, const [
        'Wi-Fi',
        'AC',
        'Projector',
        'Parking',
      ]),
      v('Multipurpose Hall', 'Multipurpose Hall', 300, 29.3788, 71.7652, const [
        'Wi-Fi',
        'AC',
        'Sound System',
        'Parking',
      ]),
      v('Seminar Room 1', 'Seminar Hall', 50, 29.3772, 71.7640, const [
        'Wi-Fi',
        'AC',
        'Projector',
      ], maintenance: true),
      v(
        'Faculty of Computing Seminar Hall',
        'Seminar Hall',
        120,
        29.3766,
        71.7622,
        const ['Wi-Fi', 'AC', 'Projector', 'Sound System'],
      ),
      v('CS Lab 1', 'Lab', 60, 29.3768, 71.7618, const [
        'Wi-Fi',
        'AC',
        'Power Backup',
      ]),
      v('Sports Ground', 'Sports Ground', 1000, 29.3801, 71.7609, const [
        'Parking',
        'Catering',
      ]),
    ];
  }
}
