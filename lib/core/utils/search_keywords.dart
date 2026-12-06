import '../constants/app_constants.dart';

/// Builds `searchKeywords` for an event so Firestore can search with a single
/// `array-contains` query (free plan: no full-text search service).
abstract final class SearchKeywords {
  static final RegExp _split = RegExp(r'[^a-z0-9]+');

  /// Lower-case words split on anything that isn't a letter/digit.
  static List<String> words(String text) => text
      .toLowerCase()
      .split(_split)
      .where((w) => w.length >= 2)
      .toList(growable: false);

  /// Whole words first (most important), then prefixes (≥ 2 chars) for
  /// search-as-you-type. Deduplicated, capped at [AppConstants.maxSearchKeywords].
  static List<String> build({
    required String title,
    List<String> tags = const [],
    String? venueName,
    List<String> speakers = const [],
    String? organizer,
    String? category,
  }) {
    final sources = <String>[
      title,
      ...tags,
      ?category,
      ?venueName,
      ...speakers,
      ?organizer,
    ];
    final allWords = <String>[for (final s in sources) ...words(s)];

    final out = <String>{};
    for (final w in allWords) {
      out.add(w);
    }
    for (final w in allWords) {
      final max = w.length > 15 ? 15 : w.length;
      for (var i = 2; i < max; i++) {
        out.add(w.substring(0, i));
      }
    }
    return out.take(AppConstants.maxSearchKeywords).toList(growable: false);
  }

  /// The single token we query with (first word of the user's query).
  static String? queryToken(String query) {
    final w = words(query);
    return w.isEmpty ? null : w.first;
  }
}
