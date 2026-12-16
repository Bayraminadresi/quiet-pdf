import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/export.dart';
import '../strings.dart';
import 'library.dart';
import 'native_bridge.dart';

/// Getting a PDF out of the app again: saving it to a folder the user picks, or sharing it.
class PdfActions {
  /// Asks where to save the PDF (Downloads, a folder, Drive…) and copies it there unchanged.
  static Future<void> save(BuildContext context, RecentDoc doc) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await File(doc.path).exists()) {
      _snack(messenger, S.fileMissing);
      return;
    }
    bool? ok;
    try {
      ok = await NativeBridge.savePdf(doc.path, pdfFileName(doc.name));
    } catch (_) {
      ok = false;
    }
    if (ok == null) return; // cancelled
    _snack(messenger, ok ? S.exportSaved : S.exportFailed);
  }

  /// Opens Android's share sheet with the PDF under its own name.
  static Future<void> share(BuildContext context, RecentDoc doc) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await File(doc.path).exists()) {
      _snack(messenger, S.fileMissing);
      return;
    }
    try {
      // The app's copy is named by its hash; other apps should see the real file name.
      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'share_pdf'));
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final file = await File(doc.path).copy(p.join(dir.path, pdfFileName(doc.name)));
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/pdf')]));
    } catch (_) {
      _snack(messenger, S.shareFailed);
    }
  }

  static void _snack(ScaffoldMessengerState messenger, String text) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
