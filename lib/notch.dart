// The live notch: a black shape hanging from the top centre. It asks, reports
// and counts along while files move.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'app.dart';
import 'icons.dart';
import 'model.dart';
import 'theme.dart';
import 'ui.dart';

const _sub = Color(0xFFB4B4BB);

class Notch extends StatelessWidget {
  const Notch(this.app, this.height, {super.key});
  final App app;

  /// Told how tall the notch is, so pages can make room.
  final ValueNotifier<double> height;

  @override
  Widget build(BuildContext context) {
    final q = app.model.question;
    final job = app.mainJob;
    final screen = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final width = screen.width >= 900 ? 430.0 : min(372.0, screen.width - 56);
    final (Key key, Widget? content) = switch ((q, app)) {
      (final Offer offer, _) => (ValueKey(offer.id), _Ask(app, offer)),
      (final Code code, _) => (ValueKey(code.id), _AskCode(app, code)),
      (_, App(finished: final done?)) => (
        ValueKey('done ${done.title} ${done.text}'),
        _Says(app, done.title, done.text, bad: false),
      ),
      (_, App(note: final note?)) => (
        ValueKey('note ${note.title} ${note.text}'),
        _Says(app, note.title, note.text, bad: note.bad),
      ),
      _ when app.preparing => (const ValueKey('preparing'), const _Busy()),
      _ when job != null => (
        ValueKey('job ${job.serial} ${app.expanded}'),
        app.expanded ? _Full(app, job) : _Roll(app, job),
      ),
      _ => (const ValueKey('none'), null),
    };
    return Semantics(
      container: true,
      liveRegion: q != null || app.finished != null || app.note != null,
      child: CustomPaint(
        painter: _Shape(),
        child: _Measure(
          onChange: (value) => WidgetsBinding.instance.addPostFrameCallback(
            (_) => height.value = value,
          ),
          child: Grow(
            duration: motion(context, slow),
            curve: soft,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: content == null
                  ? const SizedBox()
                  : Padding(
                      padding: EdgeInsets.only(top: top),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: screen.height - top - 16,
                        ),
                        child: SingleChildScrollView(
                          child: DefaultTextStyle(
                            style: type(14, Colors.white),
                            child: AnimatedSwitcher(
                              duration: motion(context, gentle),
                              reverseDuration: Duration.zero,
                              child: KeyedSubtree(key: key, child: content),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2.5, color: blue),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            'Getting your files ready',
            style: type(14, Colors.white, 600),
          ),
        ),
      ],
    ),
  );
}

class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required this.onChange, required super.child});
  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _MeasureBox(onChange);

  @override
  void updateRenderObject(BuildContext context, _MeasureBox box) =>
      box.onChange = onChange;
}

class _MeasureBox extends RenderProxyBox {
  _MeasureBox(this.onChange);
  ValueChanged<double> onChange;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (this.size.height != _last) onChange(_last = this.size.height);
  }
}

/// Black, round at the bottom, with curved shoulders where it meets the edge.
class _Shape extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (h < 1) return;
    final r = min(30.0, h), s = min(22.0, h);
    final path = Path()
      ..moveTo(-s, 0)
      ..arcToPoint(Offset(0, s), radius: Radius.circular(s))
      ..lineTo(0, h - r)
      ..arcToPoint(Offset(r, h), radius: Radius.circular(r), clockwise: false)
      ..lineTo(w - r, h)
      ..arcToPoint(
        Offset(w, h - r),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(w, s)
      ..arcToPoint(Offset(w + s, 0), radius: Radius.circular(s))
      ..close();
    canvas.drawPath(path, Paint()..color = notchBlack);
  }

  @override
  bool shouldRepaint(_Shape old) => false;
}

class _Who extends StatelessWidget {
  const _Who(this.leading, this.title, this.text);
  final Widget leading;
  final String title, text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
    child: Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: type(14, Colors.white, 600)),
              if (text.isNotEmpty) Text(text, style: type(12, _sub)),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _buttons(List<Widget> buttons) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
  child: Row(
    children: [
      for (final (i, b) in buttons.indexed) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(child: b),
      ],
    ],
  ),
);

Widget _face(App app, String peer) {
  final device = app.model.deviceCalled(peer);
  return Avatar(
    device?.emoji ?? '📁',
    size: 48,
    emojiSize: 25,
    kind: device?.kind,
    color: const Color(0xFF2A2A2E),
    badge: Colors.white,
    badgeInk: Colors.black,
  );
}

/// Someone wants to send something.
class _Ask extends StatelessWidget {
  const _Ask(this.app, this.offer);
  final App app;
  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final space = app.model.space;
    final full = space != null && offer.total > space.free;
    final to = app.settings.sort ? 'folders by type' : app.folderName(app.root);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Who(
          _face(app, offer.peer),
          '${app.model.displayName(offer.peer)} wants to share',
          full
              ? 'Not enough space: ${size(offer.total)} needed, '
                    '${size(space.free)} free. Free some space, then ask them '
                    'to send again.'
              : '${count(offer.count, 'file')}, ${size(offer.total)}. '
                    'Saves to $to.',
        ),
        // Names only: nothing has reached this device yet.
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Text(
            '${offer.names.take(3).join(', ')}'
            '${offer.count > 3 ? ' and ${offer.count - 3} more' : ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: type(12, _sub),
          ),
        ),
        _buttons([
          Btn(
            'Decline',
            tone: Tone.ghost,
            grow: true,
            onTap: () => app.model.answer(offer, false),
          ),
          Btn(
            'Accept',
            tone: Tone.white,
            grow: true,
            onTap: full ? null : () => app.model.answer(offer, true),
          ),
        ]),
      ],
    );
  }
}

