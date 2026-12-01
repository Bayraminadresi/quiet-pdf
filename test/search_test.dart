import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_pdf/models/search_text.dart';

void main() {
  test('fold keeps length and ignores case and Turkish i forms', () {
    const s = 'İstanbul ISPARTA ılık Iğdır';
    final f = foldForSearch(s);
    expect(f.length, s.length);
    expect(f, 'istanbul isparta ilik iğdir');
  });

  test('engine pattern matches i forms and line breaks', () {
    final p = searchPattern('  istanbul   park ');
    expect(p.hasMatch('Visit İSTANBUL\npark today'), isTrue);
    expect(p.hasMatch('ıstanbul  park'), isTrue);
    expect(p.hasMatch('istanbulpark'), isFalse);
    expect(searchPattern('a.b').hasMatch('axb'), isFalse);
    expect(searchPattern('a.b').hasMatch('A.B'), isTrue);
  });

  test('findInPages returns pages, snippets and counts', () {
    final pages = [
      'Nothing here.',
      'The quick brown fox jumps over the lazy dog. Another FOX appears.',
      'A fox\nat the end',
    ];
    final (hits, count) = findInPages(pages, 'fox', limit: 2);
    expect(count, 3);
    expect(hits.map((h) => h.page), [2, 2]);
    final h = hits.first;
    expect(h.snippet.substring(h.matchStart, h.matchEnd), 'fox');

    final (hits2, count2) = findInPages(pages, 'fox at');
    expect(count2, 1);
    expect(hits2.single.page, 3);
    expect(hits2.single.snippet.substring(hits2.single.matchStart, hits2.single.matchEnd), 'fox at');
  });

  test('long pages get short snippets with ellipses', () {
    final page = '${'word ' * 50}target${' word' * 50}';
    final (hits, _) = findInPages([page], 'TARGET');
    final h = hits.single;
    expect(h.snippet.startsWith('…'), isTrue);
    expect(h.snippet.endsWith('…'), isTrue);
    expect(h.snippet.length, lessThan(140));
    expect(h.snippet.substring(h.matchStart, h.matchEnd), 'target');
  });

  test('empty query finds nothing', () {
    expect(findInPages(['abc'], '   ').$2, 0);
  });
}
