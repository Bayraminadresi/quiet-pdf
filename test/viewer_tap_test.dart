import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/viewer_harness.dart';

void main() {
  setUp(silencePlugins);

  testWidgets('scrolling down, a page opens and is reached with its top below the bar', (tester) async {
    final h = await ViewerHarness.open(tester, page: 4);
    expect(h.pageOnScreen(4).top, closeTo(40 + kToolbarHeight + 8, 1));
    // Bars hidden in the middle of a page: showing them again changes nothing either.
    await tester.dragFrom(const Offset(200, 500), const Offset(0, -150));
    await h.settle();
    final before = h.pageOnScreen(4).top;
    await h.tapAt(const Offset(200, 400));
    await h.tapAt(const Offset(200, 400));
    expect(h.pageOnScreen(4).top, closeTo(before, 0.5));
    await h.close();
  });

  testWidgets('the edge turns the page only when it is switched on', (tester) async {
    final h = await ViewerHarness.open(tester, prefs: {'paged': true, 'edge_tap': true}, page: 4);
    await h.tapAt(const Offset(380, 650));
    expect(h.controller.pageNumber, 5);
    await h.tapAt(const Offset(10, 650));
    expect(h.controller.pageNumber, 4);
    await h.close();
  });
}
