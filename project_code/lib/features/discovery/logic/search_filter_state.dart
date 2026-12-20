import 'package:equatable/equatable.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/enums.dart';

/// Home sections that can open Search pre-filtered ("See all").
enum DiscoveryPreset {
  forYou('For You', Icons.auto_awesome_rounded),
  trending('Trending', Icons.local_fire_department_rounded),
  today('Happening Today', Icons.today_rounded),
  thisWeek('This Week', Icons.date_range_rounded),
  comingSoon('Coming Soon', Icons.upcoming_rounded),
  department('Your Department', Icons.account_balance_rounded),
  recommended('Recommended', Icons.lightbulb_rounded);

  const DiscoveryPreset(this.label, this.icon);
  final String label;
  final IconData icon;

  static DiscoveryPreset? parse(String? v) {
    for (final p in values) {
      if (p.name == v) return p;
    }
    return null;
  }
}

enum PriceFilter {
  all('All'),
  free('Free'),
  paid('Paid');

  const PriceFilter(this.label);
  final String label;
}

enum DateFilter {
  any('Any time'),
  today('Today'),
  tomorrow('Tomorrow'),
  thisWeek('This Week'),
  thisMonth('This Month'),
  custom('Custom');

  const DateFilter(this.label);
  final String label;
}

enum SortOption {
  relevance('Relevance'),
  date('Date'),
  priceLow('Price: Low to High'),
  popularity('Popularity');

  const SortOption(this.label);
  final String label;
}

/// Everything the student picked on the Filters sheet (immutable).
/// Shared by Search, Explore and the Filters sheet / side panel.
class SearchFilterState extends Equatable {
  const SearchFilterState({
    this.price = PriceFilter.all,
    this.date = DateFilter.any,
    this.from,
    this.to,
    this.departments = const {},
    this.levels = const {},
    this.venue,
    this.categories = const {},
    this.preset,
  });

  /// Filters a Home "See all" opens with.
  factory SearchFilterState.forPreset(DiscoveryPreset? p) => switch (p) {
    DiscoveryPreset.today => const SearchFilterState(date: DateFilter.today),
    DiscoveryPreset.thisWeek => const SearchFilterState(
      date: DateFilter.thisWeek,
    ),
    null => const SearchFilterState(),
    _ => SearchFilterState(preset: p),
  };

  final PriceFilter price;
  final DateFilter date;

  /// Custom range (PKT days, both inclusive). Used when [date] is custom.
  final DateTime? from;
  final DateTime? to;
  final Set<String> departments;
  final Set<EventLevel> levels;

  /// Exact venue name (null = all venues).
  final String? venue;
  final Set<String> categories;

  /// Section the list came from (removable chip above the results).
  final DiscoveryPreset? preset;

  bool get hasCustomRange =>
      date == DateFilter.custom && from != null && to != null;

  /// Number shown on the Filter button badge.
  int get activeCount => [
    price != PriceFilter.all,
    date != DateFilter.any,
    departments.isNotEmpty,
    levels.isNotEmpty,
    venue != null,
    categories.isNotEmpty,
  ].where((v) => v).length;

  bool get isEmpty => activeCount == 0 && preset == null;

  SearchFilterState copyWith({
    PriceFilter? price,
    DateFilter? date,
    DateTime? from,
    DateTime? to,
    Set<String>? departments,
    Set<EventLevel>? levels,
    String? venue,
    bool clearVenue = false,
    Set<String>? categories,
    bool clearPreset = false,
  }) => SearchFilterState(
    price: price ?? this.price,
    date: date ?? this.date,
    from: from ?? this.from,
    to: to ?? this.to,
    departments: departments ?? this.departments,
    levels: levels ?? this.levels,
    venue: clearVenue ? null : venue ?? this.venue,
    categories: categories ?? this.categories,
    preset: clearPreset ? null : preset,
  );

  /// Same filters without any date (also clears a custom range).
  SearchFilterState withoutDate() => SearchFilterState(
    price: price,
    departments: departments,
    levels: levels,
    venue: venue,
    categories: categories,
    preset: preset,
  );

  /// Same filters with [value] added to / removed from [set].
  static Set<T> toggle<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  @override
  List<Object?> get props => [
    price,
    date,
    from,
    to,
    departments,
    levels,
    venue,
    categories,
    preset,
  ];
}
