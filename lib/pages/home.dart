// Home: who is nearby, what is picked or moving, and the tiles below.

import 'dart:math';

import 'package:flutter/material.dart';

import '../app.dart';
import '../depth.dart';
import '../file_icon.dart';
import '../folder.dart';
import '../icons.dart';
import '../library.dart';
import '../model.dart';
import '../settings.dart';
import '../sharing.dart';
import '../theme.dart';
import '../tree.dart';
import '../ui.dart';
import 'page.dart';
import 'sheets.dart';

class HomePage extends StatefulWidget {
  const HomePage(this.app, {super.key});
  final App app;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scroll = ScrollController();
  int _jobs = 0;

  @override
  void didUpdateWidget(HomePage old) {
    super.didUpdateWidget(old);
    // A new transfer brings its scene into view.
    final jobs = widget.app.model.jobs.length;
    if (jobs > _jobs && _scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 450),
        curve: soft,
      );
    }
    _jobs = jobs;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  (String, String) _titles(App app) {
    final model = app.model;
    final job = app.mainJob;
    final n = model.picked.length;
    if (job != null && !app.peek) {
      final name = model.displayName(job.peer);
      final title = job.waiting
          ? 'Waiting for a yes'
          : job.lost
          ? 'Reconnecting'
          : job.paused
          ? 'Paused'
          : job.sending
          ? 'On its way'
          : 'Coming to you';
      return (
        title,
        job.waiting
            ? '$name needs to accept'
            : '${job.sending ? 'To' : 'From'} $name',
      );
    }
    final connecting = model.connecting;
    if (app.joining != null || connecting != null) {
      return (
        'Connecting',
        connecting == null
            ? 'Making a secure link'
            : 'Compare the number with ${connecting.name}',
      );
    }
    final linked = app.linked;
    if (linked != null) {
      return n > 0
          ? ('Ready to send', 'To ${linked.name}')
          : ('Connected', linked.name);
    }
    if (n > 0) return ('Who is it for?', 'Tap a device');
    return (
      'Nearby',
      model.nearby.isEmpty ? 'Looking for devices' : 'Tap a device to connect',
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final p = Palette.of(context);
    final low = narrow(context);
    final job = app.mainJob;
    final sharing = job != null && !app.peek;
    final (title, subtitle) = _titles(app);
    final stage = sharing ? (low ? 244.0 : 252.0) : (low ? 350.0 : 312.0);
    final notch = NotchRoom.of(context);
    final hero = Column(
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: type(low ? 28 : 32, p.ink, 700),
          ),
        ),
        const SizedBox(height: 4),
        Text(subtitle, textAlign: TextAlign.center, style: type(14, p.sub)),
        const SizedBox(height: 12),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Grow(
              duration: motion(context, slow),
              curve: soft,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              child: AnimatedSwitcher(
                duration: motion(context, gentle),
                switchInCurve: soft,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: ScaleTransition(
                    scale: Tween(begin: .86, end: 1.0).animate(a),
                    child: child,
                  ),
                ),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.none,
                  children: [
                    for (final old in previous)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(child: old),
                      ),
                    ?current,
                  ],
                ),
                child: sharing
                    ? SharingScene(
                        app,
                        job,
                        key: ValueKey(job.serial),
                        height: stage,
                      )
                    : SizedBox(
                        key: const ValueKey('tree'),
                        height: stage,
                        child: DeviceTree(app, height: stage),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
    return PageFrame(
      controller: _scroll,
      home: true,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Semantics(
                header: true,
                label: 'NearWire',
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Mark(22, color: p.ink),
                    const SizedBox(width: 7),
                    Text('NearWire', style: type(16, p.ink, 700)),
                  ],
                ),
              ),
              const Spacer(),
              Round(
                Glyph.qr,
                label: 'Connect with a code',
                onTap: () => showCodeSheet(context, app),
              ),
            ],
          ),
        ),
        // On wide screens the notch hangs between the logo and the button.
        if (!low) SizedBox(height: max(0, notch - 70)),
        // Layers move at different speeds while scrolling.
        AnimatedBuilder(
          animation: _scroll,
          builder: (context, child) {
            final y = _scroll.hasClients && !calm(context)
                ? max(0.0, _scroll.offset)
                : 0.0;
            if (y == 0) return child!;
            final scale = max(.8, 1 - y / 2100);
            return Opacity(
              opacity: (1 - y / 330).clamp(0, 1),
              child: Transform(
                alignment: const Alignment(0, -.4),
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 1 / 1100)
                  ..translateByDouble(0, y * .2, 0, 1)
                  ..rotateX(-min(16, y / 24) * pi / 180)
                  ..scaleByDouble(scale, scale, 1, 1),
                child: child,
              ),
            );
          },
          child: hero,
        ),
        _Tray(app),
        const SizedBox(height: 24),
        Bento(app),
      ],
    );
  }
}

