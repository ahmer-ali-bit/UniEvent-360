import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/constants/interest_tags.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/pricing_calculator.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import 'search_filter_state.dart';

/// The Student Home sections, all built from ONE cached event list.
class HomeSections {
  const HomeSections({
    this.forYou = const [],
    this.trending = const [],
    this.today = const [],
    this.thisWeek = const [],
    this.comingSoon = const [],
    this.department = const [],
    this.recommended = const [],
  });

  final List<EventModel> forYou;
  final List<EventModel> trending;
  final List<EventModel> today;
  final List<EventModel> thisWeek;
  final List<EventModel> comingSoon;
  final List<EventModel> department;
  final List<EventModel> recommended;

  bool get isEmpty =>
      forYou.isEmpty &&
      trending.isEmpty &&
      today.isEmpty &&
      thisWeek.isEmpty &&
      comingSoon.isEmpty &&
      department.isEmpty &&
      recommended.isEmpty;
}

/// M05 — pure discovery rules (no Firestore, fully unit-tested):
/// visibility, per-student price, home sections, recommendation score,
/// search token matching, filters and sorting.
abstract final class DiscoveryLogic {
  static const int sectionLimit = 10;

  // ───────────────────────── Basics ─────────────────────────

  /// Students "interested" = bookmarks + bookings.
  static int interested(EventModel e) =>
      e.counters.bookmarks + e.counters.bookings;

  /// Restricted events (no outsiders) are hidden from students outside
  /// the event's department / faculty.
  static bool isOpenTo(UserModel? user, EventModel e) =>
      e.allowOutsiders ||
      PricingCalculator.resolvePricingType(user, e) == PricingType.student;

  /// Published, not ended and open to [user]; soonest first.
  static List<EventModel> visible(
    Iterable<EventModel> events,
    UserModel? user,
    DateTime now,
  ) {
    final seen = <String>{};
    final out = [
      for (final e in events)
        if ((e.status == EventStatus.approved ||
                e.status == EventStatus.postponed) &&
            e.endAt.isAfter(now) &&
            isOpenTo(user, e) &&
            seen.add(e.id))
          e,
    ]..sort((a, b) => a.startAt.compareTo(b.startAt));
    return out;
  }

  /// Cheapest seat THIS student pays (student or outsider price).
  static int priceFor(UserModel? user, EventModel e) {
    if (e.isFree || e.tiers.isEmpty) return 0;
    final type = PricingCalculator.resolvePricingType(user, e);
    var min = -1;
    for (final t in e.tiers.values) {
      final p = PricingCalculator.unitPrice(t, type);
      if (min < 0 || p < min) min = p;
    }
    return min < 0 ? 0 : min;
  }

  /// `Free` or `Rs. 500` for the card's price chip.
  static String priceLabel(UserModel? user, EventModel e) =>
      Formatters.currency(priceFor(user, e), freeLabel: true);

  // ───────────────────────── Dates (PKT) ─────────────────────────

  static DateTime _dayStart(DateTime now) => DateUtilsX.startOfDayPkt(now);

  static DateTime _weekStart(DateTime now) {
    final p = DateUtilsX.toPkt(now);
    return _dayStart(now).subtract(Duration(days: p.weekday - 1));
  }

  /// [start, end) window of a date filter, or null for "any time".
  static (DateTime, DateTime)? window(SearchFilterState f, DateTime now) {
    const day = Duration(days: 1);
    final today = _dayStart(now);
    switch (f.date) {
      case DateFilter.any:
        return null;
      case DateFilter.today:
        return (today, today.add(day));
      case DateFilter.tomorrow:
        return (today.add(day), today.add(day * 2));
      case DateFilter.thisWeek:
        final s = _weekStart(now);
        return (s, s.add(day * 7));
      case DateFilter.thisMonth:
        final p = DateUtilsX.toPkt(now);
        return (
          DateUtilsX.fromPkt(p.year, p.month, 1),
          DateUtilsX.fromPkt(p.year, p.month + 1, 1),
        );
      case DateFilter.custom:
        final from = f.from, to = f.to;
        if (from == null || to == null) return null;
        final a = DateUtilsX.fromPkt(from.year, from.month, from.day);
        final b = DateUtilsX.fromPkt(to.year, to.month, to.day).add(day);
        return (a, b);
    }
  }

  /// Runs at any moment inside [w] (so events crossing midnight count).
  static bool _inWindow(EventModel e, (DateTime, DateTime) w) =>
      DateUtilsX.overlaps(e.startAt, e.endAt, w.$1, w.$2);

  static bool isToday(EventModel e, DateTime now) => _inWindow(
    e,
    window(const SearchFilterState(date: DateFilter.today), now)!,
  );

