// Depth: tiles rise into place as they scroll in, and tilt under a mouse.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'theme.dart';

class Rise extends StatefulWidget {
  const Rise({super.key, required this.child});
  final Widget child;

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> {
  /// Where the pointer is over the tile, from -1 to 1 each way.
  Offset _tilt = Offset.zero;

  /// 0 in place, 1 still below.
  double _below(ScrollPosition position) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return 0;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null || !position.hasViewportDimension) return 0;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final height = position.viewportDimension;
    return ((top - position.pixels - height * .66) / (height * .42)).clamp(
      0,
      1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || calm(context)) return widget.child;
    return MouseRegion(
      onHover: (e) {
        final size = context.size!;
        setState(
          () => _tilt = Offset(
            e.localPosition.dx / size.width * 2 - 1,
            e.localPosition.dy / size.height * 2 - 1,
          ),
        );
      },
      onExit: (_) => setState(() => _tilt = Offset.zero),
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(begin: Offset.zero, end: _tilt),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (context, tilt, _) => AnimatedBuilder(
          animation: position,
          builder: (context, child) {
            final e = _below(position);
            final turn = 3.5 * pi / 180;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 1 / 1200)
                ..translateByDouble(0, e * 60, 0, 1)
                ..rotateX(-e * 22 * pi / 180 - tilt.dy * turn)
                ..rotateY(tilt.dx * turn)
                ..scaleByDouble(1 - e * .07, 1 - e * .07, 1, 1),
              transformHitTests: false,
              child: child,
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}
