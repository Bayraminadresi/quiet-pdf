import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

/// Plain text of every page of each listed PDF, extracted once and kept in app storage,
/// so the home screen can search inside all files quickly.
class TextIndex {
  final Directory dir;
  final Map<String, List<String>> _memory = {};
  final Map<String, Future<List<String>?>> _building = {};

  TextIndex(this.dir);

  File _file(String id) => File(p.join(dir.path, '$id.json'));

  /// Page texts of a document, from memory, from disk, or extracted now from [path].
  /// Returns null when the PDF cannot be read (for example password protected).
  Future<List<String>?> pages(String id, String path) async {
    final m = _memory[id];
    if (m != null) return m;
    final f = _file(id);
    if (await f.exists()) {
      try {
        final j = jsonDecode(await f.readAsString());
        if (j is Map && j['pages'] is List) {
          final list = [for (final s in j['pages'] as List) s is String ? s : ''];
          _memory[id] = list;
          return list;
        }
      } catch (_) {}
    }
    return _building.putIfAbsent(id, () async {
      try {
        final doc = await PdfDocument.openFile(path);
        try {
          return await fromDocument(id, doc);
        } finally {
          await doc.dispose();
        }
      } catch (_) {
        return null;
      } finally {
        _building.remove(id);
      }
    });
  }

  bool has(String id) => _memory.containsKey(id) || _file(id).existsSync();

  /// Extracts and stores the text of an already open document.
  Future<List<String>> fromDocument(String id, PdfDocument doc) async {
    final out = <String>[];
    for (final page in doc.pages) {
      try {
        out.add(await page.loadSearchText(ensureLoaded: true) ?? '');
      } catch (_) {
        out.add('');
      }
    }
    _memory[id] = out;
    try {
      await dir.create(recursive: true);
      final f = _file(id);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode({'v': 1, 'pages': out}), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
    return out;
  }

  Future<void> remove(String id) async {
    _memory.remove(id);
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }

  Future<void> clear() async {
    _memory.clear();
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
  }

  /// Deletes stored texts of documents that are no longer listed.
  Future<void> keepOnly(Set<String> ids) async {
    _memory.removeWhere((k, _) => !ids.contains(k));
    if (!await dir.exists()) return;
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final name = p.basenameWithoutExtension(e.path);
      if (!ids.contains(name)) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  }
}
