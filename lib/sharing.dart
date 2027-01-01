// The sharing scene: two circles, and the sender's ring stretching like liquid
// towards the receiver until they join.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'app.dart';
import 'file_icon.dart';
import 'model.dart';
import 'settings.dart';
import 'theme.dart';
import 'ui.dart';

class SharingScene extends StatefulWidget {
  const SharingScene(this.app, this.job, {super.key, required this.height});
  final App app;
  final Job job;
  final double height;

  @override
  State<SharingScene> createState() => _SharingSceneState();
}

class _SharingSceneState extends State<SharingScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_frame);
  final _time = ValueNotifier(Duration.zero);
  double _ease = 0;

  void _frame(Duration elapsed) {
    final job = widget.job;
    final want = job.waiting ? .3 : .3 + .7 * job.fraction;
    _ease += (want - _ease) * .12;
    _time.value = elapsed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final job = widget.job;
    final p = Palette.of(context);
    final device = app.model.deviceCalled(job.peer);
    final me = (
      emoji: avatarFor(app.avatar)!,
      kind: app.kind,
      name: app.model.name ?? 'Me',
    );
    final them = (
      emoji: device?.emoji ?? '📁',
      kind: device?.kind,
      name: device?.name ?? job.peer,
    );
    return Semantics(
      label:
          '${job.sending ? 'Sending to' : 'Receiving from'} ${them.name}, '
          '${(job.fraction * 100).floor()} percent',
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = widget.height;
          final slim = w < 560;
          final r = slim ? 48.0 : 54.0;
          final gap = min(w / 2 - r - 14, 150.0);
          final y = h * .42, a = w / 2 - gap, b = w / 2 + gap;
          return SizedBox(
            height: h,
            child: ValueListenableBuilder(
              valueListenable: _time,
              builder: (context, now, _) {
                final still = calm(context);
                final ms = now.inMilliseconds;
                final ease = still
                    ? (job.waiting ? .3 : .3 + .7 * job.fraction)
                    : _ease;
                final sway = still || job.paused
                    ? 0.0
                    : sin(ms / 420) * (job.waiting ? .05 : .012);
                final k = min(1.0, ease + sway * (1 - job.fraction));
                final x = a + (b - a) * k;
                final tip = r * (.6 + .4 * max(0, (k - .6) / .4));
                // Files ride along the bridge.
                final from = a + r - 4, to = min(x + tip * .5, b - r + 4);
                final u = still || job.paused ? .5 : (ms / 1300) % 1;
                final chip = job.waiting || to - from < 24
                    ? 0.0
                    : min(1.0, sin(pi * u) * 2.2);
                var sent = 0;
                var current = job.names.lastOrNull ?? '';
                for (final f in job.picked) {
                  sent += f.bytes;
                  if (sent > job.done) {
                    current = f.name;
                    break;
                  }
                }
                if (!job.sending) {
                  final i = (job.fraction * job.names.length).floor();
                  current = job.names[min(i, job.names.length - 1)];
                }
                final tagX = x.clamp(70.0, max(70.0, w - 70));
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _Goo(
                          a: job.sending ? a : b,
                          x: job.sending ? x : w - x,
                          b: job.sending ? b : a,
                          y: y,
                          r: r,
                          tip: tip,
                          ink: p.ink,
                        ),
                      ),
                    ),
                    Positioned(
                      left:
                          (job.sending
                              ? from + (to - from) * u
                              : w - (from + (to - from) * u)) -
                          14,
                      top: y - 16,
                      child: Opacity(
                        opacity: chip,
                        child: Transform.scale(
                          scale: .6 + .4 * sin(pi * u),
                          child: FileIcon(current, width: 28, glow: false),
                        ),
                      ),
                    ),
                    for (final (cx, who) in [
                      (a, job.sending ? me : them),
                      (b, job.sending ? them : me),
                    ]) ...[
                      Positioned(
                        left: cx - r + 6,
                        top: y - r + 6,
                        child: Avatar(
                          who.emoji,
                          size: r * 2 - 12,
                          emojiSize: (r * 2 - 12) * .52,
                          kind: who.kind,
                          color: p.card,
                        ),
                      ),
                      Positioned(
                        left: cx - 70,
                        width: 140,
                        top: y + r + 8,
                        child: Text(
                          who.name,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: type(14, p.ink, 600),
                        ),
                      ),
                    ],
                    Positioned(
                      left: (job.sending ? tagX : w - tagX) - 100,
                      width: 200,
                      top: y + r + 38,
                      child: Center(child: _Tag(app, job)),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.app, this.job);
  final App app;
  final Job job;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final bits = app.settings.bits;
    return ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 34),
        padding: EdgeInsets.fromLTRB(14, 4, job.waiting ? 14 : 6, 4),
        decoration: BoxDecoration(
          color: p.ink,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              job.waiting ? 'Waiting' : '${(job.fraction * 100).floor()}%',
              style: figures(type(15, p.background, 600)),
            ),
            if (!job.waiting) ...[
              const SizedBox(width: 9),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: p.background.withValues(alpha: .24),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  job.paused
                      ? 'Paused'
                      : job.lost
                      ? 'Reconnecting'
                      : '${rate(job.meter.now, bits: bits)} ${unit(bits: bits)}',
                  style: figures(type(13, p.background, 600)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Two discs and the smooth neck between the sender's ring and its tip.
class _Goo extends CustomPainter {
  _Goo({
    required this.a,
    required this.x,
    required this.b,
    required this.y,
    required this.r,
    required this.tip,
    required this.ink,
  });

  final double a, x, b, y, r, tip;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ink;
    canvas.drawCircle(Offset(a, y), r, paint);
    canvas.drawCircle(Offset(b, y), r, paint);
    canvas.drawCircle(Offset(x, y), tip, paint);
    final neck = neckPath(a, r, x, tip, y);
    if (neck != null) canvas.drawPath(neck, paint);
  }

  @override
  bool shouldRepaint(_Goo old) =>
      old.x != x ||
      old.a != a ||
      old.b != b ||
      old.tip != tip ||
      old.ink != ink;
}

/// A smooth bridge between two circles on one line, or null if one is inside
/// the other.
Path? neckPath(double x1, double r1, double x2, double r2, double y) {
  final d = (x2 - x1).abs(), s = x2 >= x1 ? 1.0 : -1.0;
  if (d <= (r1 - r2).abs() + .5) return null;
  final over = d < r1 + r2;
  double angle(double v) => acos(v.clamp(-1.0, 1.0));
  final u1 = over ? angle((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d)) : 0.0;
  final u2 = over ? angle((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d)) : 0.0;
  final all = angle((r1 - r2) / d);
  final t1 = u1 + (all - u1) * .62, t2 = pi - u2 - (pi - u2 - all) * .62;
  Offset at(double x, double r, double t) =>
      Offset(x + s * r * cos(t), y - r * sin(t));
  final p = at(x1, r1, t1), q = at(x2, r2, t2);
  final len =
      min(1.5, (p - q).distance / (r1 + r2)) * min(1, d * 2 / (r1 + r2));
  final h1 = r1 * len, h2 = r2 * len;
  final c1 = Offset(p.dx + s * h1 * sin(t1), p.dy + h1 * cos(t1));
  final c2 = Offset(q.dx - s * h2 * sin(t2), q.dy - h2 * cos(t2));
  Offset down(Offset v) => Offset(v.dx, 2 * y - v.dy);
  return Path()
    ..moveTo(p.dx, p.dy)
    ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, q.dx, q.dy)
    ..lineTo(down(q).dx, down(q).dy)
    ..cubicTo(
      down(c2).dx,
      down(c2).dy,
      down(c1).dx,
      down(c1).dy,
      down(p).dx,
      down(p).dy,
    )
    ..close();
}
