import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/drawing.dart';
import '../services/settings_service.dart';
import '../strings.dart';

/// Takes one-finger and pen input over the pages. The viewer below still gets every touch,
/// so two fingers move and zoom the page.
class DrawingLayer extends StatefulWidget {
  final PdfViewerController controller;

  /// Null means the eraser.
  final DrawTool? tool;
  final int argb;
  final double width;
  final bool night;
  final void Function(int page, List<Offset> points) onLine;
  final void Function(int page, Offset at, double radius) onErase;
  final VoidCallback onEraseEnd;

  const DrawingLayer({
    super.key,
    required this.controller,
    required this.tool,
    required this.argb,
    required this.width,
    required this.night,
    required this.onLine,
    required this.onErase,
    required this.onEraseEnd,
  });

  @override
  State<DrawingLayer> createState() => _DrawingLayerState();
}

class _DrawingLayerState extends State<DrawingLayer> {
  final Set<int> _touches = {};
  final ValueNotifier<int> _changed = ValueNotifier(0);

  int? _pointer;
  int _page = 0;
  List<Offset> _points = [];
  Offset _start = Offset.zero;
  Duration _startTime = Duration.zero;
  bool _erasing = false;
  bool _eraserMoved = false;

  /// Once a stylus is used, a hand resting on the screen no longer draws.
  bool _stylus = false;

  @override
  void dispose() {
    _changed.dispose();
    super.dispose();
  }

  PdfViewerController get _c => widget.controller;

  Offset _toDocument(Offset local) {
    final m = _c.value;
    return Offset(local.dx - m.entry(0, 3), local.dy - m.entry(1, 3)) / _c.currentZoom;
  }

  /// Position on [page] in page points, kept inside the page.
  Offset _toPage(Offset local, int page) {
    final r = _c.layout.pageLayouts[page - 1];
    final p = _c.pages[page - 1];
    final at = _toDocument(local) - r.topLeft;
    return Offset((at.dx / r.width).clamp(0.0, 1.0) * p.width, (at.dy / r.height).clamp(0.0, 1.0) * p.height);
  }

  /// How many page points one logical pixel covers now.
  double _pixel(int page) => _c.pages[page - 1].width / (_c.layout.pageLayouts[page - 1].width * _c.currentZoom);

  void _down(PointerDownEvent e) {
    final pen = e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;
    if (pen) {
      _stylus = true;
      _drop();
    } else {
      _touches.add(e.pointer);
      if (_stylus) return;
      if (_touches.length > 1) {
        // A second finger: the first one was not drawing after all, unless it had been for a while.
        e.timeStamp - _startTime < const Duration(milliseconds: 300) ? _drop() : _finish();
        return;
      }
    }
    if (!_c.isReady) return;
    final page = _c.layout.pageLayouts.indexWhere((r) => r.contains(_toDocument(e.localPosition))) + 1;
    if (page == 0) return;
    _pointer = e.pointer;
    _page = page;
    _start = e.localPosition;
    _startTime = e.timeStamp;
    _erasing = widget.tool == null || e.kind == PointerDeviceKind.invertedStylus;
    _eraserMoved = false;
    _points = [_toPage(e.localPosition, page)];
    _changed.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final at = _toPage(e.localPosition, _page);
    if (_erasing) {
      // Wait for a real movement, so that starting a pinch does not erase anything.
      if (!_eraserMoved && (e.localPosition - _start).distance < 6) return;
      _eraserMoved = true;
      _eraseTo(at);
      return;
    }
    if ((at - _points.last).distance < _pixel(_page)) return;
    _points.add(at);
    _changed.value++;
  }

  void _eraseTo(Offset at) {
    final radius = 10 * _pixel(_page);
    final from = _points.last;
    final steps = ((at - from).distance / radius).ceil().clamp(1, 200);
    for (var i = 1; i <= steps; i++) {
      widget.onErase(_page, Offset.lerp(from, at, i / steps)!, radius);
    }
    _points = [at];
    _changed.value++;
  }

  void _up(PointerEvent e) {
    _touches.remove(e.pointer);
    if (e.pointer != _pointer) return;
    e is PointerCancelEvent ? _drop() : _finish();
  }

