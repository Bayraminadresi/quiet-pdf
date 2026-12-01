import 'package:material_ui/material_ui.dart';

import '../models/export.dart';
import '../models/notes.dart';
import '../strings.dart';
import 'library.dart';
import 'native_bridge.dart';

/// Changes and saves the highlights and bookmarks of one open document.
/// Shared by page view and reading mode.
class DocNotesController extends ChangeNotifier {
  final Library library;
  final String docId;
  final String title;
  DocNotes notes;

  DocNotesController({required this.library, required this.docId, required this.title, required this.notes});

  int _seq = 0;
  String _newId(int page) => '${DateTime.now().microsecondsSinceEpoch}-$page-${_seq++}';

  Future<void> _save() async {
    notifyListeners();
    await library.saveNotes(docId, notes);
  }

  /// Adds a highlight. Existing highlights that lie completely inside the new one are replaced.
  Future<Highlight?> addHighlight({required int page, required int start, required int end, required String text}) async {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (end <= start || clean.isEmpty) return null;
    notes.highlights.removeWhere((h) => h.page == page && h.start >= start && h.end <= end);
    final h = Highlight(id: _newId(page), page: page, start: start, end: end, text: clean, created: DateTime.now());
    notes.highlights.add(h);
    await _save();
    return h;
  }

  Future<void> replace(Highlight updated) async {
    final i = notes.highlights.indexWhere((h) => h.id == updated.id);
    if (i < 0) return;
    notes.highlights[i] = updated;
    await _save();
  }

  Future<void> delete(Highlight h) async {
    notes.highlights.removeWhere((x) => x.id == h.id);
    await _save();
  }

  Future<void> restore(Highlight h) async {
    if (notes.highlights.any((x) => x.id == h.id)) return;
    notes.highlights.add(h);
    await _save();
  }

  bool isBookmarked(int page) => notes.bookmarks.contains(page);

  Future<void> toggleBookmark(int page) async {
    if (!notes.bookmarks.remove(page)) notes.bookmarks.add(page);
    await _save();
  }

  Future<void> removeBookmark(int page) async {
    notes.bookmarks.remove(page);
    await _save();
  }

  /// Saves or shares highlights, notes and bookmarks as Markdown.
  Future<void> export(BuildContext context, {required bool share}) async {
    final messenger = ScaffoldMessenger.of(context);
    if (notes.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(S.exportEmpty)));
      return;
    }
    final md = notesToMarkdown(title, notes);
    if (share) {
      await NativeBridge.shareText(md, subject: title);
      return;
    }
    final ok = await NativeBridge.saveTextFile(exportFileName(title), md);
    if (ok == null) return;
    messenger.showSnackBar(SnackBar(content: Text(ok ? S.exportSaved : S.exportFailed)));
  }
}
