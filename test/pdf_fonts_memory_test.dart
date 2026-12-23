import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:quiet_pdf/services/pdf_fonts.dart';

/// A page with ğ Ğ ş Ş İ ı, 100 points apart, in a font that is named but not embedded.
Uint8List _pdf(String font) {
  final widths = List.filled(224, 500).join(' ');
  final text = [
    for (final (i, code) in ['360', '320', '376', '336', '335', '375'].indexed)
      'BT /F1 60 Tf ${i * 100 + 20} 30 Td (\\$code) Tj ET',
  ].join('\n');
  final objects = [
    '<</Type/Catalog/Pages 2 0 R>>',
    '<</Type/Pages/Kids[3 0 R]/Count 1>>',
    '<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 100]/Resources<</Font<</F1 4 0 R>>>>/Contents 6 0 R>>',
    '<</Type/Font/Subtype/TrueType/BaseFont/$font/FirstChar 32/LastChar 255/Widths[$widths]/FontDescriptor 5 0 R'
        '/Encoding<</Type/Encoding/Differences[208/Gbreve 221/Idotaccent/Scedilla 240/gbreve 253/dotlessi/scedilla]>>>>',
    '<</Type/FontDescriptor/FontName/$font/Flags 32/FontBBox[-500 -300 1500 1000]/ItalicAngle 0/Ascent 900'
        '/Descent -200/CapHeight 700/StemV 80>>',
    '<</Length ${text.length}>>stream\n$text\nendstream',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final (i, o) in objects.indexed) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n$o\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    out.write('${'$o'.padLeft(10, '0')} 00000 n \n');
  }
  out.write('trailer<</Size ${objects.length + 1}/Root 1 0 R>>\nstartxref\n$xref\n%%EOF');
  return Uint8List.fromList(out.toString().codeUnits);
}

/// Which of the six letters left any ink on the page.
Future<List<bool>> _drawn(String font) async {
  final doc = await PdfDocument.openData(_pdf(font), sourceName: font);
  final img = (await doc.pages.first.render(fullWidth: 600, fullHeight: 100, backgroundColor: 0xffffffff))!;
  final found = List.filled(6, false);
  for (var y = 0; y < img.height; y++) {
    for (var x = 0; x < img.width; x++) {
      if (img.pixels[(y * img.width + x) * 4] < 128) found[x ~/ 100] = true;
    }
  }
  img.dispose();
  await doc.dispose();
  return found;
}

void main() {
  testWidgets('Turkish letters are drawn when the fonts cannot be stored', (tester) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('quiet_pdf_fonts');
      await pdfrxInitialize(tmpPath: dir.path);
      // Without the fonts, the letters are blank. If this fails, PDFium has learned them.
      expect(await _drawn('TimesNewRomanPSMT'), [false, false, false, false, false, true]);

      // A file where the folder should be: nothing can be written there.
      final blocked = await File('${dir.path}/fonts').writeAsString('x');
      await PdfFonts.register(Directory(blocked.path));
      for (final font in [
        'TimesNewRomanPSMT',
        'TimesNewRomanPS-BoldMT',
        'ArialMT',
        'Arial-BoldItalicMT',
        'CourierNewPSMT',
        'Verdana',
        'Calibri-Bold',
      ]) {
        expect(await _drawn(font), everyElement(isTrue), reason: font);
      }
    });
  });
}
