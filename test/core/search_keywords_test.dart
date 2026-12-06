import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/app_constants.dart';
import 'package:unievent_360/core/utils/search_keywords.dart';

void main() {
  test('builds whole words and prefixes', () {
    final k = SearchKeywords.build(title: 'Flutter Workshop', category: 'tech');
    expect(k, containsAll(['flutter', 'workshop', 'tech', 'fl', 'flu', 'wor']));
    expect(k.toSet().length, k.length, reason: 'no duplicates');
  });

  test('whole words come before prefixes', () {
    final k = SearchKeywords.build(title: 'Hackathon AI');
    expect(k.indexOf('hackathon'), lessThan(k.indexOf('ha')));
    expect(k.indexOf('ai'), lessThan(k.indexOf('ha')));
  });

  test('is capped', () {
    String word(int i) =>
        '${String.fromCharCode(97 + i % 26)}${String.fromCharCode(97 + i ~/ 26)}qrst';
    final k = SearchKeywords.build(title: List.generate(60, word).join(' '));
    expect(k.length, AppConstants.maxSearchKeywords);
  });

  test('queryToken returns the first real word', () {
    expect(SearchKeywords.queryToken('  Flutter!! workshop'), 'flutter');
    expect(SearchKeywords.queryToken('a'), isNull);
  });
}