  static bool isThisWeek(EventModel e, DateTime now) => _inWindow(
    e,
    window(const SearchFilterState(date: DateFilter.thisWeek), now)!,
  );

  static bool isComingSoon(EventModel e, DateTime now) =>
      !e.startAt.isBefore(_weekStart(now).add(const Duration(days: 7)));

  // ───────────────────────── Audience ─────────────────────────

  static int matchingTags(EventModel e, UserModel? user) {
    final mine = user?.interestTags ?? const [];
    return e.interestTags.where(mine.contains).length;
  }

  /// Department events of the student's department, or faculty events of
  /// the student's faculty.
  static bool inDepartment(EventModel e, UserModel? user) {
    final dept = user?.departmentCode;
    if (dept == null || dept.isEmpty) return false;
    return switch (e.level) {
      EventLevel.department => e.departmentCode == dept,
      EventLevel.faculty =>
        e.facultyCode != null && e.facultyCode == user?.facultyCode,
      EventLevel.university => false,
    };
  }

  static bool isTrending(EventModel e) => interested(e) > 0;

  /// +3 per matching tag, +2 same department, +1 same faculty, +1 trending.
  static int score(
    EventModel e,
    UserModel? user, {
    Set<String> trendingIds = const {},
  }) {
    var s = matchingTags(e, user) * 3;
    final dept = user?.departmentCode;
    final faculty = user?.facultyCode;
    if (dept != null && e.departmentCode == dept) s += 2;
    if (faculty != null && e.facultyCode == faculty) s += 1;
    if (trendingIds.contains(e.id)) s += 1;
    return s;
  }

  static int _soonest(EventModel a, EventModel b) =>
      a.startAt.compareTo(b.startAt);

  static int _popular(EventModel a, EventModel b) {
    final byBookings = b.counters.bookings.compareTo(a.counters.bookings);
    if (byBookings != 0) return byBookings;
    final byInterest = interested(b).compareTo(interested(a));
    return byInterest != 0 ? byInterest : _soonest(a, b);
  }

  static List<EventModel> trending(List<EventModel> events) => ([
    ...events.where(isTrending),
  ]..sort(_popular)).take(sectionLimit).toList();

  static List<EventModel> forYou(List<EventModel> events, UserModel? user) {
    final list = [
      for (final e in events)
        if (matchingTags(e, user) > 0) e,
    ];
    list.sort((a, b) {
      final t = matchingTags(b, user).compareTo(matchingTags(a, user));
      return t != 0 ? t : _soonest(a, b);
    });
    return list.take(sectionLimit).toList();
  }

  /// Highest score first; For You events only fill the gaps.
  static List<EventModel> recommended(
    List<EventModel> events,
    UserModel? user, {
    Set<String> trendingIds = const {},
    Set<String> exclude = const {},
  }) {
    int s(EventModel e) => score(e, user, trendingIds: trendingIds);
    final ranked = [
      for (final e in events)
        if (s(e) > 0) e,
    ]..sort((a, b) => s(b) != s(a) ? s(b).compareTo(s(a)) : _soonest(a, b));
    final fresh = [
      for (final e in ranked)
        if (!exclude.contains(e.id)) e,
    ];
    final rest = [
      for (final e in ranked)
        if (exclude.contains(e.id)) e,
    ];
    return [...fresh, ...rest].take(sectionLimit).toList();
  }

  /// Every Home section from the visible list ([events] = [visible]).
  static HomeSections sections(
    List<EventModel> events,
    UserModel? user,
    DateTime now,
  ) {
    final hot = trending(events);
    final trendingIds = {for (final e in hot) e.id};
    final mine = forYou(events, user);
    List<EventModel> take(bool Function(EventModel e) test) =>
        events.where(test).take(sectionLimit).toList();
    return HomeSections(
      forYou: mine,
      trending: hot,
      today: take((e) => isToday(e, now)),
      thisWeek: take((e) => isThisWeek(e, now) && !isToday(e, now)),
      comingSoon: take((e) => isComingSoon(e, now)),
      department: take((e) => inDepartment(e, user)),
      recommended: recommended(
        events,
        user,
        trendingIds: trendingIds,
        exclude: {for (final e in mine) e.id},
      ),
    );
  }

  // ───────────────────────── Search ─────────────────────────

  static final RegExp _split = RegExp(r'[^a-z0-9]+');

  static List<String> tokens(String text) => text
      .toLowerCase()
      .split(_split)
      .where((w) => w.isNotEmpty)
      .toList(growable: false);

