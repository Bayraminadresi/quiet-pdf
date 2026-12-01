import 'package:pdfrx/pdfrx.dart';

import 'reflow.dart';

/// Builds reading mode paragraphs from a PDF page's structured text.
List<Paragraph> paragraphsFromPageText(PdfPageText text) {
  final full = text.fullText;
  final rects = text.charRects;
  final lines = <SrcLine>[];
  for (final l in splitLines(full)) {
    double? left, top, right, bottom;
    for (var i = l.start; i < l.start + l.text.length && i < rects.length; i++) {
      if (full[i].trim().isEmpty) continue;
      final r = rects[i];
      // PDF y grows upwards; flip it so top < bottom.
      final t = -r.top;
      final b = -r.bottom;
      left = left == null || r.left < left ? r.left : left;
      right = right == null || r.right > right ? r.right : right;
      top = top == null || t < top ? t : top;
      bottom = bottom == null || b > bottom ? b : bottom;
    }
    lines.add(SrcLine(l.text, l.start, left: left ?? 0, top: top ?? 0, right: right ?? 0, bottom: bottom ?? 0));
  }
  return reflowLines(lines);
}
