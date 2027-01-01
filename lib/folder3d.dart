// A dark glass folder in perspective. It opens when there is something in it,
// and leans towards the pointer.

import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'motion.dart';

class Folder3d extends StatefulWidget {
  const Folder3d({super.key, this.open = false, this.width = 220});
  final bool open;
  final double width;

  @override
  State<Folder3d> createState() => _Folder3dState();
}

class _Folder3dState extends State<Folder3d> {
  /// Where the pointer is, from -1 to 1 each way.
  Offset _lean = Offset.zero;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.width, h = w * 0.74;
    final open = widget.open || _hover;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _lean = Offset.zero;
      }),
      onHover: (e) => setState(
        () => _lean = Offset(
          e.localPosition.dx / w * 2 - 1,
          e.localPosition.dy / h * 2 - 1,
        ),
      ),
      child: SizedBox(
        width: w,
        height: h + w * 0.08,
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(begin: Offset.zero, end: _lean),
          duration: gentle,
          curve: smooth,
          builder: (context, lean, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: open ? 1 : 0),
            duration: slow,
            curve: spring,
            builder: (context, t, _) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateX(-lean.dy * 0.14)
                ..rotateY(lean.dx * 0.18),
              child: _build(w, h, t),
            ),
          ),
        ),
      ),
    );
  }

  Widget _build(double w, double h, double t) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The back, with its tab.
        Positioned(
          left: 0,
          top: w * 0.08,
          width: w,
          height: h,
          child: CustomPaint(painter: _BackPainter()),
        ),
        for (final (i, dx, turn) in const [
          (0, 0.30, 0.07),
          (1, 0.20, 0.02),
          (2, 0.10, -0.06),
        ])
          Positioned(
            left: w * dx,
            top: w * 0.08 + h * 0.16 - t * h * (0.17 + i * 0.03) + i * 4,
            width: w * 0.58,
            height: h * 0.66,
            child: Transform.rotate(
              angle: turn * (0.4 + 0.6 * t),
              child: _sheet(w),
            ),
          ),
        // The front flap swings towards the viewer as it opens.
        Positioned(
          left: 0,
          bottom: 0,
          width: w,
          height: h * 0.72,
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0016)
              ..rotateX(0.16 + 0.34 * t),
            child: ClipPath(
              clipper: _FlapClipper(),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xFF8B8B92).withValues(alpha: 0.62),
                        const Color(0xFF232326).withValues(alpha: 0.94),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sheet(double w) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(w * 0.05),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF4F4F6), Color(0xFFBDBDC3)],
      ),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10)],
    ),
    child: Padding(
      padding: EdgeInsets.all(w * 0.055),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final length in const [0.55, 0.9, 0.75])
            Padding(
              padding: EdgeInsets.only(bottom: w * 0.028),
              child: FractionallySizedBox(
                widthFactor: length,
                child: Container(
                  height: max(2, w * 0.018),
                  decoration: BoxDecoration(
                    color: const Color(0x33000000),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _BackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, r = w * 0.08;
    final tab = Path()
      ..moveTo(0, r)
      ..quadraticBezierTo(0, -w * 0.08, r, -w * 0.08)
      ..lineTo(w * 0.34, -w * 0.08)
      ..cubicTo(w * 0.42, -w * 0.08, w * 0.42, 0, w * 0.5, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
    canvas.drawShadow(tab, Colors.black, 10, true);
    canvas.drawPath(
      tab,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3C3C41), Color(0xFF111113)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BackPainter old) => false;
}

class _FlapClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height, r = w * 0.08;
    return Path()
      ..moveTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(w * 0.56, 0)
      ..cubicTo(w * 0.64, 0, w * 0.64, h * 0.16, w * 0.72, h * 0.16)
      ..lineTo(w - r, h * 0.16)
      ..quadraticBezierTo(w, h * 0.16, w, h * 0.16 + r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
  }

  @override
  bool shouldReclip(_FlapClipper old) => false;
}
