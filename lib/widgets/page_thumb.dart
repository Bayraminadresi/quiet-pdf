import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

/// The page number on the right that can be dragged through the document.
///
/// Stays between the bars, which lie over the pages.
class PageThumb extends StatefulWidget {
  static const Size size = Size(44, 28);

  final PdfViewerController controller;

  /// How far the pages can move below the top bar and above the bottom bar, in pixels.
  final EdgeInsets margins;
  final EdgeInsets track;
  final Widget child;

  const PageThumb({super.key, required this.controller, required this.margins, required this.track, required this.child});

  @override
  State<PageThumb> createState() => _PageThumbState();
}

class _PageThumbState extends State<PageThumb> {
  double _grab = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (!c.isReady) return const SizedBox();
    final highest = widget.margins.top;
    final lowest = c.viewSize.height - widget.margins.bottom - c.documentSize.height * c.currentZoom;
    if (lowest >= highest) return const SizedBox();
    final start = widget.track.top + 4;
    final length = math.max(1.0, c.viewSize.height - widget.track.vertical - 8 - PageThumb.size.height);
    final top = start + ((highest - c.value.entry(1, 3)) / (highest - lowest)).clamp(0.0, 1.0) * length;
    return Positioned(
      right: 2,
      top: top,
      width: PageThumb.size.width,
      height: PageThumb.size.height,
      child: GestureDetector(
        onPanStart: (d) {
          _grab = d.globalPosition.dy - top;
          c.beginUserScroll();
        },
        onPanUpdate: (d) {
          final part = ((d.globalPosition.dy - _grab - start) / length).clamp(0.0, 1.0);
          c.value = c.value.clone()..setEntry(1, 3, highest - part * (highest - lowest));
        },
        onPanEnd: (_) => c.endUserScroll(),
        onPanCancel: c.endUserScroll,
        child: widget.child,
      ),
    );
  }
}
