import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/search_keywords.dart';
import '../data/models/event_model.dart';
import '../features/discovery/logic/discovery_logic.dart';
import '../features/discovery/logic/search_filter_state.dart';
import 'discovery_provider.dart';

/// M05 — Search / Explore state: query, filters and sort over the shared
/// [DiscoveryProvider] cache. Fewer than [minLocal] local hits → ONE
/// server query on the first word of 2+ letters (merged, cached per word).
class SearchProvider extends ChangeNotifier {
  SearchProvider({
    required this._discovery,
    this._query = '',
    SearchFilterState filters = const SearchFilterState(),
    SortOption? sort,
  }) : _filters = filters,
       _sort = sort ?? DiscoveryLogic.sortFor(filters.preset) {
    _discovery.addListener(_onDiscovery);
    _discovery.start();
    _searchRemote();
  }

  static const int minLocal = 5;

  final DiscoveryProvider _discovery;
  String _query;
  SearchFilterState _filters;
  SortOption _sort;

  final Map<String, List<EventModel>> _remote = {};
  String? _searching;
  AppException? _remoteError;
  List<EventModel>? _results;
  bool _disposed = false;

  String get query => _query;
  SearchFilterState get filters => _filters;
  SortOption get sort => _sort;
  bool get loaded => _discovery.loaded;
  AppException? get error => _discovery.error ?? _remoteError;
  bool get searchingServer => _searching != null;
  bool get hasMore => _discovery.hasMore;
  bool get loadingMore => _discovery.loadingMore;
  DiscoveryProvider get discovery => _discovery;

  /// Cache + server hits for the current first word (deduplicated).
  List<EventModel> get _pool {
    final local = _discovery.events;
    final token = SearchKeywords.queryToken(_query);
    final extra = token == null ? null : _remote[token];
    if (extra == null || extra.isEmpty) return local;
    return DiscoveryLogic.visible(
      [...local, ...extra],
      _discovery.user,
      _discovery.now,
    );
  }

  List<EventModel> get results => _results ??= _run(_filters);

  List<EventModel> _run(SearchFilterState f) => DiscoveryLogic.search(
    _pool,
    query: _query,
    filters: f,
    sort: _sort,
    user: _discovery.user,
    now: _discovery.now,
  );

  /// Live count for "Apply Filters (12 events)".
  int countFor(SearchFilterState f) =>
      f == _filters ? results.length : _run(f).length;

  /// Venue options = venues that have events now.
  List<String> get venues => DiscoveryLogic.venues(_pool);

  void setQuery(String q) {
    if (q == _query) return;
    _query = q;
    _changed();
    _searchRemote();
  }

  void setFilters(SearchFilterState f) {
    if (f == _filters) return;
    _filters = f;
    _changed();
  }

  void setSort(SortOption s) {
    if (s == _sort) return;
    _sort = s;
    _changed();
  }

  void clearFilters() => setFilters(const SearchFilterState());

  Future<void> refresh() async {
    _remote.clear();
    await _discovery.refresh();
    await _searchRemote();
  }

  Future<void> loadMore() => _discovery.loadMore();

  void _changed() {
    if (_disposed) return;
    _results = null;
    notifyListeners();
  }

  void _onDiscovery() {
    _changed();
    _searchRemote();
  }

  Future<void> _searchRemote() async {
    final first = SearchKeywords.queryToken(_query);
    if (first == null || !_discovery.loaded) return;
    if (_remote.containsKey(first) || _searching == first) return;
    final local = DiscoveryLogic.search(
      _discovery.events,
      query: _query,
      filters: const SearchFilterState(),
      sort: SortOption.date,
      user: _discovery.user,
      now: _discovery.now,
    );
    if (local.length >= minLocal) return;
    _searching = first;
    _remoteError = null;
    _changed();
    try {
      _remote[first] = await _discovery.searchServer(first);
    } on AppException catch (e) {
      _remoteError = e;
    }
    if (_searching == first) _searching = null;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _discovery.removeListener(_onDiscovery);
    super.dispose();
  }
}