/// Under the tree: what is picked, or how the transfer is going. Nothing when
/// neither.
class _Tray extends StatelessWidget {
  const _Tray(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final job = app.mainJob;
    final connecting = app.model.connecting;
    final Widget child;
    if (job != null && !app.peek) {
      child = _Progress(app, job);
    } else {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (app.model.picked.isNotEmpty) _Picks(app),
          if (connecting != null)
            LinkText('Stop connecting', onTap: app.model.stopConnecting),
          if (job != null)
            LinkText('Back to the current transfer', onTap: app.togglePeek),
        ],
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Grow(
          duration: motion(context, gentle),
          curve: soft,
          alignment: Alignment.topCenter,
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

class _Picks extends StatelessWidget {
  const _Picks(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Row(
        children: [
          for (final f in app.model.picked)
            SizedBox(
              key: ValueKey(f.path),
              width: 61,
              height: 66,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 2,
                    top: 8,
                    child: Tooltip(
                      message: f.name,
                      child: Semantics(
                        label: f.name,
                        child: FileIcon(f.name, width: 46, folder: f.folder),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: -6,
                    child: Press(
                      label: 'Remove ${f.name}',
                      onTap: () => app.model.remove(f),
                      // A small circle with a full-size touch area.
                      child: SizedBox.square(
                        dimension: 32,
                        child: Center(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: p.ink,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.background, width: 2),
                            ),
                            child: Center(
                              child: Ic(
                                Glyph.close,
                                size: 11,
                                color: p.background,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.app, this.job);
  final App app;
  final Job job;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: type(15, p.ink, 600),
                  ),
                  Text(
                    '${size(job.done)} of ${size(job.total)}',
                    style: figures(type(12, p.sub)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text.rich(
              TextSpan(
                text: '${(job.fraction * 100).floor()}',
                style: figures(type(36, p.ink, 700)),
                children: [TextSpan(text: '%', style: type(18, p.sub, 700))],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Track(job.waiting ? null : job.fraction),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Btn(
                'Cancel',
                tone: Tone.quiet,
                grow: true,
                onTap: () => app.model.cancel(job),
              ),
            ),
            // Only the sending side can pause.
            if (job.sending) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Btn(
                  job.paused ? 'Resume' : 'Pause',
                  grow: true,
                  onTap: job.waiting ? null : () => app.model.togglePause(job),
                ),
              ),
            ],
          ],
        ),
        Center(
          child: LinkText('Share with someone else too', onTap: app.togglePeek),
        ),
      ],
    );
  }
}

/// 10 tall. With no value it sweeps from side to side.
class Track extends StatefulWidget {
  const Track(this.value, {super.key});
  final double? value;

  @override
  State<Track> createState() => _TrackState();
}

class _TrackState extends State<Track> with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(Track old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    if (widget.value == null && !calm(context)) {
      if (!_sweep.isAnimating) _sweep.repeat(reverse: true);
    } else {
      _sweep.stop();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final value = widget.value;
    return Semantics(
      label: 'Transfer progress',
      value: value == null ? 'waiting' : '${(value * 100).floor()}%',
      child: Container(
        height: 10,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.fill,
          borderRadius: BorderRadius.circular(5),
        ),
        child: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: _sweep,
            builder: (context, _) => Stack(
              children: [
                AnimatedPositioned(
                  duration: value == null
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  left: value == null
                      ? Curves.easeInOut.transform(_sweep.value) *
                            box.maxWidth *
                            .7
                      : 0,
                  width: box.maxWidth * (value ?? .3),
                  top: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: blue,
                      borderRadius: BorderRadius.circular(5),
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

/// The colours of the storage bar.
Color categoryColor(Category c, Palette p) => switch (c) {
  Category.photos => const Color(0xFFA9D2FA),
  Category.videos => const Color(0xFFEB9DC0),
  Category.documents => const Color(0xFFF5C9DC),
  Category.audio => const Color(0xFFBDA5D8),
  Category.other => p.other,
};

/// The tiles: speed, free space, save folder, last received and storage.
class Bento extends StatelessWidget {
  const Bento(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > narrowWidth - 40;
        final height = wide ? 172.0 : 150.0;
        final gap = wide ? 12.0 : 10.0;
        Widget row(List<(Widget, int)> tiles, {bool even = true}) {
          final content = Row(
            crossAxisAlignment: even
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.start,
            children: [
              for (final (i, (tile, flex)) in tiles.indexed) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  flex: flex,
                  child: Rise(child: tile),
                ),
              ],
            ],
          );
          return even ? SizedBox(height: height, child: content) : content;
        }

        final speed = _Speed(app);
        final free = _Free(app);
        final save = _Saves(app);
        final last = _Last(app);
        final storage = _Storage(app);
        return Column(
          children: [
            if (wide) ...[
              row([(speed, 2), (free, 1), (save, 1)]),
              SizedBox(height: gap),
              row([(last, 1), (storage, 1)], even: false),
            ] else ...[
              row([(speed, 1)]),
              SizedBox(height: gap),
              row([(free, 1), (save, 1)]),
              SizedBox(height: gap),
              row([(last, 1)]),
              SizedBox(height: gap),
              row([(storage, 1)], even: false),
            ],
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.child,
    this.color,
    this.padded = true,
    this.onTap,
    this.label,
    this.corner = false,
  });

  final Widget child;
  final Color? color;
  final bool padded, corner;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final low = narrow(context);
    final radius = low ? 24.0 : 26.0;
    Widget tile = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: color ?? p.card,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Padding(
              padding: EdgeInsets.all(padded ? (low ? 16 : 18) : 0),
              child: child,
            ),
            if (corner)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: p.background,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(22),
                    ),
                  ),
                  child: Center(child: Ic(Glyph.out, color: p.ink)),
                ),
              ),
          ],
        ),
      ),
    );
    if (onTap == null) return tile;
    return Press(
      onTap: onTap,
      label: label,
      radius: radius,
      scale: .97,
      child: tile,
    );
  }
}

class _Speed extends StatelessWidget {
  const _Speed(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final model = app.model;
    final bits = app.settings.bits;
    final live = model.jobs.where((j) => j.started && !j.paused);
    final up = live
        .where((j) => j.sending)
        .fold(0.0, (a, j) => a + j.meter.now);
    final down = live
        .where((j) => !j.sending)
        .fold(0.0, (a, j) => a + j.meter.now);
    final done = model.history.where((r) => r.ok);
    final peak = model.jobs.isNotEmpty
        ? model.jobs.fold(0.0, (a, j) => max(a, j.meter.peak))
        : done.fold(0.0, (a, r) => max(a, r.peak > 0 ? r.peak : r.average));
    final soft = type(12, Colors.white.withValues(alpha: .78));
    Widget pair(String label, double v) => Text.rich(
      TextSpan(
        text: '$label ',
        style: soft,
        children: [
          TextSpan(
            text: rate(v, bits: bits),
            style: figures(type(14, Colors.white, 600)),
          ),
        ],
      ),
    );
    return _Tile(
      color: speedTile,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(live.isEmpty ? 'Fastest so far' : 'Live speed', style: soft),
              Text(unit(bits: bits), style: soft),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                Text(
                  rate(live.isEmpty ? peak : up + down, bits: bits),
                  style: figures(
                    type(narrow(context) ? 58 : 64, Colors.white, 700),
                  ).copyWith(height: 1),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: CustomPaint(
                    size: const Size(double.infinity, 38),
                    painter: _Line(List.of(model.samples)),
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              pair('Upload', up),
              pair('Download', down),
              pair('Peak', peak),
            ],
          ),
        ],
      ),
    );
  }
}

