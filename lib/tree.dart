// The device tree: nearby people as circles, curved wires running down to my
// own circle. Choosing someone fills their wire with blue.

import 'dart:math';

import 'package:flutter/material.dart';

import 'app.dart';
import 'model.dart';
import 'settings.dart';
import 'theme.dart';
import 'ui.dart';

class DeviceTree extends StatelessWidget {
  const DeviceTree(this.app, {super.key, required this.height});
  final App app;
  final double height;

  @override
  Widget build(BuildContext context) {
    final devices = [
      ...app.model.nearby,
      // Someone being sent to stays on the tree even if the search misses them.
      for (final d in app.model.paired)
        if ((app.link == d.fingerprint ||
                app.model.jobFor(d.fingerprint) != null) &&
            !app.model.nearby.any((n) => n.fingerprint == d.fingerprint))
          d,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final view = box.maxWidth;
        final n = devices.length;
        final width = n > 4 ? max(view, n * 104.0) : view;
        final slim = view < 560;
        final cx = width / 2, my = height - 84;
        final low = slim ? 184.0 : 126.0;
        final List<double> xs, ys;
        switch (n) {
          case 0:
            xs = ys = const [];
          case 1:
            xs = [cx];
            ys = [80];
          case 2:
            final k = slim ? .24 : .17;
            xs = [cx - k * width, cx + k * width];
            ys = [80, 80];
          case 3:
            final k = slim ? .33 : .28;
            xs = [cx - k * width, cx, cx + k * width];
            ys = [low - 30, 80, low - 30];
          case 4:
            final k = slim ? const [.355, .172] : const [.39, .135];
            xs = [
              cx - k[0] * width,
              cx - k[1] * width,
              cx + k[1] * width,
              cx + k[0] * width,
            ];
            ys = [low, 80, 80, low];
          default:
            xs = [for (var i = 0; i < n; i++) width * (i + .5) / n];
            ys = [for (var i = 0; i < n; i++) i.isEven ? low : 80];
        }
        // The tree narrows on very small screens so nothing is cut off.
        final nodeWidth = min(112.0, n > 1 && n <= 4 ? width / n + 14 : 140.0);
        final stack = SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < n; i++)
                Positioned.fill(
                  child: _Wire(
                    key: ValueKey('wire ${devices[i].fingerprint}'),
                    from: Offset(cx, my + 20),
                    knee: my,
                    to: Offset(xs[i], ys[i] + 32),
                    ink: Palette.of(context).ink,
                    lit: _lit(devices[i]),
                  ),
                ),
              for (var i = 0; i < n; i++)
                AnimatedPositioned(
                  key: ValueKey(devices[i].fingerprint),
                  duration: motion(context, gentle),
                  curve: soft,
                  left: (xs[i] - nodeWidth / 2).clamp(0, width - nodeWidth),
                  top: ys[i] - 73,
                  width: nodeWidth,
                  child: _Node(app, devices[i]),
                ),
              Positioned(
                left: cx - 36,
                top: my + 36 - 36,
                child: Semantics(
                  label: 'You, ${app.model.name ?? ''}',
                  child: Avatar(
                    avatarFor(app.avatar)!,
                    size: 72,
                    emojiSize: 36,
                    color: Palette.of(context).ink,
                    kind: app.kind,
                    badge: blue,
                    badgeInk: Colors.white,
                  ),
                ),
              ),
              if (n == 0)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 56,
                  child: _Nobody(searched: app.model.searches >= 2),
                ),
            ],
          ),
        );
        if (width <= view) return stack;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: stack,
        );
      },
    );
  }

  double _lit(Device d) {
    final job = app.model.jobFor(d.fingerprint);
    if (job != null) return job.fraction;
    final chosen =
        app.link == d.fingerprint ||
        app.joining == d.fingerprint ||
        app.model.connecting?.fingerprint == d.fingerprint;
    return chosen ? 1 : 0;
  }
}

class _Nobody extends StatelessWidget {
  const _Nobody({required this.searched});
  final bool searched;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      children: [
        Text(
          searched ? 'No one nearby yet' : 'Looking around…',
          textAlign: TextAlign.center,
          style: type(15, p.ink, 600),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            searched
                ? 'Open NearWire on the other device, on the same Wi-Fi.'
                : '',
            textAlign: TextAlign.center,
            style: type(13, p.sub),
          ),
        ),
      ],
    );
  }
}

class _Node extends StatelessWidget {
  const _Node(this.app, this.device);
  final App app;
  final Device device;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final f = device.fingerprint;
    final job = app.model.jobFor(f);
    final joining = app.joining == f || app.model.connecting?.fingerprint == f;
    final chosen = app.link == f;
    final on = job != null || chosen || joining;
    final status = job != null
        ? (job.waiting ? 'Waiting' : '${(job.fraction * 100).floor()}%')
        : joining
        ? 'Connecting'
        : chosen
        ? 'Connected'
        : device.kind.long;
    return Press(
      label: '${device.name}, ${device.kind.long}, $status',
      onTap: () => app.tap(device),
      radius: 20,
      child: Column(
        children: [
          Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(13, p.ink, 600),
          ),
          Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(12, on ? p.link : p.sub, on ? 600 : 400),
          ),
          const SizedBox(height: 6),
          _Throb(
            joining,
            child: Avatar(
              device.emoji,
              kind: device.kind,
              color: on ? blue : p.card,
            ),
          ),
        ],
      ),
    );
  }
}

/// Grows and shrinks while connecting.
class _Throb extends StatefulWidget {
  const _Throb(this.on, {required this.child});
  final bool on;
  final Widget child;

  @override
  State<_Throb> createState() => _ThrobState();
}

class _ThrobState extends State<_Throb> with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(_Throb old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    if (widget.on && !calm(context)) {
      if (!_beat.isAnimating) _beat.repeat(reverse: true);
    } else {
      _beat.stop();
      _beat.value = 0;
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween(begin: 1.0, end: 1.1).animate(_beat),
    child: widget.child,
  );
}

class _Wire extends StatelessWidget {
  const _Wire({
    super.key,
    required this.from,
    required this.knee,
    required this.to,
    required this.ink,
    required this.lit,
  });

  final Offset from, to;
  final double knee, lit;
  final Color ink;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: lit),
    duration: motion(context, const Duration(milliseconds: 900)),
    curve: soft,
    builder: (context, value, _) =>
        CustomPaint(painter: _WirePainter(from, knee, to, ink, value)),
  );
}

class _WirePainter extends CustomPainter {
  _WirePainter(this.from, this.knee, this.to, this.ink, this.lit);
  final Offset from, to;
  final double knee, lit;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = knee - to.dy;
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(from.dx, knee)
      ..cubicTo(
        from.dx,
        knee - gap * .78,
        to.dx,
        to.dy + gap * .8,
        to.dx,
        to.dy,
      );
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = ink
      ..strokeWidth = 3;
    canvas.drawPath(path, pen);
    if (lit <= 0) return;
    pen
      ..color = blue
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * lit), pen);
    }
  }

  @override
  bool shouldRepaint(_WirePainter old) =>
      old.lit != lit || old.to != to || old.from != from || old.ink != ink;
}
