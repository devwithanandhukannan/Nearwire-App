// What sits above every page: requests that need an answer, and the transfer
// in progress.

import 'package:flutter/material.dart';

import '../app.dart';
import '../meter.dart';
import '../model.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';

class RequestLayer extends StatelessWidget {
  const RequestLayer(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final q = app.model.question;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: q == null,
        child: AnimatedSwitcher(
          duration: gentle,
          reverseDuration: quick,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: CurvedAnimation(parent: a, curve: smooth),
            child: ScaleTransition(
              scale: a
                  .drive(CurveTween(curve: spring))
                  .drive(Tween(begin: 1.06, end: 1)),
              child: child,
            ),
          ),
          child: q == null
              ? const SizedBox.expand()
              : ColoredBox(
                  key: ValueKey(q.id),
                  color: const Color(0x99000000),
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: Panel(
                            radius: 28,
                            padding: const EdgeInsets.all(24),
                            child: switch (q) {
                              Offer() => _offer(context, q),
                              Code() => _code(context, q),
                            },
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

  Widget _offer(BuildContext context, Offer offer) {
    final p = Palette.of(context);
    final name = app.model.displayName(offer.peer);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FileIcon(offer.names.firstOrNull ?? '', size: 64),
        const SizedBox(height: 16),
        Text(
          '$name wants to send',
          textAlign: TextAlign.center,
          style: type(20, p.text, 700),
        ),
        const SizedBox(height: 6),
        Text(
          '${describe(offer.names, offer.count)} · ${size(offer.total)}',
          textAlign: TextAlign.center,
          style: type(14, p.muted),
        ),
        // Names only: nothing has reached this device yet.
        if (offer.count > 1) ...[
          const SizedBox(height: 10),
          for (final file in offer.names.take(3))
            Text(
              file,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type(13, p.muted),
            ),
          if (offer.count > 3)
            Text('+${offer.count - 3} more', style: type(13, p.muted, 600)),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Button(
                'Decline',
                tone: Tone.tonal,
                onTap: () => app.model.answer(offer, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Button(
                'Accept',
                onTap: () => app.model.answer(offer, true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _code(BuildContext context, Code q) {
    final p = Palette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_user_outlined, size: 40, color: p.accent),
        const SizedBox(height: 14),
        Text(
          'Pair with ${app.model.displayName(q.peer)}?',
          textAlign: TextAlign.center,
          style: type(20, p.text, 700),
        ),
        const SizedBox(height: 14),
        Text(
          '${q.code.substring(0, 3)} ${q.code.substring(3)}',
          style: type(44, p.text, 700),
        ),
        const SizedBox(height: 8),
        Text(
          'Continue only if the other device shows the same number.',
          textAlign: TextAlign.center,
          style: type(13, p.muted),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Button(
                'No',
                tone: Tone.tonal,
                onTap: () => app.model.answer(q, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Button(
                'Same code',
                onTap: () => app.model.answer(q, true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A floating card that follows the transfer from page to page.
class TransferDock extends StatelessWidget {
  const TransferDock(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final t = app.model.transfer;
    final reaching = app.model.reachingDevice;
    final Widget child = t != null
        ? _transfer(context, t)
        : reaching != null
        ? _reaching(context, reaching)
        : const SizedBox.shrink(key: ValueKey('none'));
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: AnimatedSize(
        duration: gentle,
        curve: smooth,
        alignment: Alignment.bottomCenter,
        child: Swap(alignment: Alignment.bottomCenter, rise: 0.4, child: child),
      ),
    );
  }

  Widget _reaching(BuildContext context, Device d) {
    final p = Palette.of(context);
    return Panel(
      key: const ValueKey('reaching'),
      radius: 24,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator.adaptive(strokeWidth: 2.5),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              'Connecting to ${d.name}…',
              style: type(14, p.text, 600),
            ),
          ),
          Button(
            'Cancel',
            small: true,
            tone: Tone.tonal,
            onTap: app.model.stopReaching,
          ),
        ],
      ),
    );
  }

  Widget _transfer(BuildContext context, Transfer t) {
    final p = Palette.of(context);
    final model = app.model;
    final peer = t.sending && t.fingerprint == null
        ? 'the other device'
        : model.displayName(t.peer);
    final meter = t.meter;
    final left = meter.remaining(t.total);
    final title = t.finished
        ? (t.sending ? 'Sent to $peer' : 'Received from $peer')
        : t.paused
        ? 'Paused'
        : !t.started
        ? 'Waiting for $peer to accept…'
        : t.sending
        ? 'Sending to $peer'
        : 'Receiving from $peer';
    return Panel(
      key: ValueKey(t.finished ? 'finished' : 'moving'),
      radius: 24,
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                t.finished
                    ? Icons.check_circle_rounded
                    : t.sending
                    ? Icons.arrow_circle_up_rounded
                    : Icons.arrow_circle_down_rounded,
                color: t.finished ? good : p.accent,
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(15, p.text, 600),
                    ),
                    Text(
                      '${t.what} · ${size(t.total)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(12, p.muted),
                    ),
                  ],
                ),
              ),
              if (!t.finished)
                Text(
                  '${(t.fraction * 100).floor()}%',
                  style: type(24, p.text, 700),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (t.finished) ...[
            if (meter.average > 0)
              Text(
                '${duration(meter.active)} · average ${speed(meter.average)}'
                ' · peak ${speed(meter.peak)}',
                style: type(12, p.muted),
              ),
            const SizedBox(height: 12),
            Button('Done', onTap: model.done, small: true),
          ] else ...[
            Bar(t.started ? t.fraction : null),
            const SizedBox(height: 10),
            if (meter.history.length > 1) ...[
              SizedBox(
                height: 34,
                child: CustomPaint(painter: Spark(meter.history, p.accent)),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                _figure(
                  p,
                  t.sending ? 'Upload' : 'Download',
                  speed(meter.current),
                ),
                _figure(p, 'Peak', speed(meter.peak)),
                _figure(p, 'Time left', left == null ? '—' : duration(left)),
              ],
            ),
            Text(
              '${size(t.done)} of ${size(t.total)}',
              style: type(12, p.muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Button(
                    'Cancel',
                    tone: Tone.tonal,
                    small: true,
                    onTap: model.cancel,
                  ),
                ),
                if (t.sending) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Button(
                      t.paused ? 'Resume' : 'Pause',
                      small: true,
                      onTap: t.started ? model.togglePause : null,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _figure(Palette p, String label, String value) => Expanded(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: type(11, p.muted, 600)),
          Text(value, style: type(14, p.text, 600)),
        ],
      ),
    ),
  );
}

/// Speed over the last few seconds.
class Spark extends CustomPainter {
  Spark(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final top = values.reduce((a, b) => a > b ? a : b);
    if (top <= 0) return;
    final line = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - size.height * 0.9 * values[i] / top;
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    canvas.drawPath(
      Path.from(line)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = color.withValues(alpha: 0.12),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(Spark old) => true;
}