/// The last 80 speed readings, newest at the right.
class _Line extends CustomPainter {
  _Line(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final top = max(20e6, values.reduce(max)) * 1.1;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width - (values.length - 1 - i) * size.width / 79;
      final y = size.height - 2 - values[i] / top * (size.height - 4);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF5AA5FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Line old) => true;
}

/// Free space as liquid that keeps moving.
class _Free extends StatefulWidget {
  const _Free(this.app);
  final App app;

  @override
  State<_Free> createState() => _FreeState();
}

class _FreeState extends State<_Free> with SingleTickerProviderStateMixin {
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    calm(context) ? _flow.stop() : _flow.repeat();
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final space = widget.app.model.space;
    final known = space != null && space.total > 0;
    final share = known ? space.free / space.total : null;
    final text = space == null
        ? '–'
        : share == null
        ? size(space.free)
        : '${(share * 100).round()}%';
    return Semantics(
      label: 'Free space $text',
      excludeSemantics: true,
      child: _Tile(
        padded: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _Wave(_flow, share ?? .5, p.liquid)),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Free space',
                  style: type(12, p.ink.withValues(alpha: .78)),
                ),
                Text(text, style: figures(type(24, p.ink, 700))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Wave extends CustomPainter {
  _Wave(this.flow, this.level, this.color) : super(repaint: flow);
  final Animation<double> flow;
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Never empty and never over the text entirely.
    final top = size.height * (1 - (.12 + level * .82));
    final w = size.width;
    final path = Path()..moveTo(-flow.value * w, top + 8);
    var x = -flow.value * w;
    for (var i = 0; x < w; i++, x += w / 2) {
      path.cubicTo(
        x + w / 6,
        top + (i.isEven ? -2 : 18),
        x + w / 3,
        top + (i.isEven ? -2 : 18),
        x + w / 2,
        top + 8,
      );
    }
    path
      ..lineTo(x, size.height)
      ..lineTo(-w, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Wave old) => old.level != level || old.color != color;
}

class _Saves extends StatelessWidget {
  const _Saves(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final name = app.settings.sort
        ? 'Sorted by type'
        : app.folderName(app.root);
    return _Tile(
      corner: true,
      label: 'Saves to $name. Change',
      onTap: () => pickSaveFolder(context, app),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GlassFolder(
            width: 45,
            papers: [
              for (final f in matching(app.files).take(3)) fileColor(f.name),
            ],
          ),
          Text('Saves to', style: type(12, p.ink.withValues(alpha: .78))),
          Padding(
            padding: const EdgeInsets.only(right: 30),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type(15, p.ink, 700, 0),
            ),
          ),
        ],
      ),
    );
  }
}

