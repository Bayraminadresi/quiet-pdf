import 'package:flutter/services.dart';

/// A PDF copied into app storage by the native side.
class ImportedPdf {
  final String id;
  final String name;
  final String path;
  final int size;
  const ImportedPdf({required this.id, required this.name, required this.path, required this.size});

  static ImportedPdf? fromMap(Object? m) {
    if (m is! Map) return null;
    final id = m['id'];
    final path = m['path'];
    if (id is! String || path is! String) return null;
    return ImportedPdf(
      id: id,
      name: m['name'] is String ? m['name'] as String : 'document.pdf',
      path: path,
      size: m['size'] is int ? m['size'] as int : 0,
    );
  }
}

/// Error codes from MainActivity.kt.
class ImportError implements Exception {
  final String code;
  const ImportError(this.code);
}

/// Calls into MainActivity.kt. Everything runs on the device.
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('quiet_pdf/native');

  /// Called when a PDF arrives while the app is running ("Open with" / "Share").
  /// [onIncoming] gets a future that completes when the copy is done.
  static void listen(void Function(Future<ImportedPdf?> pending) onIncoming) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingPdf') {
        onIncoming(importIncoming());
      }
      return null;
    });
  }

  /// Copies the PDF that opened the app (if any) and returns it.
  static Future<ImportedPdf?> importIncoming() async {
    try {
      return ImportedPdf.fromMap(await _channel.invokeMethod<Object?>('importIncoming', {'dir': _docsDir}));
    } on PlatformException catch (e) {
      throw ImportError(e.code);
    } on MissingPluginException {
      return null;
    }
  }

  /// Shows Android's file picker for PDFs. Returns the chosen content URI, or null when cancelled.
  static Future<String?> pickPdf() => _channel.invokeMethod<String>('pickPdf');

  /// Copies a content URI from [pickPdf] into app storage.
  static Future<ImportedPdf?> importUri(String uri) async {
    try {
      return ImportedPdf.fromMap(await _channel.invokeMethod<Object?>('importUri', {'uri': uri, 'dir': _docsDir}));
    } on PlatformException catch (e) {
      throw ImportError(e.code);
    }
  }

  static String _docsDir = '';

  /// Folder for copies; set once at start.
  static set docsDir(String value) => _docsDir = value;

  /// Asks where to save and writes [text]. Returns true when saved, false when writing failed,
  /// and null when the user cancelled.
  static Future<bool?> saveTextFile(String name, String text, {String mime = 'text/markdown'}) =>
      _channel.invokeMethod<bool>('saveTextFile', {'name': name, 'text': text, 'mime': mime});

  /// Asks where to save and copies the PDF at [path] there. Same results as [saveTextFile].
  static Future<bool?> savePdf(String path, String name) =>
      _channel.invokeMethod<bool>('savePdf', {'path': path, 'name': name});

  static Future<void> shareText(String text, {String subject = ''}) =>
      _channel.invokeMethod<void>('shareText', {'text': text, 'subject': subject});

  /// Keeps the screen from turning off while a document is open.
  static Future<void> setKeepScreenOn(bool on) async {
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'on': on});
    } catch (_) {}
  }

  /// Opens Android's print screen for a PDF file. Returns false if it could not start.
  static Future<bool> printPdf(String path, String name) async =>
      await _channel.invokeMethod<bool>('printPdf', {'path': path, 'name': name}) ?? false;

  /// Path of the installed APK, for "Share the app".
  static Future<String?> apkPath() => _channel.invokeMethod<String>('apkPath');

  static Future<bool> openUrl(String url) async =>
      await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
}
