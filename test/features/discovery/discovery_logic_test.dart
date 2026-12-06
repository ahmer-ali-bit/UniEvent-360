import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/features/discovery/logic/discovery_logic.dart';
import 'package:unievent_360/features/discovery/logic/search_filter_state.dart';

import '../../helpers/discovery_fakes.dart';
import '../../helpers/test_clock.dart';

void main() {
  final now = discoNow;
  List<String> ids(Iterable<dynamic> l) => [for (final e in l) e.id as String];

  group('visible + price', () {
    test('only published, not ended, open events; soonest first', () {
      final list = DiscoveryLogic.visible(
        [
          disco('late', start: nov(7)),
          disco('soon', start: nov(4)),
          disco('pending', status: EventStatus.pending),
          disco('ended', start: nov(1), end: nov(2)),
          disco('post', start: nov(6), status: EventStatus.postponed),
          disco(
            'csOnly',
            level: EventLevel.department,
            dept: 'CS',
            outsiders: false,
          ),
          disco('soon', start: nov(4)),
        ],
        student(),
        now,
      );
      expect(ids(list), ['soon', 'post', 'late']);
    });

    test('live event (started, not ended) stays visible', () {
      final live = disco('live', start: nov(3, 9), end: nov(3, 12));
      expect(ids(DiscoveryLogic.visible([live], student(), now)), ['live']);
    });

    test('outsider pays the outsider price, insider the student price', () {
      final dept = disco('d', level: EventLevel.department, dept: 'IT');
      expect(DiscoveryLogic.priceFor(student(), dept), 300);
      expect(DiscoveryLogic.priceFor(student(dept: 'CS'), dept), 500);
      expect(
        DiscoveryLogic.priceLabel(student(), disco('f', free: true)),
        'Free',
      );
      expect(DiscoveryLogic.priceLabel(student(), dept), 'Rs. 300');
    });
  });

  group('sections', () {
    final user = student(tags: ['ai_ml', 'coding']);
    final events = DiscoveryLogic.visible(
      [
        disco('today', start: nov(3, 15), tags: ['ai_ml']),
        disco('midnight', start: nov(2, 22), end: nov(3, 11), bookings: 5),
        disco('week', start: nov(6), tags: ['ai_ml', 'coding'], bookings: 40),
        disco('later', start: nov(20), bookmarks: 3),
        disco(
          'itDept',
          start: nov(7),
          level: EventLevel.department,
          dept: 'IT',
          faculty: 'FOC',
        ),
        disco(
          'focFaculty',
          start: nov(25),
          level: EventLevel.faculty,
          faculty: 'FOC',
        ),
        disco(
          'eeDept',
          start: nov(8),
          level: EventLevel.department,
          dept: 'EE',
          faculty: 'FOE',
        ),
      ],
      user,
      now,
    );
    final s = DiscoveryLogic.sections(events, user, now);

    test('for you: most matching tags first', () {
      expect(ids(s.forYou), ['week', 'today']);
    });

    test('trending: interested only, by bookings', () {
      expect(ids(s.trending), ['week', 'midnight', 'later']);
    });

    test('today includes an event crossing midnight', () {
      expect(ids(s.today), ['midnight', 'today']);
    });

    test('this week excludes today; coming soon = after Sunday', () {
      expect(ids(s.thisWeek), ['week', 'itDept', 'eeDept']);
      expect(ids(s.comingSoon), ['later', 'focFaculty']);
    });

    test('your department = own dept events + own faculty events', () {
      expect(ids(s.department), ['itDept', 'focFaculty']);
    });

    test('recommended puts non-For-You events first', () {
      expect(s.recommended.first.id, 'itDept');
      expect(ids(s.recommended).toSet(), {
        'itDept',
        'focFaculty',
        'midnight',
        'later',
        'week',
        'today',
      });
    });

    test('no department → empty department section', () {
      final guest = student(dept: null, faculty: null);
      expect(DiscoveryLogic.sections(events, guest, now).department, isEmpty);
    });

    test('empty list → empty sections', () {
      expect(DiscoveryLogic.sections(const [], user, now).isEmpty, isTrue);
    });
  });

  test('score: +3 tag, +2 dept, +1 faculty, +1 trending', () {
    final e = disco(
      'x',
      tags: ['ai_ml', 'coding', 'music'],
      level: EventLevel.department,
      dept: 'IT',
      faculty: 'FOC',
    );
    final user = student(tags: ['ai_ml', 'coding']);
    expect(DiscoveryLogic.score(e, user), 3 * 2 + 2 + 1);
    expect(DiscoveryLogic.score(e, user, trendingIds: {'x'}), 10);
    expect(DiscoveryLogic.score(disco('y'), student()), 0);
  });

  group('search', () {
    final ai = disco(
      'ai',
      title: 'AI & Machine Learning Workshop',
      tags: ['ai_ml'],
      venue: 'CS Lab 1',
    );
    final biz = disco('biz', title: 'AI in Business', category: 'seminar');
    final music = disco('music', title: 'Cultural Night', tags: ['music']);

    test('every token must start a word', () {
      expect(DiscoveryLogic.matches(ai, DiscoveryLogic.tokens('ai')), isTrue);
      expect(
        DiscoveryLogic.matches(ai, DiscoveryLogic.tokens('mach lear')),
        isTrue,
      );
      expect(
        DiscoveryLogic.matches(ai, DiscoveryLogic.tokens('ai music')),
        isFalse,
      );
      expect(DiscoveryLogic.matches(ai, DiscoveryLogic.tokens('lab')), isTrue);
      expect(
        DiscoveryLogic.matches(music, DiscoveryLogic.tokens('ai')),
        isFalse,
      );
    });

    test('matches tag labels, category and searchKeywords', () {
      expect(
        DiscoveryLogic.matches(music, DiscoveryLogic.tokens('Music')),
        isTrue,
      );
      expect(
        DiscoveryLogic.matches(biz, DiscoveryLogic.tokens('semin')),
        isTrue,
      );
      final kw = disco('kw', title: 'X', keywords: ['robotics']);
      expect(DiscoveryLogic.matches(kw, DiscoveryLogic.tokens('robo')), isTrue);
    });

    test('relevance: title hits first', () {
      final r = DiscoveryLogic.search(
        [music, biz, ai],
        query: 'ai machine',
        filters: const SearchFilterState(),
        sort: SortOption.relevance,
        user: student(),
        now: now,
      );
      expect(ids(r), ['ai']);
      final all = DiscoveryLogic.search(
        [music, biz, ai],
        query: '',
        filters: const SearchFilterState(),
        sort: SortOption.relevance,
        user: student(),
        now: now,
      );
      expect(all, hasLength(3));
    });
  });

  group('filters', () {
    final user = student();
    final events = [
      disco('free', free: true, start: nov(3, 15), category: 'talk'),
      disco('paid', start: nov(4), bookings: 9, venue: 'Seminar Hall'),
      disco(
        'it',
        start: nov(12),
        level: EventLevel.department,
        dept: 'IT',
        faculty: 'FOC',
      ),
      disco('foc', start: nov(30), level: EventLevel.faculty, faculty: 'FOC'),
      disco('dec', start: DateTime.utc(2026, 12, 2, 5).add(discoShift)),
    ];
    List<String> run(SearchFilterState f, [SortOption s = SortOption.date]) =>
        ids(
          DiscoveryLogic.search(
            events,
            query: '',
            filters: f,
            sort: s,
            user: user,
            now: now,
          ),
        );

    test('price', () {
      expect(run(const SearchFilterState(price: PriceFilter.free)), ['free']);
      expect(run(const SearchFilterState(price: PriceFilter.paid)), [
        'paid',
        'it',
        'foc',
        'dec',
      ]);
    });

    test('dates: today, tomorrow, this week, this month, custom', () {
      expect(run(const SearchFilterState(date: DateFilter.today)), ['free']);
      expect(run(const SearchFilterState(date: DateFilter.tomorrow)), ['paid']);
      expect(run(const SearchFilterState(date: DateFilter.thisWeek)), [
        'free',
        'paid',
      ]);
      expect(run(const SearchFilterState(date: DateFilter.thisMonth)), [
        'free',
        'paid',
        'it',
        'foc',
      ]);
      expect(
        run(
          SearchFilterState(
            date: DateFilter.custom,
            from: shiftDate(11, 10),
            to: shiftDate(11, 30),
          ),
        ),
        ['it', 'foc'],
      );
    });

    test('department includes faculty events of that department', () {
      expect(run(const SearchFilterState(departments: {'IT'})), ['it', 'foc']);
      expect(run(const SearchFilterState(departments: {'EE'})), isEmpty);
    });

    test('level, venue, category, preset', () {
      expect(run(const SearchFilterState(levels: {EventLevel.faculty})), [
        'foc',
      ]);
      expect(run(const SearchFilterState(venue: 'Seminar Hall')), ['paid']);
      expect(run(const SearchFilterState(categories: {'talk'})), ['free']);
      expect(run(const SearchFilterState(preset: DiscoveryPreset.department)), [
        'it',
        'foc',
      ]);
    });

    test('sorts: price low → high, popularity', () {
      expect(run(const SearchFilterState(), SortOption.priceLow).first, 'free');
      expect(
        run(const SearchFilterState(), SortOption.popularity).first,
        'paid',
      );
    });

    test('venue options are unique and sorted', () {
      expect(DiscoveryLogic.venues(events), [
        'Main Auditorium',
        'Seminar Hall',
      ]);
    });
  });

  group('SearchFilterState', () {
    test('activeCount, toggle, clear flags', () {
      const f = SearchFilterState();
      expect(f.isEmpty, isTrue);
      final g = f.copyWith(
        price: PriceFilter.free,
        departments: SearchFilterState.toggle(f.departments, 'IT'),
        venue: 'Hall',
      );
      expect(g.activeCount, 3);
      expect(g.copyWith(clearVenue: true).venue, isNull);
      expect(SearchFilterState.toggle(g.departments, 'IT'), isEmpty);
      final custom = g.copyWith(
        date: DateFilter.custom,
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 2),
      );
      expect(custom.hasCustomRange, isTrue);
      expect(custom.withoutDate().date, DateFilter.any);
      expect(custom.withoutDate().from, isNull);
      expect(custom.withoutDate().venue, 'Hall');
    });

    test('presets map to filters and sorts', () {
      expect(
        SearchFilterState.forPreset(DiscoveryPreset.today).date,
        DateFilter.today,
      );
      expect(
        SearchFilterState.forPreset(DiscoveryPreset.trending).preset,
        DiscoveryPreset.trending,
      );
      expect(
        DiscoveryLogic.sortFor(DiscoveryPreset.trending),
        SortOption.popularity,
      );
      expect(DiscoveryPreset.parse('forYou'), DiscoveryPreset.forYou);
      expect(DiscoveryPreset.parse('nope'), isNull);
      expect(
        SearchFilterState.forPreset(
          DiscoveryPreset.forYou,
        ).copyWith(clearPreset: true).preset,
        isNull,
      );
    });
  });
}
