import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/viewer_harness.dart';

/// The places where the page is meant to move.
void main() {
  setUp(silencePlugins);

  testWidgets('a link goes to its place and "Go back" returns exactly', (tester) async {
    final h = await ViewerHarness.open(tester, link: true);
    final before = h.pageOnScreen(1);
    await h.tapAt(before.topLeft + Offset(before.width * 180 / 595, before.height * 422 / 842));
    final five = h.pageOnScreen(5);
    // The middle of page 5 is just below the top bar.
    expect(five.top + five.height / 2, closeTo(40 + kToolbarHeight + 8, 2));
    await tester.tap(find.byType(SnackBarAction));
    await h.settle();
    expect(h.pageOnScreen(1).top, closeTo(before.top, 0.5));
    await h.close();
  });

  for (final (name, prefs) in [
    ('scrolling down', <String, Object>{}),
    ('page by page, right', <String, Object>{'paged': true, 'scroll_dir': 'right'}),
  ]) {
    testWidgets('a search match is shown between the search bar and the keyboard: $name', (tester) async {
      final h = await ViewerHarness.open(tester, prefs: prefs);
      await tester.tap(find.byIcon(Icons.search));
      await h.settle(3);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2.75);
      await h.settle(3);
      await tester.enterText(find.byType(TextField), 'Page 6 title');
      await h.settle(25);
      final page = h.pageOnScreen(6);
      final match = page.top + page.height * (842 - 765) / 842;
      expect(match, greaterThan(40 + kToolbarHeight));
      expect(match, lessThan(2400 / 2.75 - 300));
      expect(page.left, lessThan(200));
      expect(page.right, greaterThan(100));
      await h.close();
    });
  }
}
