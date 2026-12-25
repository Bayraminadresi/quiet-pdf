import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiet_pdf/models/drawing.dart';
import 'package:quiet_pdf/models/notes.dart';
import 'package:quiet_pdf/services/settings_service.dart';
import 'package:quiet_pdf/widgets/drawing_layer.dart';

import 'support/viewer_harness.dart';

void main() {
  setUp(silencePlugins);

  Future<DocNotes> notes(ViewerHarness h) async => (await h.tester.runAsync(() => h.library.notes('a')))!;

  Future<ViewerHarness> start(WidgetTester tester, {Map<String, Object> prefs = const {}, int page = 2}) async {
    final h = await ViewerHarness.open(tester, prefs: {'draw_tip_shown': true, ...prefs}, page: page);
    await tester.tap(find.byIcon(Icons.draw_outlined));
    await h.settle();
    expect(find.byType(DrawingBar), findsOneWidget);
    return h;
  }

  Future<void> line(ViewerHarness h, Offset from, Offset to, {PointerDeviceKind kind = PointerDeviceKind.touch}) async {
    final g = await h.tester.startGesture(from, kind: kind);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 10)!);
      await h.tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await h.settle(3);
  }

  for (final (name, prefs) in [
    ('scrolling down', <String, Object>{}),
    ('page by page, right', <String, Object>{'paged': true, 'scroll_dir': 'right'}),
  ]) {
    testWidgets('one finger draws exactly where it touches and the page stays: $name', (tester) async {
      final h = await start(tester, prefs: prefs);
      final page = h.pageOnScreen(2);
      final from = page.topLeft + Offset(page.width * 0.2, page.height * 0.25);
      final to = page.topLeft + Offset(page.width * 0.7, page.height * 0.5);
      await line(h, from, to);
      expect(h.pageOnScreen(2).top, closeTo(page.top, 0.5));
      expect(h.pageOnScreen(2).left, closeTo(page.left, 0.5));

      final s = (await notes(h)).strokes.single;
      expect(s.page, 2);
      expect(s.points.first.dx, closeTo(595 * 0.2, 1));
      expect(s.points.first.dy, closeTo(842 * 0.25, 1));
      expect(s.points.last.dx, closeTo(595 * 0.7, 2));
      expect(s.points.last.dy, closeTo(842 * 0.5, 2));
      await h.close();
    });
  }

  testWidgets('undo, redo, eraser and delete page', (tester) async {
    final h = await start(tester);
    final page = h.pageOnScreen(2);
    Offset at(double x, double y) => page.topLeft + Offset(page.width * x, page.height * y);
    await line(h, at(0.2, 0.2), at(0.8, 0.2));
    await line(h, at(0.2, 0.4), at(0.8, 0.4));
    Future<int> count() async => (await notes(h)).strokes.length;
    expect(await count(), 2);

    Future<void> press(IconData icon) async {
      await tester.tap(find.byIcon(icon));
      await h.settle(3);
    }

    await press(Icons.undo);
    expect(await count(), 1);
    await press(Icons.redo);
    expect(await count(), 2);

    await press(Icons.auto_fix_normal);
    await line(h, at(0.5, 0.33), at(0.5, 0.47));
    final left = (await notes(h)).strokes.single;
    expect(left.points.first.dy, closeTo(842 * 0.2, 1), reason: 'only the line under the eraser goes');
    await press(Icons.undo);
    expect(await count(), 2);

    await press(Icons.delete_outline);
    expect(await count(), 0);
    await press(Icons.undo);
    expect(await count(), 2);
    await h.close();
  });

  testWidgets('two fingers move the page and leave no line', (tester) async {
    final h = await start(tester);
    final before = h.pageOnScreen(2);
    final a = await tester.startGesture(const Offset(120, 300), pointer: 11);
    await tester.pump(const Duration(milliseconds: 16));
    final b = await tester.startGesture(const Offset(260, 420), pointer: 12);
    for (var i = 1; i <= 20; i++) {
      await a.moveBy(const Offset(0, -6));
      await b.moveBy(const Offset(0.3, -6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await h.settle();
    expect(h.pageOnScreen(2).top, lessThan(before.top - 60));
    expect((await notes(h)).strokes, isEmpty);
    await h.close();
  });

  testWidgets('after a stylus is used, a resting hand does not draw', (tester) async {
    final h = await start(tester);
    final c = h.pageOnScreen(2).center;
    await line(h, c, c + const Offset(60, 20), kind: PointerDeviceKind.stylus);
    await line(h, c + const Offset(0, 80), c + const Offset(60, 90));
    expect((await notes(h)).strokes, hasLength(1));
    await h.close();
  });

  testWidgets('colors and widths are remembered, back leaves drawing', (tester) async {
    final h = await start(tester);
    await tester.tap(find.byIcon(Icons.border_color_outlined));
    await h.settle(2);
    await tester.tap(find.bySemanticsLabel('Color 3'));
    await tester.tap(find.byTooltip('Thick'));
    await h.settle(2);
    final again = SettingsService();
    await tester.runAsync(again.load);
    expect(again.drawColor(DrawTool.marker), SettingsService.markerColors[2]);
    expect(again.drawWidth(DrawTool.marker), SettingsService.markerWidths[2]);
    expect(again.drawColor(DrawTool.pen), SettingsService.penColors.first);
    await tester.binding.handlePopRoute();
    await h.settle(3);
    expect(find.byType(DrawingBar), findsNothing);
    expect(find.byIcon(Icons.draw_outlined), findsOneWidget);
    await h.close();
  });

  test('drawings survive saving, broken ones are skipped', () {
    final s = Stroke(
      id: 5,
      page: 3,
      tool: DrawTool.marker,
      argb: 0xFFFFEB3B,
      width: 14,
      points: const [Offset(1.23, 4.56), Offset(100, 200.04)],
    );
    final json = DocNotes(strokes: [s]).encode();
    final back = DocNotes.decode(json).strokes.single;
    expect((back.id, back.page, back.tool, back.argb, back.width), (5, 3, DrawTool.marker, 0xFFFFEB3B, 14.0));
    expect(back.points, const [Offset(1.2, 4.6), Offset(100, 200)]);
    final broken = DocNotes.decode('{"bookmarks":[2],"strokes":[{"id":1},7,{"id":1,"page":1,"color":1,"width":1,"points":[1]}]}');
    expect(broken.strokes, isEmpty);
    expect(broken.bookmarks, {2});
    expect(DocNotes.decode('{"highlights":[],"bookmarks":[1]}').strokes, isEmpty, reason: 'files from older versions');
  });

  test('a nearly level marker line becomes straight, a drawing does not', () {
    final level = [for (var x = 0.0; x <= 100; x += 10) Offset(x, 50 + (x % 20 == 0 ? 3 : -3))];
    expect(straightenMarker(level), hasLength(2));
    expect(straightenMarker(level).first.dy, straightenMarker(level).last.dy);
    final steep = [for (var x = 0.0; x <= 100; x += 10) Offset(x, x)];
    expect(straightenMarker(steep), same(steep));
  });
}
