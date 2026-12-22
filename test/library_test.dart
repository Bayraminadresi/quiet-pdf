import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quiet_pdf/models/notes.dart';
import 'package:quiet_pdf/services/library.dart';

void main() {
  late Directory root;
  late Library lib;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('quiet_pdf_library');
    lib = Library();
    await lib.load(root: root);
  });
  tearDown(() => root.delete(recursive: true));

  Future<File> add(String id) async {
    final f = File(p.join(lib.docsDir.path, '$id.pdf'));
    await f.writeAsString('%PDF $id');
    await lib.touch(id: id, name: 'Book $id.pdf', path: f.path, size: 6);
    return f;
  }

  Future<Library> reopen() async {
    final l = Library();
    await l.load(root: root);
    return l;
  }

  test('saves at the same time do not collide and the last one wins', () async {
    await add('a');
    final notes = DocNotes();
    await Future.wait([
      for (var i = 1; i <= 100; i++) lib.updateProgress('a', page: i, pageCount: 200),
      for (var i = 1; i <= 100; i++) lib.saveNotes('a', notes..bookmarks.add(i)),
    ]);
    final back = await reopen();
    expect(back.byId('a')!.lastPage, 100);
    expect((await back.notes('a')).bookmarks, hasLength(100));
  });

  for (final broken in ['[{"id":"a"', '{}', '']) {
    test('a broken list "$broken" does not delete the PDFs or notes', () async {
      final f = await add('a');
      await lib.saveNotes('a', DocNotes(bookmarks: {3}));
      await File(p.join(root.path, 'library.json')).writeAsString(broken);
      await reopen();
      final again = await reopen(); // the rebuilt list was saved
      expect(await f.exists(), isTrue);
      expect(again.docs.single.id, 'a');
      expect((await again.notes('a')).bookmarks, {3});
    });
  }

  test('copies missing from a good list are still cleaned up', () async {
    final kept = await add('a');
    final orphan = File(p.join(lib.docsDir.path, 'b.pdf'));
    await orphan.writeAsString('%PDF b');
    await reopen();
    expect(await kept.exists(), isTrue);
    expect(await orphan.exists(), isFalse);
  });
}