  /// Every word a student may type to find [e].
  static Set<String> _words(EventModel e) => {
    ...e.searchKeywords.map((k) => k.toLowerCase()),
    ...tokens(e.title),
    ...tokens(e.venueName),
    ...tokens(e.organizerName),
    ...tokens(EventCategories.byId(e.category).label),
    for (final t in e.interestTags) ...[
      ...tokens(t),
      ...tokens(InterestTags.labelOf(t)),
    ],
    for (final s in e.speakers) ...tokens(s.name),
    ...tokens(e.departmentCode ?? ''),
    ...tokens(e.facultyCode ?? ''),
  };

  /// True when EVERY query token is the start of a word of [e].
  static bool matches(EventModel e, List<String> query) {
    if (query.isEmpty) return true;
    final words = _words(e);
    return query.every((t) => words.any((w) => w.startsWith(t)));
  }

  /// Title hits count most (for "Relevance").
  static int relevance(EventModel e, List<String> query) {
    final title = tokens(e.title);
    var s = 0;
    for (final t in query) {
      if (title.contains(t)) {
        s += 3;
      } else if (title.any((w) => w.startsWith(t))) {
        s += 2;
      }
    }
    return s;
  }

  // ───────────────────────── Filters ─────────────────────────

  static bool _inDepartments(EventModel e, Set<String> codes) {
    if (codes.isEmpty) return true;
    return switch (e.level) {
      EventLevel.department => codes.contains(e.departmentCode),
      EventLevel.faculty => codes.any(
        (c) => IubDirectory.department(c)?.facultyCode == e.facultyCode,
      ),
      EventLevel.university => false,
    };
  }

  static bool matchesPreset(
    EventModel e,
    DiscoveryPreset? p,
    UserModel? user,
    DateTime now,
  ) => switch (p) {
    null || DiscoveryPreset.recommended => true,
    DiscoveryPreset.forYou => matchingTags(e, user) > 0,
    DiscoveryPreset.trending => isTrending(e),
    DiscoveryPreset.today => isToday(e, now),
    DiscoveryPreset.thisWeek => isThisWeek(e, now),
    DiscoveryPreset.comingSoon => isComingSoon(e, now),
    DiscoveryPreset.department => inDepartment(e, user),
  };

  static bool passes(
    EventModel e,
    SearchFilterState f,
    UserModel? user,
    DateTime now,
  ) {
    final price = priceFor(user, e);
    if (f.price == PriceFilter.free && price > 0) return false;
    if (f.price == PriceFilter.paid && price == 0) return false;
    final w = window(f, now);
    if (w != null && !_inWindow(e, w)) return false;
    if (!_inDepartments(e, f.departments)) return false;
    if (f.levels.isNotEmpty && !f.levels.contains(e.level)) return false;
    final venue = f.venue;
    if (venue != null && e.venueName.trim() != venue) return false;
    if (f.categories.isNotEmpty && !f.categories.contains(e.category)) {
      return false;
    }
    return matchesPreset(e, f.preset, user, now);
  }

  /// Search + filters + sort over [events] (already [visible]).
  static List<EventModel> search(
    List<EventModel> events, {
    required String query,
    required SearchFilterState filters,
    required SortOption sort,
    required UserModel? user,
    required DateTime now,
  }) {
    final q = tokens(query);
    final out = [
      for (final e in events)
        if (matches(e, q) && passes(e, filters, user, now)) e,
    ];
    switch (sort) {
      case SortOption.date:
        out.sort(_soonest);
      case SortOption.priceLow:
        out.sort((a, b) {
          final p = priceFor(user, a).compareTo(priceFor(user, b));
          return p != 0 ? p : _soonest(a, b);
        });
      case SortOption.popularity:
        out.sort(_popular);
      case SortOption.relevance:
        if (q.isNotEmpty) {
          out.sort((a, b) {
            final r = relevance(b, q).compareTo(relevance(a, q));
            return r != 0 ? r : _soonest(a, b);
          });
        } else if (filters.preset == DiscoveryPreset.recommended) {
          final ids = {for (final e in trending(events)) e.id};
          int s(EventModel e) => score(e, user, trendingIds: ids);
          out.sort(
            (a, b) => s(b) != s(a) ? s(b).compareTo(s(a)) : _soonest(a, b),
          );
        } else {
          out.sort(_soonest);
        }
    }
    return out;
  }

  /// Venue names that have events (Venue filter options).
  static List<String> venues(List<EventModel> events) {
    final set = {
      for (final e in events)
        if (e.venueName.trim().isNotEmpty) e.venueName.trim(),
    };
    return set.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Sort a Home "See all" opens with.
  static SortOption sortFor(DiscoveryPreset? p) => p == DiscoveryPreset.trending
      ? SortOption.popularity
      : SortOption.relevance;
}