/// Pairing: both people compare the same number.
class _AskCode extends StatelessWidget {
  const _AskCode(this.app, this.code);
  final App app;
  final Code code;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Who(
        _face(app, code.peer),
        'Connect with ${app.model.displayName(code.peer)}?',
        'Go on only if they see the same number.',
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          '${code.code.substring(0, 3)} ${code.code.substring(3)}',
          style: figures(type(38, Colors.white, 700, 1)),
        ),
      ),
      _buttons([
        Btn(
          'No',
          tone: Tone.ghost,
          grow: true,
          onTap: () => app.model.answer(code, false),
        ),
        Btn(
          'Same number',
          tone: Tone.white,
          grow: true,
          onTap: () => app.model.answer(code, true),
        ),
      ]),
    ],
  );
}

/// Finished, or something to know.
class _Says extends StatelessWidget {
  const _Says(this.app, this.title, this.text, {required this.bad});
  final App app;
  final String title, text;
  final bool bad;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: app.dismissNote,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: _Who(
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: motion(context, slow),
          curve: springy,
          builder: (context, t, child) =>
              Transform.scale(scale: t, child: child),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: bad ? const Color(0xFF2A2A2E) : blue,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Ic(
                bad ? Glyph.info : Glyph.tick,
                size: 22,
                color: Colors.white,
              ),
            ),
          ),
        ),
        title,
        text,
      ),
    ),
  );
}

/// What there is to say about a transfer, as label and value.
List<(String, String)> details(App app, Job job) {
  final bits = app.settings.bits;
  final name = app.model.displayName(job.peer);
  String speed(double v) => '${rate(v, bits: bits)} ${unit(bits: bits)}';
  if (job.waiting) {
    return [
      ('Waiting for', name),
      ('Ready', '${count(job.count, 'file')}, ${size(job.total)}'),
    ];
  }
  return [
    (job.sending ? 'Sending to' : 'Receiving from', name),
    (job.title, size(job.total)),
    (job.sending ? 'Upload' : 'Download', speed(job.meter.now)),
    ('Peak', job.meter.peak > 0 ? speed(job.meter.peak) : 'measuring'),
    (
      'Time left',
      job.paused
          ? 'paused'
          : job.meter.ready
          ? clock(job.meter.left)
          : 'estimating',
    ),
    (
      job.sending ? 'Sent' : 'Received',
      '${size(job.done)} of ${size(job.total)}',
    ),
  ];
}

/// One detail at a time; each new one pushes the last one up.
class _Roll extends StatefulWidget {
  const _Roll(this.app, this.job);
  final App app;
  final Job job;

  @override
  State<_Roll> createState() => _RollState();
}

class _RollState extends State<_Roll> with SingleTickerProviderStateMixin {
  late final _push = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
    value: 1,
  );
  Timer? _timer;
  int _line = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1900), (_) {
      setState(() => _line++);
      if (!calm(context)) _push.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _push.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = details(widget.app, widget.job);
    (String, String) at(int i) => all[i % all.length];
    return Semantics(
      button: true,
      label: 'Show transfer details',
      onTap: widget.app.toggleNotch,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.app.toggleNotch,
        child: ExcludeSemantics(
          child: SizedBox(
            height: 74,
            child: AnimatedBuilder(
              animation: _push,
              builder: (context, _) {
                final t = soft.transform(_push.value);
                Widget line(
                  (String, String) row,
                  double y,
                  double scale,
                  double opacity, {
                  bool live = false,
                }) => Positioned(
                  left: 20,
                  right: 20,
                  top: y,
                  child: Opacity(
                    opacity: opacity.clamp(0, 1),
                    child: Transform.scale(
                      scale: scale,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (live) const _Pixel(),
                          Flexible(
                            child: Text(
                              row.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(15, const Color(0xFFC4C4CA)),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            row.$2,
                            maxLines: 1,
                            style: figures(type(15, Colors.white, 600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
                return Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    if (_line > 1 && t < 1)
                      line(
                        at(_line - 2),
                        11 - 33 * t,
                        .86 - .1 * t,
                        .5 * (1 - t),
                      ),
                    if (_line > 0)
                      line(at(_line - 1), 38 - 27 * t, 1 - .14 * t, 1 - .5 * t),
                    line(at(_line), 66 - 28 * t, 1, t, live: true),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The small glowing blue square beside the newest line.
class _Pixel extends StatelessWidget {
  const _Pixel();

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    margin: const EdgeInsets.only(right: 12),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFDCEFFF), Color(0xFF8CC0FF)],
        stops: [.5, .5],
      ),
      boxShadow: [BoxShadow(color: Color(0xFF5A9DFF), blurRadius: 16)],
    ),
  );
}

/// Every detail at once.
class _Full extends StatelessWidget {
  const _Full(this.app, this.job);
  final App app;
  final Job job;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  '${(job.fraction * 100).floor()}%',
                  style: figures(type(27, Colors.white, 700)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    job.waiting
                        ? 'Waiting for an answer'
                        : job.paused
                        ? 'Paused'
                        : job.lost
                        ? 'Reconnecting'
                        : 'Keeps going on other pages',
                    textAlign: TextAlign.end,
                    style: type(12, _sub),
                  ),
                ),
              ],
            ),
            for (final (label, value) in details(app, job))
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(child: Text(label, style: type(14, _sub))),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: figures(type(14, Colors.white, 600)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      _buttons([
        Btn('Close', tone: Tone.ghost, grow: true, onTap: app.toggleNotch),
        Btn(
          'Cancel transfer',
          tone: Tone.ghost,
          grow: true,
          onTap: () => app.model.cancel(job),
        ),
      ]),
    ],
  );
}
