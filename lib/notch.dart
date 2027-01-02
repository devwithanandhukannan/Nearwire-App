// The live island: a black capsule floating at the top centre. It asks, reports
// and counts along while files move.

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
        app.expanded ? _Full(app, job) : _Compact(app, job),
      ),
      _ => (const ValueKey('none'), null),
    };
    // A capsule that floats clear of the edge and of the status bar.
    final gap = content == null ? 0.0 : top + (top > 0 ? 4 : 12);
    return Semantics(
      container: true,
      liveRegion: q != null || app.finished != null || app.note != null,
      child: _Measure(
        onChange: (value) => WidgetsBinding.instance.addPostFrameCallback(
          (_) => height.value = value,
        ),
        child: Padding(
          padding: EdgeInsets.only(top: gap),
          child: DecoratedBox(
            decoration: content == null
                ? const BoxDecoration()
                : BoxDecoration(
                    color: notchBlack,
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(color: const Color(0x1FFFFFFF)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Grow(
                duration: motion(context, slow),
                curve: springy,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: width,
                  child: content == null
                      ? const SizedBox()
                      : ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: screen.height - gap - 16,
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

/// Who, how fast, how long and how far, at a glance.
class _Compact extends StatelessWidget {
  const _Compact(this.app, this.job);
  final App app;
  final Job job;

  @override
  Widget build(BuildContext context) {
    final bits = app.settings.bits;
    final status = job.waiting
        ? 'Waiting for an answer'
        : job.paused
        ? 'Paused'
        : job.lost
        ? 'Reconnecting'
        : !job.meter.ready
        ? 'Starting'
        : '${rate(job.meter.now, bits: bits)} ${unit(bits: bits)} · '
              '${clock(job.meter.left)} left';
    return Semantics(
      button: true,
      label: 'Show transfer details',
      onTap: app.toggleNotch,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: app.toggleNotch,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _face(app, job.peer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${job.sending ? 'Sending to' : 'Receiving from'} '
                            '${app.model.displayName(job.peer)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(14, Colors.white, 600),
                          ),
                          Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: figures(type(12, _sub)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${(job.fraction * 100).floor()}%',
                      style: figures(type(22, Colors.white, 700)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: job.fraction.toDouble()),
                      duration: motion(context, slow),
                      curve: soft,
                      builder: (context, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 5,
                        color: blue,
                        backgroundColor: const Color(0xFF2A2A2E),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
