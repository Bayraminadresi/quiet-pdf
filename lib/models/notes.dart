import 'dart:convert';

import 'drawing.dart';

/// Highlight colors, stored by name.
enum HighlightColor {
  yellow(0xFFFFD54F),
  green(0xFF81C784),
  blue(0xFF64B5F6),
  pink(0xFFF48FB1);

  final int argb;
  const HighlightColor(this.argb);

  static HighlightColor fromName(String? name) =>
      HighlightColor.values.firstWhere((c) => c.name == name, orElse: () => HighlightColor.yellow);
}

/// A highlighted piece of text on one page.
///
/// [start] and [end] are indices in the page's structured text (end exclusive).
class Highlight {
  final String id;
  final int page;
  final int start;
  final int end;
  final String text;
  final HighlightColor color;
  final String note;
  final DateTime created;

  const Highlight({
    required this.id,
    required this.page,
    required this.start,
    required this.end,
    required this.text,
    this.color = HighlightColor.yellow,
    this.note = '',
    required this.created,
  });

  Highlight copyWith({HighlightColor? color, String? note}) => Highlight(
    id: id,
    page: page,
    start: start,
    end: end,
    text: text,
    color: color ?? this.color,
    note: note ?? this.note,
    created: created,
  );

  bool overlaps(int page, int start, int end) => this.page == page && this.start < end && start < this.end;

  Map<String, Object?> toJson() => {
    'id': id,
    'page': page,
    'start': start,
    'end': end,
    'text': text,
    'color': color.name,
    'note': note,
    'created': created.toIso8601String(),
  };

  static Highlight? fromJson(Object? j) {
    if (j is! Map) return null;
    final page = j['page'];
    final start = j['start'];
    final end = j['end'];
    if (page is! int || start is! int || end is! int || end <= start) return null;
    return Highlight(
      id: j['id'] is String ? j['id'] as String : '$page-$start-$end',
      page: page,
      start: start,
      end: end,
      text: j['text'] is String ? j['text'] as String : '',
      color: HighlightColor.fromName(j['color'] as String?),
      note: j['note'] is String ? j['note'] as String : '',
      created: DateTime.tryParse('${j['created']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// All highlights, drawings and bookmarks of one document.
class DocNotes {
  final List<Highlight> highlights;

  /// Bookmarked page numbers.
  final Set<int> bookmarks;

  /// Lines drawn on the pages, oldest first.
  final List<Stroke> strokes;

  DocNotes({List<Highlight>? highlights, Set<int>? bookmarks, List<Stroke>? strokes})
    : highlights = highlights ?? [],
      bookmarks = bookmarks ?? {},
      strokes = strokes ?? [];

  bool get isEmpty => highlights.isEmpty && bookmarks.isEmpty && strokes.isEmpty;

  /// Whether there is something that can be written into a copy of the PDF.
  bool get hasMarkings => highlights.isNotEmpty || strokes.isNotEmpty;

  Iterable<Stroke> strokesOn(int page) => strokes.where((s) => s.page == page);

  Set<int> get drawnPages => {for (final s in strokes) s.page};

  /// Highlights sorted by page, then by position on the page.
  List<Highlight> get sorted => [...highlights]
    ..sort((a, b) => a.page != b.page ? a.page.compareTo(b.page) : a.start.compareTo(b.start));

  List<Highlight> onPage(int page) => [
    for (final h in highlights)
      if (h.page == page) h,
  ];

  List<int> get sortedBookmarks => bookmarks.toList()..sort();

  String encode() => jsonEncode({
    'version': 1,
    'highlights': [for (final h in highlights) h.toJson()],
    'bookmarks': sortedBookmarks,
    if (strokes.isNotEmpty) 'strokes': [for (final s in strokes) s.toJson()],
  });

  static DocNotes decode(String source) {
    try {
      final j = jsonDecode(source);
      if (j is! Map) return DocNotes();
      return DocNotes(
        highlights: [
          for (final h in (j['highlights'] as List? ?? const [])) ?Highlight.fromJson(h),
        ],
        bookmarks: {
          for (final b in (j['bookmarks'] as List? ?? const []))
            if (b is int && b > 0) b,
        },
        strokes: [for (final s in (j['strokes'] as List? ?? const [])) ?Stroke.fromJson(s)],
      );
    } catch (_) {
      return DocNotes();
    }
  }
}
