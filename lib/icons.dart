// The design's icons: rounded lines, 1.9 wide on a 24 grid, and the shapes on
// the coloured file icons. Path data is copied from the prototype.

import 'package:flutter/widgets.dart';

/// Reads the part of SVG path data the design uses.
Path svgPath(String data) {
  final tokens = RegExp(
    r'[a-zA-Z]|-?(?:\d*\.\d+|\d+\.?)',
  ).allMatches(data).map((m) => m[0]!).toList();
  final path = Path();
  var i = 0;
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  var command = 'M';
  bool number() => i < tokens.length && !RegExp('[a-zA-Z]').hasMatch(tokens[i]);
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (!number()) command = tokens[i++];
    final relative = command == command.toLowerCase();
    final dx = relative ? x : 0.0, dy = relative ? y : 0.0;
    switch (command.toUpperCase()) {
      case 'M':
        x = next() + dx;
        y = next() + dy;
        path.moveTo(x, y);
        startX = x;
        startY = y;
        // Further pairs are lines.
        command = relative ? 'l' : 'L';
      case 'L':
        x = next() + dx;
        y = next() + dy;
        path.lineTo(x, y);
      case 'H':
        x = next() + dx;
        path.lineTo(x, y);
      case 'V':
        y = next() + dy;
        path.lineTo(x, y);
      case 'C':
        final a = next() + dx, b = next() + dy;
        final c = next() + dx, d = next() + dy;
        x = next() + dx;
        y = next() + dy;
        path.cubicTo(a, b, c, d, x, y);
      case 'Q':
        final a = next() + dx, b = next() + dy;
        x = next() + dx;
        y = next() + dy;
        path.quadraticBezierTo(a, b, x, y);
      case 'A':
        final rx = next(), ry = next(), turn = next();
        final large = next() != 0, clockwise = next() != 0;
        x = next() + dx;
        y = next() + dy;
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: turn,
          largeArc: large,
          clockwise: clockwise,
        );
      case 'Z':
        path.close();
        x = startX;
        y = startY;
      default:
        throw FormatException('path command $command');
    }
  }
  return path;
}

Path _circles(Path path, List<(double, double, double)> circles) {
  for (final (x, y, r) in circles) {
    path.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
  }
  return path;
}

Path _box(
  double x,
  double y,
  double w,
  double h,
  double r, [
  String rest = '',
]) {
  final path = svgPath(rest)
    ..addRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
    );
  return path;
}

enum Glyph {
  near,
  files,
  activity,
  settings,
  search,
  plus,
  close,
  chevron,
  back,
  tick,
  qr,
  iphone,
  android,
  mac,
  windows,
  linux,
  ipad,
  menu,
  home,
  out,
  laptop,
  tablet,
  up,
  down,
  info,
  trash,
  pencil,
  moveTo,
  newFolder,
}

const _folder =
    'M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2.5 2.5h7A2.5 2.5 0 0 1 21 10v7a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17z';

/// The outline of a glyph, and any part of it that is filled.
final _paths = <Glyph, (Path, Path?)>{};

