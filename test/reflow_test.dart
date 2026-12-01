import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_pdf/reflow/reflow.dart';

/// Builds lines like a simple one-column page: 10pt text, 14pt line pitch.
List<SrcLine> page(List<String> texts, {Map<int, double> extraGapBefore = const {}, Map<int, double> heights = const {}, Map<int, double> rights = const {}, Map<int, double> lefts = const {}}) {
  final out = <SrcLine>[];
  var y = 50.0;
  var index = 0;
  for (var i = 0; i < texts.length; i++) {
    y += extraGapBefore[i] ?? 0;
    final h = heights[i] ?? 10.0;
    out.add(SrcLine(texts[i], index, left: lefts[i] ?? 50, top: y, right: rights[i] ?? 500, bottom: y + h));
    index += texts[i].length + 1; // + line break
    y += h + 4;
  }
  return out;
}

void main() {
  test('joins wrapped lines of one paragraph with a space', () {
    final ps = reflowLines(page(['The quick brown fox jumps', 'over the lazy dog.']));
    expect(ps, hasLength(1));
    expect(ps.single.text, 'The quick brown fox jumps over the lazy dog.');
  });

  test('removes a line-end hyphen when the word continues in lower case', () {
    final ps = reflowLines(page(['This is infor-', 'mation about it.']));
    expect(ps.single.text, 'This is information about it.');
  });

  test('keeps a hyphen before an upper case word', () {
    final ps = reflowLines(page(['Visit the North-', 'East region today.']));
    expect(ps.single.text, 'Visit the North- East region today.');
  });

  test('a bigger vertical gap starts a new paragraph', () {
    final ps = reflowLines(page(['First paragraph line one', 'first paragraph line two', 'Second paragraph'], extraGapBefore: {2: 12}));
    expect(ps.map((p) => p.text), ['First paragraph line one first paragraph line two', 'Second paragraph']);
  });

  test('a short line ending a sentence closes the paragraph', () {
    final ps = reflowLines(page(['A full width line of text here', 'ends here.', 'Next one starts'], rights: {1: 200}));
    expect(ps, hasLength(2));
    expect(ps[1].text, 'Next one starts');
  });

  test('larger text becomes a heading', () {
    final ps = reflowLines(page(['Introduction', 'Body text line one', 'body text line two'], heights: {0: 16}));
    expect(ps.first.text, 'Introduction');
    expect(ps.first.isHeading, isTrue);
    expect(ps.last.isHeading, isFalse);
    expect(ps.last.text, 'Body text line one body text line two');
  });

  test('a line the engine joined from two rows is not taken for a heading', () {
    // Numbers measured from a real PDF: PDFium joined "infor-" + "mation" into one tall line.
    const a = 'Reading long documents on a phone is often painful because the page was made';
    const b = 'for paper. Columns are narrow, the text is small and you keep scrolling information sideways to follow each line. A reading mode takes the words from the page and';
    const c = 'lays them out again for the screen, so the text wraps at the edge of the';
    const d = 'display and the size can be changed freely.';
    final ps = reflowLines(const [
      SrcLine('Chapter 1: Notes on reading', 0, left: 56.8, top: -769.0, right: 296.0, bottom: -751.8),
      SrcLine(a, 30, left: 57.0, top: -738.9, right: 453.0, bottom: -728.5),
      SrcLine('for paper. Columns are narrow, the text is small and you keep scrolling', 110, left: 56.2, top: -724.1, right: 398.9, bottom: -713.6),
      SrcLine('sideways to follow each line. A reading mode takes the words from the page and', 190, left: 56.4, top: -709.1, right: 447.3, bottom: -698.7),
      SrcLine(c, 270, left: 56.7, top: -694.3, right: 399.2, bottom: -683.9),
      SrcLine(d, 350, left: 56.4, top: -679.4, right: 266.0, bottom: -669.0),
      SrcLine(a, 400, left: 57.0, top: -654.6, right: 453.0, bottom: -644.2),
      SrcLine(b, 480, left: 56.2, top: -639.8, right: 483.4, bottom: -614.5),
      SrcLine(c, 650, left: 56.7, top: -610.0, right: 399.2, bottom: -599.6),
      SrcLine(d, 730, left: 56.4, top: -595.2, right: 266.0, bottom: -584.8),
    ]);
    expect(ps.map((p) => p.isHeading), [true, false, false]);
    expect(ps.last.text, '$a $b $c $d');
  });

  test('bullets start new paragraphs', () {
    final ps = reflowLines(page(['Items:', '• apples', '• pears']));
    expect(ps.map((p) => p.text), ['Items:', '• apples', '• pears']);
  });

  test('drops a lone page number at the top or bottom', () {
    final ps = reflowLines(page(['12', 'Some text on the page.', 'Page 12 of 30']));
    expect(ps.map((p) => p.text), ['Some text on the page.']);
  });

  test('map points every character back to the page text', () {
    const full = 'Hello wor-\nld again';
    final lines = splitLines(full);
    final ps = reflowLines([
      SrcLine(lines[0].text, lines[0].start, left: 0, top: 0, right: 100, bottom: 10),
      SrcLine(lines[1].text, lines[1].start, left: 0, top: 14, right: 100, bottom: 24),
    ]);
    final p = ps.single;
    expect(p.text, 'Hello world again');
    for (var i = 0; i < p.text.length; i++) {
      final m = p.map[i];
      if (m >= 0) expect(full[m], p.text[i], reason: 'char $i');
    }
    // "world" in reading mode maps back to "wor-\nld" on the page.
    final r = p.sourceRange(6, 11)!;
    expect(full.substring(r.$1, r.$2), 'wor-\nld');
  });

  test('sourceRange ignores added spaces only', () {
    final ps = reflowLines(page(['one', 'two'], rights: {0: 500}));
    final p = ps.single;
    expect(p.text, 'one two');
    expect(p.map[3], -1);
    expect(p.sourceRange(3, 4), isNull);
  });

  test('text without geometry still splits on sentences', () {
    final ps = reflowLines(splitLines('First sentence.\nSecond one\ncontinues here'));
    expect(ps.map((p) => p.text), ['First sentence.', 'Second one continues here']);
  });

  test('empty page gives no paragraphs', () {
    expect(reflowLines(splitLines('')), isEmpty);
    expect(reflowLines(splitLines('  \n \n')), isEmpty);
  });
}
