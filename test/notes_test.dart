import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_pdf/models/export.dart';
import 'package:quiet_pdf/models/notes.dart';
import 'package:quiet_pdf/services/library.dart';
import 'package:quiet_pdf/strings.dart';

Highlight hl(int page, int start, int end, {String text = 'text', String note = '', HighlightColor c = HighlightColor.yellow}) =>
    Highlight(id: '$page-$start', page: page, start: start, end: end, text: text, note: note, color: c, created: DateTime(2026));

void main() {
  test('notes survive a save and load', () {
    final n = DocNotes(highlights: [hl(3, 10, 20, note: 'why', c: HighlightColor.blue)], bookmarks: {7, 2});
    final back = DocNotes.decode(n.encode());
    expect(back.highlights.single.page, 3);
    expect(back.highlights.single.note, 'why');
    expect(back.highlights.single.color, HighlightColor.blue);
    expect(back.sortedBookmarks, [2, 7]);
  });

  test('broken or foreign data does not crash', () {
    expect(DocNotes.decode('not json').isEmpty, isTrue);
    expect(DocNotes.decode('[1,2]').isEmpty, isTrue);
    final n = DocNotes.decode('{"highlights":[{"page":1,"start":5,"end":2},{"page":"x"},{"page":2,"start":0,"end":3}],"bookmarks":[0,-1,4,"a"]}');
    expect(n.highlights, hasLength(1));
    expect(n.bookmarks, {4});
  });

  test('sorted orders by page then position', () {
    final n = DocNotes(highlights: [hl(5, 0, 1), hl(1, 50, 60), hl(1, 3, 4)]);
    expect(n.sorted.map((h) => (h.page, h.start)), [(1, 3), (1, 50), (5, 0)]);
  });

  group('markdown export', () {
    setUp(() => S.lang = AppLang.en);

    test('lists highlights with notes and bookmarks', () {
      final n = DocNotes(highlights: [hl(2, 0, 5, text: 'Hello\n  world', note: 'line one\nline two')], bookmarks: {9});
      final md = notesToMarkdown('My Book', n, now: DateTime(2026, 12, 1));
      expect(md, contains('# My Book'));
      expect(md, contains('- **p. 2** “Hello world”'));
      expect(md, contains('  - Note: line one\n    line two'));
      expect(md, contains('## Bookmarks'));
      expect(md, contains('- Page 9'));
    });

    test('Turkish labels', () {
      S.lang = AppLang.tr;
      final md = notesToMarkdown('Kitap', DocNotes(highlights: [hl(4, 0, 2)]), now: DateTime(2026, 12, 1));
      expect(md, contains('## Vurgular'));
      expect(md, contains('**s. 4**'));
      expect(md, isNot(contains('## Yer imleri')));
    });

    test('PDF keeps its own name and always ends in .pdf', () {
      expect(pdfFileName('Ders notu.pdf'), 'Ders notu.pdf');
      expect(pdfFileName('RAPOR.PDF'), 'RAPOR.pdf');
      expect(pdfFileName('download'), 'download.pdf');
      expect(pdfFileName('a/b:c?.pdf'), 'a_b_c_.pdf');
      expect(pdfFileName('  '), 'document.pdf');
      expect(pdfFileName('ş' * 300).length, 104);
    });

    test('file name is safe', () {
      expect(exportFileName('a/b:c*?'), 'a_b_c__ - notes.md');
      expect(exportFileName('   '), 'notes - notes.md');
    });
  });

  group('library', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('quiet_pdf_test'));
    tearDown(() async => dir.delete(recursive: true));

    Future<File> copy(Library lib, String id) async {
      final f = File('${lib.docsDir.path}/$id.pdf');
      await f.writeAsString('%PDF-1.4 test');
      return f;
    }

    test('keeps recent order, progress and survives reload', () async {
      final lib = Library();
      await lib.load(root: dir);
      final a = await copy(lib, 'aaa');
      final b = await copy(lib, 'bbb');
      await lib.touch(id: 'aaa', name: 'A.pdf', path: a.path, size: 10);
      await lib.touch(id: 'bbb', name: 'B.pdf', path: b.path, size: 20);
      await lib.updateProgress('aaa', page: 4, pageCount: 10);
      await lib.touch(id: 'aaa', name: 'A.pdf', path: a.path, size: 10);

      final again = Library();
      await again.load(root: dir);
      expect(again.docs.map((d) => d.id), ['aaa', 'bbb']);
      expect(again.docs.first.lastPage, 4);
      expect(again.docs.first.title, 'A');
    });

    test('remove deletes the copy, and notes only when asked', () async {
      final lib = Library();
      await lib.load(root: dir);
      final a = await copy(lib, 'aaa');
      await lib.touch(id: 'aaa', name: 'A.pdf', path: a.path, size: 10);
      await lib.saveNotes('aaa', DocNotes(bookmarks: {3}));
      await lib.remove('aaa');
      expect(await a.exists(), isFalse);
      expect((await lib.notes('aaa')).bookmarks, {3});

      final again = Library();
      await again.load(root: dir);
      expect((await again.notes('aaa')).bookmarks, {3});
      await again.remove('aaa', deleteNotes: true);
      final third = Library();
      await third.load(root: dir);
      expect((await third.notes('aaa')).isEmpty, isTrue);
    });

    test('copies that are not in the list are cleaned up on load', () async {
      final lib = Library();
      await lib.load(root: dir);
      final orphan = await copy(lib, 'orphan');
      final again = Library();
      await again.load(root: dir);
      expect(await orphan.exists(), isFalse);
    });
  });
}
