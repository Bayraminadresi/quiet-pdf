import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/notes.dart';
import 'text_index.dart';

/// A PDF in the recent list. [id] is the SHA-256 of the file's bytes, so the
/// same PDF opened from two places shares its reading position and notes.
class RecentDoc {
  final String id;
  final String name;
  final String path;
  final int size;
  final int lastPage;
  final int pageCount;
  final DateTime lastOpened;

  const RecentDoc({
    required this.id,
    required this.name,
    required this.path,
    required this.size,
    this.lastPage = 1,
    this.pageCount = 0,
    required this.lastOpened,
  });

  RecentDoc copyWith({String? name, int? lastPage, int? pageCount, DateTime? lastOpened, String? path, int? size}) =>
      RecentDoc(
        id: id,
        name: name ?? this.name,
        path: path ?? this.path,
        size: size ?? this.size,
        lastPage: lastPage ?? this.lastPage,
        pageCount: pageCount ?? this.pageCount,
        lastOpened: lastOpened ?? this.lastOpened,
      );

  /// Name without the ".pdf" ending, for titles.
  String get title {
    final n = name.trim();
    return n.toLowerCase().endsWith('.pdf') ? n.substring(0, n.length - 4) : n;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'path': path,
    'size': size,
    'lastPage': lastPage,
    'pageCount': pageCount,
    'lastOpened': lastOpened.toIso8601String(),
  };

