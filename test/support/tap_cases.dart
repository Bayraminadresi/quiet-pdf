import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'viewer_harness.dart';

/// Taps in several places and checks that the page stays exactly where it was.
void tapCases(Map<String, Map<String, Object>> layouts) {
  setUp(silencePlugins);
  const phone = Size(1080, 2400);
  const tablet = Size(2456, 1600);

  for (final MapEntry(key: name, value: prefs) in layouts.entries) {
    for (final (device, screen, ratio) in [('phone', phone, 2.75), ('tablet', tablet, 2.0)]) {
      for (final page in [1, 4, 8]) {
        testWidgets('a tap does not move the page: $name, $device, page $page', (tester) async {
          final h = await ViewerHarness.open(tester, prefs: prefs, page: page, screen: screen, ratio: ratio);
          final size = screen / ratio;
          for (final at in [
            size.center(Offset.zero),
            Offset(size.width * 0.05, size.height * 0.5),
            Offset(size.width * 0.95, size.height * 0.4),
            Offset(size.width * 0.5, size.height * 0.7),
          ]) {
            expect(h.controller.pageNumber, page, reason: 'opens on the page that was read last');
            final before = h.pageOnScreen(page);
            final bars = h.barsShown;
            await h.tapAt(at);
            expect(h.barsShown, !bars, reason: 'the tap shows or hides the bars');
            final after = h.pageOnScreen(page);
            expect(after.top, closeTo(before.top, 0.5), reason: 'top, tapped at $at');
            expect(after.left, closeTo(before.left, 0.5), reason: 'left, tapped at $at');
            expect(after.width, closeTo(before.width, 0.5), reason: 'zoom, tapped at $at');
          }
          await h.close();
        });
      }
    }
  }
}
