/// Turns the lines of one PDF page into paragraphs that fit a phone screen.
///
/// Pure Dart (no PDF library), so it can be tested on its own. Coordinates use
/// a top-down y axis: [SrcLine.top] is smaller than [SrcLine.bottom].
library;

/// One text line on the page.
class SrcLine {
  /// Line text, without the trailing line break.
  final String text;

  /// Index of `text[0]` in the page's full text.
  final int start;

  final double left;
  final double top;
  final double right;
  final double bottom;

  const SrcLine(this.text, this.start, {this.left = 0, this.top = 0, this.right = 0, this.bottom = 0});

  double get height => bottom - top;
  double get width => right - left;
}

/// One paragraph in reading mode.
class Paragraph {
  final String text;

  /// For every character in [text], its index in the page's full text,
  /// or -1 for a space that was added when two lines were joined.
  final List<int> map;

  final bool isHeading;

  const Paragraph(this.text, this.map, {this.isHeading = false});

  /// Page text range `[start, end)` covered by `text[a..b)`, or null when the
  /// selection only contains added spaces.
  (int, int)? sourceRange(int a, int b) {
    if (a > b) (a, b) = (b, a);
    a = a.clamp(0, map.length);
    b = b.clamp(0, map.length);
    int? lo;
    int? hi;
    for (var i = a; i < b; i++) {
      final m = map[i];
      if (m < 0) continue;
      lo ??= m;
      hi = m;
    }
    if (lo == null || hi == null) return null;
    return (lo, hi + 1);
  }
}

final RegExp _pageNumberLine = RegExp(
  r'^\s*(page|sayfa|p\.|s\.)?\s*[-–—]?\s*\d{1,4}\s*([/–—-]|of|\/)?\s*(\d{1,4})?\s*[-–—]?\s*$',
  caseSensitive: false,
);
final RegExp _bulletStart = RegExp(r'^\s*([•●▪◦·*–—-]\s|\(?\d{1,3}[.)]\s|\(?[a-zA-Z][.)]\s)');
final RegExp _sentenceEnd = RegExp('[.!?:;"”’»)\\]]\$');
final RegExp _lowerStart = RegExp(r'^[a-zçğıöşüâîûß]');
final RegExp _letterHyphenEnd = RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû]-$');

double _median(List<double> values) {
  if (values.isEmpty) return 0;
  final s = [...values]..sort();
  return s[s.length ~/ 2];
}

/// Builds paragraphs from page lines in reading order.
List<Paragraph> reflowLines(List<SrcLine> input) {
  final lines = [
    for (final l in input)
      if (l.text.trim().isNotEmpty) l,
  ];
  // Running headers and footers: a lone page number at the top or bottom.
  while (lines.isNotEmpty && _pageNumberLine.hasMatch(lines.first.text)) {
    lines.removeAt(0);
  }
  while (lines.isNotEmpty && _pageNumberLine.hasMatch(lines.last.text)) {
    lines.removeLast();
  }
  if (lines.isEmpty) return const [];

  final hasGeometry = lines.any((l) => l.height > 0);
  final rightEdge = hasGeometry ? _median([for (final l in lines) l.right]) : 0.0;
  final leftEdge = hasGeometry ? _median([for (final l in lines) l.left]) : 0.0;
  final columnWidth = rightEdge - leftEdge;

  // The PDF engine sometimes returns two printed rows as one line (for example when it
  // joins a hyphenated word). Such a line is twice as tall but also holds about twice
  // as many characters per width, unlike a heading set in a bigger font.
  double density(SrcLine l) => l.width > 0 ? l.text.trim().length / l.width : 0;
  final normalDensity = hasGeometry ? _median([for (final l in lines) if (l.width > 0) density(l)]) : 0.0;
  final rawHeight = hasGeometry ? _median([for (final l in lines) if (l.height > 0) l.height]) : 0.0;
  double rowHeight(SrcLine l) {
    if (normalDensity <= 0 || rawHeight <= 0 || l.height < rawHeight * 1.6) return l.height;
    final rows = (density(l) / normalDensity).round();
    return rows >= 2 ? l.height / rows : l.height;
  }

  final lineHeight = rawHeight;

  bool isLarger(SrcLine l) => hasGeometry && lineHeight > 0 && rowHeight(l) > lineHeight * 1.25;

  bool startsNewParagraph(SrcLine prev, SrcLine cur) {
    if (_bulletStart.hasMatch(cur.text)) return true;
    if (!hasGeometry) {
      return _sentenceEnd.hasMatch(prev.text.trimRight()) && !_lowerStart.hasMatch(cur.text.trimLeft());
    }
    final h = lineHeight > 0 ? lineHeight : 10.0;
    // A clearly bigger gap than normal line spacing.
    if (cur.top - prev.bottom > h * 0.8) return true;
    // A change of font size, as between a heading and body text.
    if (prev.height > 0 && cur.height > 0) {
      final ratio = rowHeight(cur) / rowHeight(prev);
      if (ratio > 1.25 || ratio < 0.8) return true;
    }
    // First-line indent.
    if (cur.left - leftEdge > h * 1.2 && (prev.left - leftEdge).abs() < h * 0.6) return true;
    // The previous line stopped early after a full sentence.
    final prevShort = columnWidth > 0 && prev.right < rightEdge - columnWidth * 0.12;
    if (prevShort && _sentenceEnd.hasMatch(prev.text.trimRight())) return true;
    return false;
  }

  final result = <Paragraph>[];
  final buf = StringBuffer();
  final map = <int>[];
  var heading = false;
  var lineCount = 0;

  void flush() {
    if (buf.isEmpty) return;
    var text = buf.toString();
    var m = List<int>.of(map);
    // Trim added or real spaces at both ends.
    var s = 0;
    var e = text.length;
    while (s < e && text[s].trim().isEmpty) {
      s++;
    }
    while (e > s && text[e - 1].trim().isEmpty) {
      e--;
    }
    text = text.substring(s, e);
    m = m.sublist(s, e);
    if (text.isNotEmpty) result.add(Paragraph(text, m, isHeading: heading && lineCount <= 3 && text.length < 160));
    buf.clear();
    map.clear();
    heading = false;
    lineCount = 0;
  }

  void addLine(SrcLine l) {
    final text = l.text;
    if (buf.isNotEmpty) {
      final current = buf.toString();
      if (_letterHyphenEnd.hasMatch(current) && _lowerStart.hasMatch(text.trimLeft())) {
        // "infor-" + "mation" → "information": drop the hyphen.
        final cut = current.length - 1;
        final keep = current.substring(0, cut);
        buf
          ..clear()
          ..write(keep);
        map.removeLast();
      } else if (!current.endsWith(' ')) {
        buf.write(' ');
        map.add(-1);
      }
    }
    for (var i = 0; i < text.length; i++) {
      buf.write(text[i]);
      map.add(l.start + i);
    }
    lineCount++;
  }

  SrcLine? prev;
  for (final l in lines) {
    if (prev != null && startsNewParagraph(prev, l)) flush();
    if (buf.isEmpty) heading = isLarger(l);
    addLine(l);
    prev = l;
  }
  flush();
  return result;
}

/// Splits a page's full text at line breaks. Geometry is filled in by the caller.
List<SrcLine> splitLines(String fullText) {
  final out = <SrcLine>[];
  var start = 0;
  for (var i = 0; i <= fullText.length; i++) {
    if (i == fullText.length || fullText[i] == '\n') {
      if (i > start) out.add(SrcLine(fullText.substring(start, i), start));
      start = i + 1;
    }
  }
  return out;
}
