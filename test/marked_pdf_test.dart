import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:quiet_pdf/models/drawing.dart';
import 'package:quiet_pdf/models/notes.dart';
import 'package:quiet_pdf/services/marked_pdf.dart';

import 'support/viewer_harness.dart';

/// Color of a page at a point given as a part of its width and height, as it is shown.
Future<Color> _at(String path, int page, double x, double y, {String? password}) async {
  final doc = await PdfDocument.openFile(
    path,
    passwordProvider: password == null ? null : createSimplePasswordProvider(password),
  );
  final pg = doc.pages[page - 1];
  final img = (await pg.render(fullWidth: pg.width, fullHeight: pg.height, backgroundColor: 0xffffffff))!;
  final i = ((y * img.height).floor() * img.width + (x * img.width).floor()) * 4;
  final c = Color.fromARGB(255, img.pixels[i + 2], img.pixels[i + 1], img.pixels[i]);
  img.dispose();
  await doc.dispose();
  return c;
}

void main() {
  // The last one leaves its own scaling on for whatever follows it, as some PDF makers do.
  for (final (rotate, content) in [(0, ''), (90, ''), (180, ''), (270, ''), (0, '0.5 0 0 0.5 100 200 cm\n')]) {
    testWidgets('drawings and highlights are in the copy at the same place: turned $rotate, "$content"', (tester) async {
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('quiet_pdf_marked');
        await pdfrxInitialize(tmpPath: dir.path);
        final source = p.join(dir.path, 'a.pdf');
        final target = p.join(dir.path, 'b.pdf');
        await File(source).writeAsBytes(testPdf(pages: 3, rotate: rotate, content: content));
        final before = await File(source).readAsBytes();
        final doc = await PdfDocument.openFile(source);
        final size = Size(doc.pages[1].width, doc.pages[1].height);
        final text = await doc.pages[2].loadStructuredText();
        final box = PdfPageTextRange(pageText: text, start: 0, end: 4).bounds.toRect(page: doc.pages[2]);
        final full = Size(doc.pages[2].width, doc.pages[2].height);
        await doc.dispose();

        Stroke line(int id, DrawTool tool, int argb, double y) => Stroke(
          id: id,
          page: 2,
          tool: tool,
          argb: argb,
          width: 14,
          points: [Offset(size.width * 0.05, size.height * y), Offset(size.width * 0.3, size.height * y)],
        );
        await MarkedPdf.write(
          source,
          DocNotes(
            strokes: [line(1, DrawTool.pen, 0xFFE53935, 0.05), line(2, DrawTool.marker, 0xFF40C4FF, 0.96)],
            highlights: [
              Highlight(id: 'h', page: 3, start: 0, end: 4, text: 'Page', color: HighlightColor.green, created: DateTime(2026)),
            ],
          ),
          target,
        );

        final red = await _at(target, 2, 0.2, 0.05);
        expect(red.r * 255, closeTo(0xE5, 3));
        expect(red.g * 255, closeTo(0x39, 3));
        final blue = await _at(target, 2, 0.2, 0.96);
        expect(blue.b, closeTo(1, 0.02));
        expect(blue.r, closeTo(1 - 0.4 * (1 - 0x40 / 255), 0.03), reason: 'the marker is see-through');
        expect(await _at(target, 1, 0.2, 0.05), const Color(0xFFFFFFFF), reason: 'other pages stay clean');
        final spots = [
          for (var i = 1; i < 10; i++)
            await _at(
              target,
              3,
              (box.left + box.width * i / 10) / full.width,
              (box.top + box.height * (i % 3 + 1) / 4) / full.height,
            ),
        ];
        expect(spots, contains(predicate<Color>((c) => c.g > c.r + 0.1, 'green')));
        expect(await File(source).readAsBytes(), before, reason: 'the original is not touched');

        // The text can still be selected and searched in the copy.
        final copy = await PdfDocument.openFile(target);
        expect(copy.pages, hasLength(3));
        expect((await copy.pages[1].loadStructuredText()).fullText, contains('Page 2 title'));
        await copy.dispose();
      });
    });
  }

  testWidgets('a password protected PDF gets its drawings and stays protected', (tester) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('quiet_pdf_marked');
      await pdfrxInitialize(tmpPath: dir.path);
      final target = p.join(dir.path, 'b.pdf');
      final notes = DocNotes(
        strokes: [
          Stroke(id: 1, page: 2, tool: DrawTool.pen, argb: 0xFFE53935, width: 14, points: const [Offset(100, 400), Offset(400, 400)]),
        ],
      );
      await MarkedPdf.write('test/fixtures/locked.pdf', notes, target, password: 'test');
      await expectLater(PdfDocument.openFile(target), throwsA(anything));
      expect((await _at(target, 2, 250 / 595, 400 / 842, password: 'test')).r * 255, closeTo(0xE5, 3));
    });
  });
}
