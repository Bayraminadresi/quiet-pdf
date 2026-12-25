import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:quiet_pdf/screens/viewer_screen.dart';
import 'package:quiet_pdf/services/library.dart';
import 'package:quiet_pdf/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A PDF with [pages] A4 pages; [rotate] and [content] (before the text) are written into every page.
/// With [link] the first page has a link in its middle to the middle of page 5.
Uint8List testPdf({int pages = 8, int rotate = 0, String content = '', bool link = false}) {
  final kids = [for (var i = 0; i < pages; i++) '${4 + i * 2} 0 R'].join(' ');
  final objects = <String>[
    '<</Type/Catalog/Pages 2 0 R>>',
    '<</Type/Pages/Kids[$kids]/Count $pages>>',
    '<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>',
  ];
  for (var i = 0; i < pages; i++) {
    final text = content + [
      'BT /F1 24 Tf 60 760 Td (Page ${i + 1} title) Tj ET',
      for (var l = 0; l < 30; l++) 'BT /F1 12 Tf 60 ${720 - l * 20} Td (Line ${l + 1} of the page with some words) Tj ET',
    ].join('\n');
    objects
      ..add(
        '<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Rotate $rotate'
        '${link && i == 0 ? '/Annots[<</Type/Annot/Subtype/Link/Rect[60 400 300 440]/Dest[12 0 R/XYZ 0 421 0]>>]' : ''}'
        '/Resources<</Font<</F1 3 0 R>>>>/Contents ${5 + i * 2} 0 R>>',
      )
      ..add('<</Length ${text.length}>>stream\n$text\nendstream');
  }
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

/// The real viewer screen with a real PDF, on a phone sized screen.
class ViewerHarness {
  final WidgetTester tester;
  final Library library;
  final SettingsService settings;
  final RecentDoc doc;
  ViewerHarness._(this.tester, this.library, this.settings, this.doc);

  static Future<ViewerHarness> open(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    int page = 1,
    Size screen = const Size(1080, 2400),
    double ratio = 2.75,
    int rotate = 0,
    bool link = false,
  }) async {
    tester.view
      ..physicalSize = screen
      ..devicePixelRatio = ratio
      ..padding = FakeViewPadding(top: 40 * ratio, bottom: 24 * ratio)
      ..viewPadding = FakeViewPadding(top: 40 * ratio, bottom: 24 * ratio);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(prefs);
    final h = (await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('quiet_pdf_viewer');
      await pdfrxInitialize(tmpPath: root.path);
      final settings = SettingsService();
      await settings.load();
      final library = Library();
      await library.load(root: root);
      final file = File(p.join(library.docsDir.path, 'a.pdf'));
      await file.writeAsBytes(testPdf(rotate: rotate, link: link));
      await library.touch(id: 'a', name: 'Test.pdf', path: file.path, size: 1);
      await library.updateProgress('a', page: page, pageCount: 8);
      return ViewerHarness._(tester, library, settings, library.byId('a')!);
    }))!;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ViewerScreen(doc: h.doc, settings: h.settings, library: h.library),
      ),
    );
    await h.settle();
    expect(h.controller.isReady, isTrue);
    return h;
  }

  PdfViewerController get controller => tester.widget<PdfViewer>(find.byType(PdfViewer)).controller!;

  /// Lets PDFium work in real time and the screen catch up.
  Future<void> settle([int rounds = 12]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  /// Where a page is on the screen, in logical pixels.
  Rect pageOnScreen(int page) {
    final m = controller.value;
    final z = controller.currentZoom;
    final r = controller.layout.pageLayouts[page - 1];
    final origin = tester.getTopLeft(find.byType(PdfViewer));
    return Rect.fromLTWH(m.entry(0, 3) + r.left * z, m.entry(1, 3) + r.top * z, r.width * z, r.height * z).shift(origin);
  }

  Future<void> tapAt(Offset at) async {
    await tester.tapAt(at);
    await settle();
  }

  bool get barsShown => find.byType(AppBar).evaluate().isNotEmpty;

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await settle(4);
  }
}

void silencePlugins() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('quiet_pdf/native'),
    (call) async => null,
  );
}