class _Last extends StatelessWidget {
  const _Last(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final last = app.model.history.where((r) => r.ok && !r.sending).firstOrNull;
    final fresh = app.settings.fresh.length;
    final soft = Colors.white.withValues(alpha: .82);
    final picture = unpackPicture(last?.picture).avatar;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: narrow(context) ? 150 : 172),
      child: _Tile(
        color: blueTile,
        corner: last != null,
        label: last == null
            ? 'Nothing received yet. Open files'
            : 'Last received ${count(last.count, 'file')} from ${last.peer}. Open files',
        onTap: () => app.openTab(Section.files),
        child: SizedBox(
          height: (narrow(context) ? 150 : 172) - 36,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    last == null ? 'Nothing received yet' : 'Last received',
                    style: type(12, soft),
                  ),
                  if (fresh > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '$fresh new',
                        style: type(12, const Color(0xFF1B47B4), 600),
                      ),
                    ),
                ],
              ),
              if (last != null)
                Padding(
                  padding: const EdgeInsets.only(right: 36),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              count(last.count, 'file'),
                              style: type(24, Colors.white, 700),
                            ),
                            Text(
                              '${last.peer}, ${size(last.bytes)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(12, soft),
                            ),
                          ],
                        ),
                      ),
                      Avatar(
                        avatarFor(picture) ?? '📁',
                        size: 66,
                        emojiSize: 36,
                        color: Colors.white.withValues(alpha: .16),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Storage extends StatelessWidget {
  const _Storage(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final sums = totals(app.files);
    final all = sums.values.fold(0, (a, b) => a + b);
    final shown = [
      for (final c in const [
        Category.photos,
        Category.documents,
        Category.videos,
        Category.audio,
        Category.other,
      ])
        if (sums[c]! > 0) c,
    ];
    return _Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Storage', style: type(15, p.ink, 700, 0)),
              Text(size(all), style: figures(type(12, p.sub))),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            height: 18,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.fill,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                for (final (i, c) in shown.indexed) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    // A small share still shows.
                    flex: 20 + (sums[c]! / all * 1000).round(),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: categoryColor(c, p),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Files you receive show up here.',
                style: type(13, p.sub),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                final column = (box.maxWidth - 14) / 2;
                return Wrap(
                  spacing: 14,
                  children: [
                    for (final c in shown)
                      SizedBox(
                        width: column,
                        child: Press(
                          label: '${c.label}, ${size(sums[c]!)}',
                          onTap: () => app.showCategory(c),
                          radius: 8,
                          child: SizedBox(
                            height: 36,
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: categoryColor(c, p),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    c.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(13, p.ink),
                                  ),
                                ),
                                Text(
                                  size(sums[c]!),
                                  style: figures(type(12, p.sub)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
