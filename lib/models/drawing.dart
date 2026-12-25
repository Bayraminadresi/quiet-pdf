import 'dart:ui';

/// What a line was drawn with.
enum DrawTool { pen, marker }

/// One line drawn on a page with a finger or a pen.
///
/// Points and width are in page points (1/72 inch) from the top left corner of the page
/// as it is shown, so the line stays in place at any zoom and in any layout.
class Stroke {
  /// Creation order; later lines lie on top.
  final int id;
  final int page;
  final DrawTool tool;
  final int argb;
  final double width;
  final List<Offset> points;

  const Stroke({
    required this.id,
    required this.page,
    required this.tool,
    required this.argb,
    required this.width,
    required this.points,
  });

  static final Expando<Path> _paths = Expando();

  /// The smoothed line. Kept, because pages are painted on every frame while scrolling.
  Path get path => _paths[this] ??= smoothPath(points);

  /// Whether the line passes within [radius] of [at].
  bool touches(Offset at, double radius) {
    final reach = radius + width / 2;
    if (points.length == 1) return (points.first - at).distance <= reach;
    for (var i = 1; i < points.length; i++) {
      if (_distance(at, points[i - 1], points[i]) <= reach) return true;
    }
    return false;
  }

  static double _distance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.distanceSquared;
    if (len2 == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
    return (p - a - ab * t).distance;
  }

  /// Points are stored as whole tenths of a point: exact enough and a fraction of the size.
  Map<String, Object?> toJson() => {
    'id': id,
    'page': page,
    'tool': tool.name,
    'color': argb,
    'width': width,
    'points': [
      for (final p in points) ...[(p.dx * 10).round(), (p.dy * 10).round()],
    ],
  };

  static Stroke? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], page = j['page'], color = j['color'], width = j['width'], raw = j['points'];
    if (id is! int || page is! int || page < 1 || color is! int || width is! num || width <= 0) return null;
    if (raw is! List || raw.length < 2 || raw.any((v) => v is! num)) return null;
    return Stroke(
      id: id,
      page: page,
      tool: j['tool'] == DrawTool.marker.name ? DrawTool.marker : DrawTool.pen,
      argb: color,
      width: width.toDouble(),
      points: [for (var i = 0; i + 1 < raw.length; i += 2) Offset((raw[i] as num) / 10, (raw[i + 1] as num) / 10)],
    );
  }
}

/// A curve through the middles of the drawn points, so the line does not look jagged.
Path smoothPath(List<Offset> points) {
  final path = Path();
  walkSmooth(
    points,
    move: (p) => path.moveTo(p.dx, p.dy),
    line: (p) => path.lineTo(p.dx, p.dy),
    curve: (c, p) => path.quadraticBezierTo(c.dx, c.dy, p.dx, p.dy),
  );
  return path;
}

/// The same curve for the screen and for the PDF file.
void walkSmooth(
  List<Offset> points, {
  required void Function(Offset) move,
  required void Function(Offset) line,
  required void Function(Offset control, Offset end) curve,
}) {
  if (points.isEmpty) return;
  move(points.first);
  if (points.length == 1) {
    line(points.first + const Offset(0.01, 0)); // a dot, thanks to the round line ends
    return;
  }
  for (var i = 1; i < points.length - 1; i++) {
    curve(points[i], (points[i] + points[i + 1]) / 2);
  }
  line(points.last);
}

/// A marker line that was meant to be straight becomes straight; anything else is kept.
List<Offset> straightenMarker(List<Offset> points) {
  if (points.length < 2) return points;
  var top = points.first.dy, bottom = top, sum = 0.0;
  for (final p in points) {
    if (p.dy < top) top = p.dy;
    if (p.dy > bottom) bottom = p.dy;
    sum += p.dy;
  }
  final length = (points.last.dx - points.first.dx).abs();
  if (length < 30 || bottom - top > 12 || bottom - top > length * 0.2) return points;
  final y = sum / points.length;
  return [Offset(points.first.dx, y), Offset(points.last.dx, y)];
}

const double markerOpacity = 0.4;

/// Paints a line in page points.
void paintStroke(Canvas canvas, Stroke s, {required bool night}) {
  final marker = s.tool == DrawTool.marker;
  var color = Color(s.argb);
  // A black pen would vanish on a night page.
  if (night && !marker && color.computeLuminance() < 0.1) color = const Color(0xFFE8E8E8);
  canvas.drawPath(
    s.path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = marker ? color.withValues(alpha: markerOpacity) : color
      ..blendMode = marker && !night ? BlendMode.multiply : BlendMode.srcOver,
  );
}
