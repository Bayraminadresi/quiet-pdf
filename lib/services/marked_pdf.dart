import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart';

import '../models/drawing.dart';
import '../models/notes.dart';

/// Writes a copy of a PDF with the drawings and highlights on its pages,
/// so they are also there in other apps and on paper. The original file is not touched.
class MarkedPdf {
  static pdfium.PDFium? _lib;

  static Future<void> write(String source, DocNotes notes, String target, {String? password}) async {
    final doc = await PdfDocument.openFile(
      source,
      passwordProvider: password == null ? null : createSimplePasswordProvider(password),
      useProgressiveLoading: false,
    );
    try {
      final work = <int, _PageWork>{};
      for (final n in {...notes.drawnPages, for (final h in notes.highlights) h.page}) {
        if (n > doc.pages.length) continue;
        final page = doc.pages[n - 1];
        work[n] = _PageWork(page.size, await _highlights(page, notes.onPage(n)), notes.strokesOn(n).toList());
      }
      final lib = _lib ??= pdfium.getPdfium(modulePath: Pdfrx.pdfiumModulePath);
      await doc.useNativeDocumentHandle((handle) {
        final document = pdfium.FPDF_DOCUMENT.fromAddress(handle);
        for (final MapEntry(key: n, value: w) in work.entries) {
          _writePage(lib, document, n, w);
        }
      });
      // Adds the changes to the end of the file, so the rest stays as it was.
      await File(target).writeAsBytes(await doc.encodePdf(incremental: true), flush: true);
    } finally {
      await doc.dispose();
    }
  }

  static Future<List<(Rect, int)>> _highlights(PdfPage page, List<Highlight> highlights) async {
    if (highlights.isEmpty) return const [];
    final text = await page.loadStructuredText(ensureLoaded: true);
    return [
      for (final h in highlights)
        if (h.end <= text.fullText.length && text.fragments.isNotEmpty)
          for (final f in PdfPageTextRange(pageText: text, start: h.start, end: h.end).enumerateFragmentBoundingRects())
            (f.bounds.toRect(page: page).inflate(0.5), h.color.argb),
    ];
  }

  static void _writePage(pdfium.PDFium lib, pdfium.FPDF_DOCUMENT document, int number, _PageWork w) {
    final page = lib.FPDF_LoadPage(document, number - 1);
    if (page == nullptr) throw StateError('page $number');
    try {
      using((arena) {
        final x = arena<Double>();
        final y = arena<Double>();
        final multiply = 'Multiply'.toNativeUtf8(allocator: arena).cast<Char>();
        // From the page as shown (points, top left) to the page's own coordinates: PDFium knows
        // about rotation and cropping. It takes whole numbers, so use a much finer grid.
        const fine = 100;
        Offset own(Offset p) {
          lib.FPDF_DeviceToPage(
            page,
            0,
            0,
            (w.size.width * fine).round(),
            (w.size.height * fine).round(),
            0,
            (p.dx * fine).round(),
            (p.dy * fine).round(),
            x,
            y,
          );
          return Offset(x.value, y.value);
        }

        void add(pdfium.FPDF_PAGEOBJECT shape, int argb, double opacity, {double? line}) {
          final c = Color(argb);
          int part(double v) => (v * 255).round();
          final (r, g, b, a) = (part(c.r), part(c.g), part(c.b), part(opacity));
          if (line == null) {
            lib.FPDFPageObj_SetFillColor(shape, r, g, b, a);
            lib.FPDFPath_SetDrawMode(shape, 2, 0);
          } else {
            lib.FPDFPageObj_SetStrokeColor(shape, r, g, b, a);
            lib.FPDFPageObj_SetStrokeWidth(shape, line);
            lib.FPDFPageObj_SetLineCap(shape, 1);
            lib.FPDFPageObj_SetLineJoin(shape, 1);
            lib.FPDFPath_SetDrawMode(shape, 0, 1);
          }
          if (opacity < 1) lib.FPDFPageObj_SetBlendMode(shape, multiply);
          lib.FPDFPage_InsertObject(page, shape);
        }

        for (final (rect, argb) in w.highlights) {
          final r = Rect.fromPoints(own(rect.topLeft), own(rect.bottomRight));
          add(lib.FPDFPageObj_CreateNewRect(r.left, r.top, r.width, r.height), argb, 0.5);
        }
        for (final s in w.strokes) {
          late pdfium.FPDF_PAGEOBJECT shape;
          var at = Offset.zero;
          walkSmooth(
            s.points,
            move: (p) {
              at = own(p);
              shape = lib.FPDFPageObj_CreateNewPath(at.dx, at.dy);
            },
            line: (p) {
              at = own(p);
              lib.FPDFPath_LineTo(shape, at.dx, at.dy);
            },
            // PDF only has curves with two control points.
            curve: (control, end) {
              final c = own(control);
              final e = own(end);
              final c1 = at + (c - at) * (2 / 3);
              final c2 = e + (c - e) * (2 / 3);
              lib.FPDFPath_BezierTo(shape, c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
              at = e;
            },
          );
          add(shape, s.argb, s.tool == DrawTool.marker ? markerOpacity : 1, line: s.width);
        }
      });
      if (lib.FPDFPage_GenerateContent(page) == 0) throw StateError('page $number');
    } finally {
      lib.FPDF_ClosePage(page);
    }
  }
}

class _PageWork {
  final Size size;
  final List<(Rect, int)> highlights;
  final List<Stroke> strokes;
  const _PageWork(this.size, this.highlights, this.strokes);
}