(Path, Path?) _shape(Glyph g) => _paths[g] ??= switch (g) {
  Glyph.near => (
    _circles(svgPath('M12 16.5c0-5-7-4-7-9M12 16.5c0-5 7-4 7-9'), [
      (12, 19, 2.4),
      (5, 5, 2.4),
      (19, 5, 2.4),
    ]),
    null,
  ),
  Glyph.files => (svgPath(_folder), null),
  Glyph.activity => (
    svgPath(
      'M7 4v15M7 19l-3.5-3.5M7 19l3.5-3.5M17 20V5M17 5l-3.5 3.5M17 5l3.5 3.5',
    ),
    null,
  ),
  Glyph.settings => (
    _circles(svgPath('M4 7h9M19 7h1M4 17h1M11 17h9'), [
      (16, 7, 2.6),
      (8, 17, 2.6),
    ]),
    null,
  ),
  Glyph.search => (_circles(svgPath('M16 16l4 4'), [(11, 11, 6.5)]), null),
  Glyph.plus => (svgPath('M12 5v14M5 12h14'), null),
  Glyph.close => (svgPath('M7 7l10 10M17 7L7 17'), null),
  Glyph.chevron => (svgPath('M9 5l7 7-7 7'), null),
  Glyph.back => (svgPath('M15 5l-7 7 7 7'), null),
  Glyph.tick => (svgPath('M5 12.5l5 5L19.5 7'), null),
  Glyph.qr => (
    svgPath(
      'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h2.5v2.5H14zM19 19h1v1h-1z',
    ),
    null,
  ),
  Glyph.iphone => (_box(6.5, 2.5, 11, 19, 3.2, 'M10.8 5.6h2.4'), null),
  Glyph.android => (_box(6.5, 2.5, 11, 19, 2, 'M12 5.7h.01M10 18.6h4'), null),
  Glyph.mac => (_box(4.5, 5, 15, 10.5, 1.8, 'M2.5 18.5h19M11 5v1.2h2V5'), null),
  Glyph.windows => (
    _box(3, 4, 18, 12.5, 1.8, 'M12 16.5V20M8.5 20h7'),
    svgPath(
      'M8.3 6.8h3.3v3H8.3zM12.4 6.8h3.3v3h-3.3zM8.3 10.6h3.3v3H8.3zM12.4 10.6h3.3v3h-3.3z',
    ),
  ),
  Glyph.linux => (
    _box(
      3,
      4,
      18,
      12.5,
      1.8,
      'M12 16.5V20M8.5 20h7M7.5 8l2.3 2.2-2.3 2.2M12.5 12.4h3.5',
    ),
    null,
  ),
  Glyph.ipad => (_box(4.5, 3, 15, 18, 2.8, 'M10.3 18.3h3.4'), null),
  Glyph.menu => (svgPath('M5 8h14M5 12h14M5 16h14'), null),
  Glyph.home => (
    svgPath(
      'M4 11.2 12 4.5l8 6.7V18a2 2 0 0 1-2 2h-3.5v-5h-5v5H6a2 2 0 0 1-2-2z',
    ),
    null,
  ),
  Glyph.out => (svgPath('M7 17L17 7M9 7h8v8'), null),
  Glyph.laptop => (_box(5, 5, 14, 9.5, 1.5, 'M5 14.5L3 19h18l-2-4.5'), null),
  Glyph.tablet => (_box(3, 5, 18, 14, 2.2, 'M18 12h.01'), null),
  Glyph.up => (svgPath('M12 19V5M6 11l6-6 6 6'), null),
  Glyph.down => (svgPath('M12 5v14M6 13l6 6 6-6'), null),
  Glyph.trash => (
    svgPath(
      'M5 7h14M9.5 7V5.5A1.5 1.5 0 0 1 11 4h2a1.5 1.5 0 0 1 1.5 1.5V7M6.5 7l.8 11.2a2 2 0 0 0 2 1.8h5.4a2 2 0 0 0 2-1.8L17.5 7M10.2 11v5M13.8 11v5',
    ),
    null,
  ),
  Glyph.pencil => (
    svgPath('M4.5 19.5l1-4L16 5a2.1 2.1 0 0 1 3 3L8.5 18.5zM14 7l3 3'),
    null,
  ),
  Glyph.moveTo => (
    svgPath('$_folder M9 13.2h6M12.5 10.7l2.5 2.5-2.5 2.5'),
    null,
  ),
  Glyph.newFolder => (svgPath('$_folder M12 11v5M9.5 13.5h5'), null),
  Glyph.info => (_circles(svgPath('M12 11v5M12 8h.01'), [(12, 12, 8.5)]), null),
};

class Ic extends StatelessWidget {
  const Ic(
    this.glyph, {
    super.key,
    this.size = 20,
    this.color,
    this.filled = false,
  });

  final Glyph glyph;
  final double size;
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _IconPainter(
        glyph,
        color ?? IconTheme.of(context).color ?? const Color(0xFF888888),
        filled,
      ),
    ),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.glyph, this.color, this.filled);
  final Glyph glyph;
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final (outline, solid) = _shape(glyph);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (filled) canvas.drawPath(outline, Paint()..color = color);
    canvas.drawPath(outline, stroke);
    if (solid != null) canvas.drawPath(solid, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.glyph != glyph || old.color != color || old.filled != filled;
}

/// The N: top-left and bottom-right corners rounded, on a 100 grid.
final markPath = svgPath(
  'M8 90V38A28 28 0 0 1 36 10L64 44V10H92V62A28 28 0 0 1 64 90L36 56V90Z',
);
