import 'package:material_ui/material_ui.dart';

import '../models/drawing.dart';
import '../models/export.dart';
import '../models/notes.dart';
import '../strings.dart';
import 'library.dart';
import 'native_bridge.dart';

/// Changes and saves the highlights, drawings and bookmarks of one open document.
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

  // Drawings. Every step is a set of added and removed lines, so it can be taken back.

  final List<({List<Stroke> added, List<Stroke> removed})> _done = [];
  final List<({List<Stroke> added, List<Stroke> removed})> _undone = [];
  final List<Stroke> _erasing = [];

  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  Future<void> _step(List<Stroke> added, List<Stroke> removed) {
    _done.add((added: added, removed: removed));
    _undone.clear();
    return _apply(added, removed);
  }

  Future<void> _apply(List<Stroke> added, List<Stroke> removed) {
    final gone = {for (final s in removed) s.id};
    notes.strokes
      ..removeWhere((s) => gone.contains(s.id))
      ..addAll(added)
      ..sort((a, b) => a.id.compareTo(b.id));
    return _save();
  }

  Future<void> addStroke({
    required int page,
    required DrawTool tool,
    required int argb,
    required double width,
    required List<Offset> points,
  }) async {
    if (points.isEmpty) return;
    final now = DateTime.now().microsecondsSinceEpoch;
    final last = notes.strokes.isEmpty ? 0 : notes.strokes.last.id;
    final s = Stroke(
      id: now > last ? now : last + 1,
      page: page,
      tool: tool,
      argb: argb,
      width: width,
      points: tool == DrawTool.marker ? straightenMarker(points) : points,
    );
    await _step([s], []);
  }

  /// Removes the lines under the eraser. They count as one step until [endErase].
  void eraseAt(int page, Offset at, double radius) {
    final hit = [
      for (final s in notes.strokesOn(page))
        if (s.touches(at, radius)) s,
    ];
    if (hit.isEmpty) return;
    _erasing.addAll(hit);
    notes.strokes.removeWhere(hit.contains);
    notifyListeners();
  }

  Future<void> endErase() async {
    if (_erasing.isEmpty) return;
    final removed = [..._erasing];
    _erasing.clear();
    await _step([], removed);
  }

  Future<void> clearDrawings(int page) async {
    final all = notes.strokesOn(page).toList();
    if (all.isNotEmpty) await _step([], all);
  }

  Future<void> undoDrawing() async {
    if (_done.isEmpty) return;
    final step = _done.removeLast();
    _undone.add(step);
    await _apply(step.removed, step.added);
  }

  Future<void> redoDrawing() async {
    if (_undone.isEmpty) return;
    final step = _undone.removeLast();
    _done.add(step);
    await _apply(step.added, step.removed);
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
    if (notes.highlights.isEmpty && notes.bookmarks.isEmpty) {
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
