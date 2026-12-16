import '../strings.dart';
import 'notes.dart';

/// Highlights, notes and bookmarks of one document as Markdown.
String notesToMarkdown(String title, DocNotes notes, {DateTime? now}) {
  final b = StringBuffer();
  final date = (now ?? DateTime.now()).toIso8601String().substring(0, 10);
  b.writeln('# $title');
  b.writeln();
  b.writeln('_${S.mdExported(date)}_');
  final hs = notes.sorted;
  if (hs.isNotEmpty) {
    b.writeln();
    b.writeln('## ${S.mdHighlights}');
    b.writeln();
    for (final h in hs) {
      final quote = h.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      b.writeln('- **${S.pageShort(h.page)}** “$quote”');
      final note = h.note.trim();
      if (note.isNotEmpty) {
        for (final (i, line) in note.split('\n').indexed) {
          b.writeln(i == 0 ? '  - ${S.mdNote}: $line' : '    $line');
        }
      }
    }
  }
  final bs = notes.sortedBookmarks;
  if (bs.isNotEmpty) {
    b.writeln();
    b.writeln('## ${S.mdBookmarks}');
    b.writeln();
    for (final p in bs) {
      b.writeln('- ${S.page(p)}');
    }
  }
  return b.toString();
}

/// The PDF's own name, made safe for saving and sharing, always ending in ".pdf".
String pdfFileName(String name) {
  var base = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  if (base.toLowerCase().endsWith('.pdf')) base = base.substring(0, base.length - 4).trim();
  // Android allows 255 bytes; Turkish letters take two.
  if (base.length > 100) base = base.substring(0, 100).trim();
  return '${base.isEmpty ? 'document' : base}.pdf';
}

/// A safe file name based on the document title.
String exportFileName(String title) {
  final clean = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  final base = clean.isEmpty ? 'notes' : (clean.length > 80 ? clean.substring(0, 80) : clean);
  return '$base - notes.md';
}