  static RecentDoc? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['path'] is! String) return null;
    return RecentDoc(
      id: j['id'] as String,
      name: j['name'] is String ? j['name'] as String : 'document.pdf',
      path: j['path'] as String,
      size: j['size'] is int ? j['size'] as int : 0,
      lastPage: j['lastPage'] is int ? j['lastPage'] as int : 1,
      pageCount: j['pageCount'] is int ? j['pageCount'] as int : 0,
      lastOpened: DateTime.tryParse('${j['lastOpened']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Recent list, local copies of PDFs and per-document notes. Everything stays in app storage.
class Library {
  static const int maxRecent = 60;

  late Directory _root;

  /// Page texts for searching inside files from the home screen.
  late TextIndex textIndex;
  final List<RecentDoc> _docs = [];
  final Map<String, DocNotes> _notesCache = {};

  List<RecentDoc> get docs => List.unmodifiable(_docs);

  /// Where the native side writes copies of opened PDFs.
  Directory get docsDir => Directory(p.join(_root.path, 'docs'));
  Directory get _notesDir => Directory(p.join(_root.path, 'notes'));
  File get _listFile => File(p.join(_root.path, 'library.json'));

  Future<void> _writes = Future.value();

  /// Runs file changes one after another: two saves at once would share the same .tmp file.
  Future<void> _queued(Future<void> Function() change) {
    final done = _writes.then((_) => change());
    _writes = done.catchError((Object _) {}); // a failed save must not stop the next ones
    return done;
  }

  Future<void> load({Directory? root}) async {
    _root = root ?? await getApplicationSupportDirectory();
    await docsDir.create(recursive: true);
    await _notesDir.create(recursive: true);
    textIndex = TextIndex(Directory(p.join(_root.path, 'text')));
    _docs.clear();
    var broken = false;
    try {
      if (await _listFile.exists()) {
        final j = jsonDecode(await _listFile.readAsString());
        for (final e in j as List) {
          final d = RecentDoc.fromJson(e);
          if (d != null) _docs.add(d);
        }
      }
    } catch (_) {
      broken = true;
    }
    if (broken) await _rebuildFromCopies();
    _docs.sort((a, b) => b.lastOpened.compareTo(a.lastOpened));
    await _deleteOrphanCopies();
    await textIndex.keepOnly({for (final d in _docs) d.id});
  }

  /// The list file cannot be read: list the PDF copies again instead of losing them. File names
  /// and reading positions are gone, but notes are found again by the id in the copy's name.
  Future<void> _rebuildFromCopies() async {
    _docs.clear();
    await for (final e in docsDir.list()) {
      if (e is! File || p.extension(e.path) != '.pdf') continue;
      final id = p.basenameWithoutExtension(e.path);
      final stat = await e.stat();
      _docs.add(RecentDoc(
        id: id,
        name: 'PDF ${id.length > 8 ? id.substring(0, 8) : id}.pdf',
        path: e.path,
        size: stat.size,
        lastOpened: stat.modified,
      ));
    }
    await _save();
  }

  RecentDoc? byId(String id) {
    for (final d in _docs) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Adds or refreshes a document after it was copied into [docsDir].
  Future<RecentDoc> touch({required String id, required String name, required String path, required int size}) async {
    final old = byId(id);
    final doc = (old ?? RecentDoc(id: id, name: name, path: path, size: size, lastOpened: DateTime.now())).copyWith(
      name: name,
      path: path,
      size: size,
      lastOpened: DateTime.now(),
    );
    _docs
      ..removeWhere((d) => d.id == id)
      ..insert(0, doc);
    while (_docs.length > maxRecent) {
      final dropped = _docs.removeLast();
      await _deleteCopy(dropped);
      await textIndex.remove(dropped.id);
    }
    await _save();
    return doc;
  }

  Future<void> updateProgress(String id, {required int page, required int pageCount}) async {
    final i = _docs.indexWhere((d) => d.id == id);
    if (i < 0) return;
    if (_docs[i].lastPage == page && _docs[i].pageCount == pageCount) return;
    _docs[i] = _docs[i].copyWith(lastPage: page, pageCount: pageCount);
    await _save();
  }

  Future<void> remove(String id, {bool deleteNotes = false}) async {
    final doc = byId(id);
    _docs.removeWhere((d) => d.id == id);
    if (doc != null) await _deleteCopy(doc);
    await textIndex.remove(id);
    if (deleteNotes) await _deleteNotes(id);
    await _save();
  }

  Future<void> clearAll() async {
    _docs.clear();
    _notesCache.clear();
    await textIndex.clear();
    await _queued(() async {
      for (final dir in [docsDir, _notesDir]) {
        if (await dir.exists()) await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
    });
    await _save();
  }

  /// Total size and number of PDF copies kept by the app.
  Future<(int bytes, int files)> storageUsage() async {
    var bytes = 0;
    var files = 0;
    if (await docsDir.exists()) {
      await for (final e in docsDir.list()) {
        if (e is File) {
          files++;
          bytes += await e.length();
        }
      }
    }
    return (bytes, files);
  }

  // Notes

  Future<DocNotes> notes(String id) async {
    final cached = _notesCache[id];
    if (cached != null) return cached;
    final f = _notesFile(id);
    final notes = await f.exists() ? DocNotes.decode(await f.readAsString()) : DocNotes();
    _notesCache[id] = notes;
    return notes;
  }

  /// Cached notes without reading the disk, for list subtitles.
  DocNotes? cachedNotes(String id) => _notesCache[id];

  Future<void> saveNotes(String id, DocNotes notes) {
    _notesCache[id] = notes;
    return _queued(() async {
      final f = _notesFile(id);
      if (notes.isEmpty) {
        if (await f.exists()) await f.delete();
        return;
      }
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(notes.encode(), flush: true);
      await tmp.rename(f.path);
    });
  }

  /// Loads notes of every listed document, so the home screen can show counts.
  Future<void> preloadNotes() async {
    for (final d in _docs) {
      await notes(d.id);
    }
  }

  File _notesFile(String id) => File(p.join(_notesDir.path, '$id.json'));

  Future<void> _deleteNotes(String id) {
    _notesCache.remove(id);
    return _queued(() async {
      final f = _notesFile(id);
      if (await f.exists()) await f.delete();
    });
  }

  Future<void> _deleteCopy(RecentDoc doc) async {
    final f = File(doc.path);
    // Only ever delete files inside our own folder.
    if (p.isWithin(docsDir.path, f.path) && await f.exists()) await f.delete();
  }

  /// Removes copies that are no longer in the list (for example after a crash during import).
  Future<void> _deleteOrphanCopies() async {
    final keep = {for (final d in _docs) p.normalize(d.path)};
    await for (final e in docsDir.list()) {
      if (e is File && !keep.contains(p.normalize(e.path))) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _save() => _queued(() async {
    final tmp = File('${_listFile.path}.tmp');
    await tmp.writeAsString(jsonEncode([for (final d in _docs) d.toJson()]), flush: true);
    await tmp.rename(_listFile.path);
  });
}
