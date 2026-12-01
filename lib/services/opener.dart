import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../screens/viewer_screen.dart';
import '../strings.dart';
import 'library.dart';
import 'native_bridge.dart';
import 'settings_service.dart';

/// Opens PDFs from the picker, from "Open with"/"Share" and from the recent list.
class Opener {
  final GlobalKey<NavigatorState> navigatorKey;
  final SettingsService settings;
  final Library library;

  /// Notified when the recent list changes, so the home screen can rebuild.
  final ValueNotifier<int> changes = ValueNotifier(0);

  Opener({required this.navigatorKey, required this.settings, required this.library});

  bool _busy = false;

  Future<void> pick() async {
    if (_busy) return;
    final String? uri;
    try {
      uri = await NativeBridge.pickPdf();
    } catch (_) {
      _snack(S.openFailed);
      return;
    }
    if (uri == null) return;
    await openPending(NativeBridge.importUri(uri));
  }

  /// Waits for an import (with a progress dialog if it takes a while) and opens the result.
  Future<void> openPending(Future<ImportedPdf?> pending) async {
    if (_busy) {
      // Another import is running; still consume this one so the native side is not left waiting.
      unawaited(pending.catchError((_) => null));
      return;
    }
    _busy = true;
    var dialogShown = false;
    Timer? timer;
    void showProgress() {
      final ctx = navigatorKey.currentContext;
      if (ctx == null) return;
      dialogShown = true;
      showDialog<void>(
        context: ctx,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
                const SizedBox(width: 20),
                Text(S.opening),
              ],
            ),
          ),
        ),
      );
    }

    try {
      ImportedPdf? pdf;
      String? error;
      // Small files open at once; only show progress when the copy takes a moment.
      timer = Timer(const Duration(milliseconds: 250), showProgress);
      try {
        pdf = await pending;
      } on ImportError catch (e) {
        error = e.code == 'not_pdf' ? S.notPdf : S.openFailed;
      } catch (_) {
        error = S.openFailed;
      }
      timer.cancel();
      final nav = navigatorKey.currentState;
      if (dialogShown && nav != null) nav.pop();
      dialogShown = false;
      if (error != null) {
        _snack(error);
        return;
      }
      if (pdf == null) return;
      final doc = await library.touch(id: pdf.id, name: pdf.name, path: pdf.path, size: pdf.size);
      changes.value++;
      await _show(doc);
    } finally {
      timer?.cancel();
      _busy = false;
    }
  }

  /// Opens a document from the recent list, optionally on a given page (from a search result).
  Future<void> openRecent(RecentDoc doc, {int? page}) async {
    if (!await File(doc.path).exists()) {
      _snack(S.fileMissing);
      return;
    }
    final updated = await library.touch(id: doc.id, name: doc.name, path: doc.path, size: doc.size);
    changes.value++;
    await _show(updated, page: page);
  }

  Future<void> _show(RecentDoc doc, {int? page}) async {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    // Only one document at a time: go back to the list first.
    nav.popUntil((r) => r.isFirst);
    await nav.push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerScreen(doc: doc, settings: settings, library: library, startPage: page),
      ),
    );
    changes.value++;
  }

  void _snack(String text) {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(text)));
  }
}
