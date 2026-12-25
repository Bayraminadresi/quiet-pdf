import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/export.dart';
import '../strings.dart';
import 'library.dart';
import 'marked_pdf.dart';
import 'native_bridge.dart';

/// Getting a PDF out of the app again: saving it to a folder the user picks, sharing or printing it.
/// When there are drawings or highlights, the user chooses between a copy with them and the original.
class PdfActions {
  /// Asks where to save the PDF (Downloads, a folder, Drive…) and copies it there.
  static Future<void> save(BuildContext context, Library library, RecentDoc doc, {String? password}) async {
    final messenger = ScaffoldMessenger.of(context);
    final path = await _file(context, library, doc, password);
    if (path == null) return;
    bool? ok;
    try {
      ok = await NativeBridge.savePdf(path, pdfFileName(doc.name));
    } catch (_) {
      ok = false;
    }
    if (ok == null) return; // cancelled
    _snack(messenger, ok ? S.exportSaved : S.exportFailed);
  }

  /// Opens Android's share sheet with the PDF under its own name.
  static Future<void> share(BuildContext context, Library library, RecentDoc doc, {String? password}) async {
    final messenger = ScaffoldMessenger.of(context);
    final path = await _file(context, library, doc, password);
    if (path == null) return;
    try {
      // The app's copy is named by its hash; other apps should see the real file name.
      final dir = await _emptyDir('share_pdf');
      final file = await File(path).copy(p.join(dir.path, pdfFileName(doc.name)));
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/pdf')]));
    } catch (_) {
      _snack(messenger, S.shareFailed);
    }
  }

  static Future<void> print(BuildContext context, Library library, RecentDoc doc, {String? password}) async {
    final messenger = ScaffoldMessenger.of(context);
    final path = await _file(context, library, doc, password);
    if (path == null) return;
    if (!await NativeBridge.printPdf(path, doc.title)) _snack(messenger, S.printFailed);
  }

  /// The file to hand out, or null when it is gone, could not be made or the user went back.
  static Future<String?> _file(BuildContext context, Library library, RecentDoc doc, String? password) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await File(doc.path).exists()) {
      _snack(messenger, S.fileMissing);
      return null;
    }
    final notes = await library.notes(doc.id);
    if (!notes.hasMarkings) return doc.path;
    if (!context.mounted) return null;
    final marked = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.draw_outlined),
              title: Text(S.withMarkings),
              subtitle: Text(S.withMarkingsSub),
              onTap: () => Navigator.pop(c, true),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(S.withoutMarkings),
              subtitle: Text(S.withoutMarkingsSub),
              onTap: () => Navigator.pop(c, false),
            ),
          ],
        ),
      ),
    );
    if (marked == null) return null;
    if (!marked) return doc.path;
    try {
      final target = p.join((await _emptyDir('marked_pdf')).path, 'marked.pdf');
      await MarkedPdf.write(doc.path, notes, target, password: password);
      return target;
    } catch (_) {
      _snack(messenger, S.markingsFailed);
      return null;
    }
  }

  static Future<Directory> _emptyDir(String name) async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, name));
    if (await dir.exists()) await dir.delete(recursive: true);
    return dir.create(recursive: true);
  }

  static void _snack(ScaffoldMessengerState messenger, String text) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