  void _finish() {
    if (_pointer == null) return;
    if (_erasing) {
      if (!_eraserMoved) widget.onErase(_page, _points.last, 10 * _pixel(_page));
      widget.onEraseEnd();
    } else {
      widget.onLine(_page, _points);
    }
    _clear();
  }

  void _drop() {
    if (_pointer == null) return;
    if (_erasing) widget.onEraseEnd();
    _clear();
  }

  void _clear() {
    _pointer = null;
    _points = [];
    _changed.value++;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: IgnorePointer(
        child: CustomPaint(painter: _LivePainter(this, _changed), child: const SizedBox.expand()),
      ),
    );
  }
}

/// The line that is being drawn; finished lines are painted with the page.
class _LivePainter extends CustomPainter {
  final _DrawingLayerState s;
  _LivePainter(this.s, Listenable changed) : super(repaint: changed);

  @override
  void paint(Canvas canvas, Size size) {
    if (s._pointer == null || s._points.isEmpty || !s._c.isReady) return;
    final rect = s._c.layout.pageLayouts[s._page - 1];
    final page = s._c.pages[s._page - 1];
    final m = s._c.value;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(m.entry(0, 3), m.entry(1, 3))
      ..scale(s._c.currentZoom)
      ..translate(rect.left, rect.top)
      ..scale(rect.width / page.width);
    if (s._erasing) {
      canvas.drawCircle(
        s._points.last,
        10 * s._pixel(s._page),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * s._pixel(s._page)
          ..color = const Color(0xFF9E9E9E),
      );
    } else {
      final tool = s.widget.tool!;
      paintStroke(
        canvas,
        Stroke(id: 0, page: s._page, tool: tool, argb: s.widget.argb, width: s.widget.width, points: s._points),
        night: s.widget.night,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LivePainter oldDelegate) => true;
}

/// Pen, highlighter and eraser with their colors and widths, at the bottom while drawing.
class DrawingBar extends StatelessWidget {
  static const double height = 116;

  final DrawTool? tool;
  final SettingsService settings;
  final ValueChanged<DrawTool?> onTool;

  /// A color or width was changed.
  final VoidCallback onChanged;

  const DrawingBar({
    super.key,
    required this.tool,
    required this.settings,
    required this.onTool,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = tool;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: SegmentedButton<DrawTool?>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: DrawTool.pen, icon: const Icon(Icons.edit_outlined), label: Text(S.pen)),
                      ButtonSegment(
                        value: DrawTool.marker,
                        icon: const Icon(Icons.border_color_outlined),
                        label: Text(S.marker),
                      ),
                      ButtonSegment(value: null, icon: const Icon(Icons.auto_fix_normal), label: Text(S.eraser)),
                    ],
                    selected: {t},
                    onSelectionChanged: (v) => onTool(v.first),
                  ),
                ),
              ),
              Expanded(
                child: t == null
                    ? Center(child: Text(S.eraserHint, style: Theme.of(context).textTheme.bodyMedium))
                    : _options(scheme, t),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _options(ColorScheme scheme, DrawTool t) {
    final colors = t == DrawTool.pen ? SettingsService.penColors : SettingsService.markerColors;
    final widths = t == DrawTool.pen ? SettingsService.penWidths : SettingsService.markerWidths;
    final color = settings.drawColor(t);
    final width = settings.drawWidth(t);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          for (final (i, c) in colors.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: c == color,
                label: '${S.color} ${i + 1}',
                child: InkResponse(
                  radius: 24,
                  onTap: () async {
                    await settings.setDrawColor(t, c);
                    onChanged();
                  },
                  child: Center(
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == color ? scheme.primary : scheme.outlineVariant,
                          width: c == color ? 4 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Container(width: 1, height: 28, margin: const EdgeInsets.symmetric(horizontal: 4), color: scheme.outlineVariant),
          for (final (i, w) in widths.indexed)
            Expanded(
              child: IconButton(
                tooltip: [S.lineThin, S.lineMedium, S.lineThick][i],
                isSelected: w == width,
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor: w == width ? scheme.secondaryContainer : null,
                ),
                onPressed: () async {
                  await settings.setDrawWidth(t, w);
                  onChanged();
                },
                icon: Container(
                  width: 20,
                  height: const [2.0, 5.0, 10.0][i],
                  decoration: BoxDecoration(color: scheme.onSurface, borderRadius: BorderRadius.circular(5)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
