import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

/// Fonts for PDFs that name a font without carrying it inside the file.
///
/// PDFium's own stand-ins for Times, Arial and Courier have no ğ, Ğ, ş, Ş or İ and leave
/// those letters blank. The Liberation fonts have them, with the same letter widths.
class PdfFonts {
  static const _serif = 'LiberationSerif';
  static const _sans = 'LiberationSans';
  static const _mono = 'LiberationMono';

  /// The name PDFium asks for → the font file to use.
  /// PDFium turns Arial, Times New Roman and Courier New, in all styles, into the first twelve.
  /// For other fonts it asks for the family name only and thickens or slants the letters itself.
  static const Map<String, String> faces = {
    'Times-Roman': '$_serif-Regular',
    'Times-Bold': '$_serif-Bold',
    'Times-Italic': '$_serif-Italic',
    'Times-BoldItalic': '$_serif-BoldItalic',
    'Helvetica': '$_sans-Regular',
    'Helvetica-Bold': '$_sans-Bold',
    'Helvetica-Oblique': '$_sans-Italic',
    'Helvetica-BoldOblique': '$_sans-BoldItalic',
    'Courier': '$_mono-Regular',
    'Courier-Bold': '$_mono-Bold',
    'Courier-Oblique': '$_mono-Italic',
    'Courier-BoldOblique': '$_mono-BoldItalic',
    'ArialNarrow': '$_sans-Regular',
    'ArialUnicodeMS': '$_sans-Regular',
    'Calibri': '$_sans-Regular',
    'SegoeUI': '$_sans-Regular',
    'Tahoma': '$_sans-Regular',
    'TrebuchetMS': '$_sans-Regular',
    'Verdana': '$_sans-Regular',
    'BookAntiqua': '$_serif-Regular',
    'Cambria': '$_serif-Regular',
    'Garamond': '$_serif-Regular',
    'Georgia': '$_serif-Regular',
    'PalatinoLinotype': '$_serif-Regular',
    'Consolas': '$_mono-Regular',
    'LucidaConsole': '$_mono-Regular',
  };

  /// Copies the fonts into [dir] when needed and hands them to PDFium. Call before opening a PDF.
  /// A font that cannot be stored (for example when the device is full) is used from memory.
  /// If that fails too, PDFs still open, with PDFium's own fonts.
  static Future<void> register(Directory dir) async {
    final pdfium = PdfrxEntryFunctions.instance;
    try {
      await pdfium.init();
    } catch (e) {
      debugPrint('PdfFonts: $e');
      return;
    }
    for (final name in faces.values.toSet()) {
      final names = [
        for (final e in faces.entries)
          if (e.value == name) e.key,
      ];
      try {
        final file = await _copy(name, dir);
        for (final face in names) {
          await pdfium.addFontFile(face: face, filePath: file.path);
        }
      } catch (e) {
        debugPrint('PdfFonts: $name from memory: $e');
        try {
          final data = await _load(name);
          for (final face in names) {
            await pdfium.addFontData(face: face, data: data);
          }
        } catch (e) {
          debugPrint('PdfFonts: $name: $e');
        }
      }
    }
  }

  static Future<Uint8List> _load(String name) async {
    final data = await rootBundle.load('assets/fonts/$name.ttf');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<File> _copy(String name, Directory dir) async {
    final file = File(p.join(dir.path, '$name.ttf'));
    // Written under another name first, so a file that exists is always complete.
    if (await file.exists()) return file;
    final data = await _load(name);
    await dir.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(data, flush: true);
    return tmp.rename(file.path);
  }
}
