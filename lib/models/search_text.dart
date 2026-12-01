/// Search helpers shared by in-document search and the home screen search.
///
/// Matching ignores case and the Turkish dotted/dotless i difference (i, ı, İ, I),
/// and a space in the query also matches a line break or several spaces in the PDF text.
library;

const _iVariants = 'iıİI';

/// Folds [s] for searching. The result has exactly the same length as [s], so
/// positions found in it point at the same characters in the original text.
String foldForSearch(String s) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (_iVariants.contains(c)) {
      b.write('i');
      continue;
    }
    final l = c.toLowerCase();
    b.write(l.length == 1 ? l : c);
  }
  return b.toString();
}

/// Normalizes a typed query: trims it and collapses inner whitespace.
String cleanQuery(String q) => q.trim().replaceAll(RegExp(r'\s+'), ' ');

/// A pattern for the PDF engine's searcher with the same matching rules as [foldForSearch].
RegExp searchPattern(String query) {
  final q = cleanQuery(query);
  final b = StringBuffer();
  for (var i = 0; i < q.length; i++) {
    final c = q[i];
    if (c == ' ') {
      b.write(r'\s+');
    } else if (_iVariants.contains(c)) {
      b.write('[iıİI]');
    } else {
      b.write(RegExp.escape(c));
    }
  }
  return RegExp(b.toString(), caseSensitive: false, unicode: true);
}

/// One match of a query in a page's text.
class TextHit {
  final int page;

  /// Short piece of text around the match, on one line.
  final String snippet;

  /// Where the match is inside [snippet].
  final int matchStart;
  final int matchEnd;

  const TextHit(this.page, this.snippet, this.matchStart, this.matchEnd);
}

/// Finds [query] in page texts (index 0 = page 1). Returns at most [limit] hits,
/// and the total number of matches found (counting stops at [countLimit]).
(List<TextHit>, int) findInPages(List<String> pages, String query, {int limit = 3, int countLimit = 999}) {
  final q = foldForSearch(cleanQuery(query));
  if (q.isEmpty) return (const [], 0);
  final pattern = RegExp(
    q.split(' ').map(RegExp.escape).join(r'\s+'),
  );
  final hits = <TextHit>[];
  var count = 0;
  for (var p = 0; p < pages.length && count < countLimit; p++) {
    final text = pages[p];
    final folded = foldForSearch(text);
    for (final m in pattern.allMatches(folded)) {
      count++;
      if (hits.length < limit) hits.add(_hit(p + 1, text, m.start, m.end));
      if (count >= countLimit) break;
    }
  }
  return (hits, count);
}

TextHit _hit(int page, String text, int start, int end) {
  const context = 40;
  var s = start - context;
  var e = end + context;
  if (s < 0) s = 0;
  if (e > text.length) e = text.length;
  // Do not cut words in half at the edges.
  while (s > 0 && s > start - context - 15 && text[s - 1].trim().isNotEmpty) {
    s--;
  }
  while (e < text.length && e < end + context + 15 && text[e].trim().isNotEmpty) {
    e++;
  }
  final before = text.substring(s, start).replaceAll(RegExp(r'\s+'), ' ');
  final match = text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');
  final after = text.substring(end, e).replaceAll(RegExp(r'\s+'), ' ');
  final lead = s > 0 ? '…' : '';
  final tail = e < text.length ? '…' : '';
  final snippet = '$lead${before.trimLeft()}$match${after.trimRight()}$tail';
  final ms = lead.length + before.trimLeft().length;
  return TextHit(page, snippet, ms, ms + match.length);
}
