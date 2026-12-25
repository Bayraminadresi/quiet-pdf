import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/viewer_harness.dart';

void main() {
  setUp(silencePlugins);

  Future<void> doubleTap(ViewerHarness h, Offset at) async {
    await h.tester.tapAt(at);
    await h.tester.pump(const Duration(milliseconds: 80));
    await h.tester.tapAt(at);
    await h.settle();
  }

  for (final (name, prefs) in [
    ('scrolling down', <String, Object>{}),
    ('scrolling right', <String, Object>{'scroll_dir': 'right'}),
    ('page by page, down', <String, Object>{'paged': true}),
    ('page by page, right', <String, Object>{'paged': true, 'scroll_dir': 'right', 'edge_tap': true}),
  ]) {
    for (final (device, screen, ratio) in [
      ('phone', const Size(1080, 2400), 2.75),
      ('tablet', const Size(2456, 1600), 2.0),
    ]) {
      testWidgets('double tap zooms where it touches and back again: $name, $device', (tester) async {
        final h = await ViewerHarness.open(tester, prefs: prefs, page: 4, screen: screen, ratio: ratio);
        final view = tester.getRect(find.byType(Scaffold).first);
        final before = h.pageOnScreen(4);
        // A place in the page that is on the screen whatever the layout.
        final shown = before.intersect(view);
        final at = shown.center + Offset(shown.width * 0.05, shown.height * 0.05);
        Offset place(Rect r) => Offset((at.dx - r.left) / r.width, (at.dy - r.top) / r.height);

        await doubleTap(h, at);
        final big = h.pageOnScreen(4);
        expect(big.width / before.width, closeTo(2.2, 0.01));
        expect(h.barsShown, isTrue, reason: 'the bars stay as they were');
        // Sideways the page may have to move to stay on the screen; the place is still close to the finger.
        expect((place(big).dy - place(before).dy).abs() * big.height, lessThan(view.height * 0.1));
        expect((place(big).dx - place(before).dx).abs() * big.width, lessThan(view.width * 0.1));

        await doubleTap(h, at);
        final after = h.pageOnScreen(4);
        expect(after.width, closeTo(before.width, 0.5));
        expect(after.left, closeTo(before.left, 1));
        expect(after.top, closeTo(before.top, view.height * 0.1));
        expect(h.controller.pageNumber, 4);

        // Zoomed in near a corner, the page still covers the screen as far as it can.
        final corner = shown.topLeft + Offset(shown.width * 0.1, shown.height * 0.3);
        await doubleTap(h, corner);
        final c = h.pageOnScreen(4);
        expect(c.width / before.width, closeTo(2.2, 0.01));
        if (c.width > view.width) {
          expect(c.left, lessThanOrEqualTo(20));
          expect(c.right, greaterThanOrEqualTo(view.width - 20));
        }
        // A single tap while zoomed in only shows or hides the bars.
        await h.tapAt(view.center);
        expect(h.pageOnScreen(4).left, closeTo(c.left, 0.5));
        expect(h.pageOnScreen(4).top, closeTo(c.top, 0.5));
        expect(h.barsShown, isFalse);
        await h.close();
      });
    }
  }

  testWidgets('while drawing, a double tap does not zoom', (tester) async {
    final h = await ViewerHarness.open(tester, prefs: {'draw_tip_shown': true}, page: 2);
    await tester.tap(find.byIcon(Icons.draw_outlined));
    await h.settle();
    final before = h.pageOnScreen(2);
    await doubleTap(h, before.center);
    expect(h.pageOnScreen(2).width, closeTo(before.width, 0.5));
    await h.close();
  });

  testWidgets('going to another page while zoomed in shows that page whole', (tester) async {
    final h = await ViewerHarness.open(
      tester,
      prefs: {'paged': true, 'scroll_dir': 'right', 'edge_tap': true},
      page: 4,
      screen: const Size(2456, 1600),
      ratio: 2,
    );
    final before = h.pageOnScreen(4);
    await doubleTap(h, before.center);
    await h.tapAt(const Offset(1220, 200)); // clear of the page number handle
    expect(h.controller.pageNumber, 5);
    expect(h.pageOnScreen(5).width, closeTo(before.width, 0.5));
    expect(h.pageOnScreen(5).left, closeTo(before.left, 1));
    await h.close();
  });
}
