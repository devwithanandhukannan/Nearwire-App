// A glass folder with papers that lift when pointed at.

import 'package:flutter/material.dart';

import 'icons.dart';
import 'theme.dart';

class GlassFolder extends StatelessWidget {
  const GlassFolder({
    super.key,
    this.width = 118,
    this.papers = const [],
    this.open = false,
  });

  final double width;

  /// The colour of each paper's heading, up to three.
  final List<Color> papers;
  final bool open;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: open ? 1 : 0),
      duration: motion(context, gentle),
      curve: springy,
      builder: (context, lift, _) => CustomPaint(
        size: Size(width, width * 92 / 118),
        painter: _FolderPainter(papers, lift, Palette.of(context).dark),
      ),
    ),
  );
}

final _front = svgPath(
  'M0 15Q0 2 13 2H50Q57 2 61 7L66 13Q69 17 75 17H105Q118 17 117 30L113 54Q112 66 99 66H19Q6 66 5 54Z',
);

class _FolderPainter extends CustomPainter {
  _FolderPainter(this.papers, this.lift, this.dark);
  final List<Color> papers;
  final double lift;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 118);
    const back = Rect.fromLTWH(4, 0, 110, 86);
    canvas.drawRRect(
      RRect.fromRectAndRadius(back, const Radius.circular(15)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF2C6FBD), Color(0xFF174B8C)]
              : const [Color(0xFF4B9DF5), Color(0xFF1C6FDC)],
        ).createShader(back),
    );
    // x, top, rest angle, then how far it moves and turns when open.
    const places = [
      (13.0, 5.0, -8.0, -9.0, -5.0),
      (38.0, 1.0, 2.0, -14.0, -1.0),
      (62.0, 5.0, 9.0, -8.0, 5.0),
    ];
    for (final (i, color) in papers.take(3).indexed) {
      final (x, y, angle, up, turn) = places[i];
      canvas
        ..save()
        ..translate(x + 22, y + 28 + up * lift)
        ..rotate((angle + turn * lift) * 3.14159265 / 180);
      final sheet = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-22, -28, 44, 56),
        const Radius.circular(7),
      );
      canvas.drawShadow(
        Path()..addRRect(sheet),
        const Color(0x66001438),
        3,
        false,
      );
      canvas.drawRRect(sheet, Paint()..color = const Color(0xFFF4F6F9));
      for (final (j, c) in [
        color,
        const Color(0xFFCDD3DE),
        const Color(0xFFCDD3DE),
      ].indexed) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-14, -19.0 + 9 * j, 28, 4),
            const Radius.circular(2),
          ),
          Paint()..color = c,
        );
      }
      canvas.restore();
    }
    // The front tips forward a little as the folder opens.
    canvas
      ..save()
      ..translate(0, 92)
      ..scale(1, 1 - .07 * lift)
      ..translate(0, -66);
    const area = Rect.fromLTWH(0, 0, 118, 66);
    canvas.drawPath(
      _front,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xB896CDFF), Color(0xE03C8EF4)],
        ).createShader(area),
    );
    canvas.drawPath(
      _front,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x80FFFFFF), Color(0x00FFFFFF)],
          stops: [0, .3],
        ).createShader(area),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FolderPainter old) =>
      old.lift != lift ||
      old.dark != dark ||
      old.papers.toString() != papers.toString();
}
