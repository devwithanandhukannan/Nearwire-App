// The smart bottom bar: a round left button when needed, a centre pill and a
// round right button. It has one job at a time.

import 'package:flutter/material.dart';

import 'app.dart';
import 'icons.dart';
import 'model.dart';
import 'theme.dart';
import 'ui.dart';

const _glyphs = <Section, Glyph>{
  Section.home: Glyph.home,
  Section.files: Glyph.files,
  Section.activity: Glyph.activity,
  Section.settings: Glyph.settings,
};

class Dock extends StatelessWidget {
  const Dock(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final mode = app.barMode;
    final width = MediaQuery.sizeOf(context).width;
    final gap = width <= 380 ? 6.0 : 8.0;
    // What is left for the pill between two round buttons and the margins.
    final room = width - 24 - 56 - gap - (mode == BarMode.tabs ? 0 : 56 + gap);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mode != BarMode.tabs) ...[_Menu(app), SizedBox(width: gap)],
        // Flexible: the spring must not push past the round buttons.
        Flexible(
          child: Frost(
            child: Grow(
              duration: motion(context, const Duration(milliseconds: 480)),
              curve: springy,
              child: SizedBox(
                height: 56,
                child: AnimatedSwitcher(
                  duration: motion(context, const Duration(milliseconds: 380)),
                  reverseDuration: motion(
                    context,
                    const Duration(milliseconds: 100),
                  ),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: CurvedAnimation(parent: a, curve: soft),
                    child: SlideTransition(
                      position: a
                          .drive(CurveTween(curve: soft))
                          .drive(
                            Tween(
                              begin: const Offset(0, .25),
                              end: Offset.zero,
                            ),
                          ),
                      child: child,
                    ),
                  ),
                  // Leaving content must not hold the pill at its old width.
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.center,
                    children: [
                      for (final old in previous)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: OverflowBox(
                                maxWidth: double.infinity,
                                child: old,
                              ),
                            ),
                          ),
                        ),
                      ?current,
                    ],
                  ),
                  child: ConstrainedBox(
                    key: ValueKey(mode),
                    constraints: BoxConstraints(maxWidth: room),
                    child: switch (mode) {
                      BarMode.tabs => _Tabs(app, room),
                      BarMode.to => _To(app),
                      BarMode.ready => _Ready(app),
                      BarMode.got => _Got(app),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: gap),
        _Right(app),
      ],
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs(this.app, this.room);
  final App app;
  final double room;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fresh = app.settings.fresh.length;
    final tight = room < 260;
    return Padding(
      padding: const EdgeInsets.all(5),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final page in Section.values)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Press(
                  label: page == Section.files && fresh > 0
                      ? '${page.label}, $fresh new'
                      : page.label,
                  selected: app.page == page,
                  onTap: () => app.openTab(page),
                  scale: .9,
                  child: AnimatedContainer(
                    duration: motion(context, gentle),
                    curve: soft,
                    height: 46,
                    constraints: const BoxConstraints(minWidth: 44),
                    padding: EdgeInsets.symmetric(
                      horizontal: app.page == page ? (tight ? 11 : 15) : 12,
                    ),
                    decoration: BoxDecoration(
                      color: app.page == page
                          ? p.ink.withValues(alpha: p.dark ? .14 : .09)
                          : p.ink.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(23),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Ic(
                              _glyphs[page]!,
                              color: p.ink,
                              filled: page == Section.home && app.page == page,
                            ),
                            if (page == Section.files && fresh > 0)
                              const Positioned(
                                right: -4,
                                top: -4,
                                child: Dot(),
                              ),
                          ],
                        ),
                        Grow(
                          duration: motion(context, gentle),
                          curve: soft,
                          child: app.page == page
                              ? Padding(
                                  padding: const EdgeInsets.only(left: 7),
                                  child: Text(
                                    page.label,
                                    style: type(14, p.ink, 600),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _To extends StatelessWidget {
  const _To(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final devices = app.model.nearby;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (width > 380)
            Padding(
              padding: EdgeInsets.fromLTRB(narrow(context) ? 9 : 12, 0, 6, 0),
              child: Text(
                narrow(context) ? 'To' : 'Send to',
                style: type(14, p.ink, 600),
              ),
            ),
          if (devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text('No one nearby yet', style: type(13, p.sub)),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final d in devices)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Press(
                          label: 'Send to ${d.name}, ${d.kind.long}',
                          tooltip: d.name,
                          scale: .88,
                          onTap: app.model.jobFor(d.fingerprint) == null
                              ? () => app.tap(d)
                              : null,
                          child: Opacity(
                            opacity: app.model.jobFor(d.fingerprint) == null
                                ? 1
                                : .35,
                            child: Avatar(
                              d.emoji,
                              size: 44,
                              emojiSize: 23,
                              color: app.joining == d.fingerprint
                                  ? blue
                                  : p.fill,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final device = app.linked!;
    final seconds = app.estimate(device);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Press(
            label: 'Send to someone else, now ${device.name}',
            tooltip: 'Change',
            onTap: app.changeDevice,
            child: Avatar(device.emoji, size: 44, emojiSize: 23, color: p.fill),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: _Two(
              count(app.model.picked.length, 'file'),
              '${size(app.model.pickedBytes)}'
              '${seconds == null ? '' : ', ${clock(seconds)}'}',
            ),
          ),
          const SizedBox(width: 10),
          Btn('Send', onTap: app.send),
        ],
      ),
    );
  }
}

class _Got extends StatelessWidget {
  const _Got(this.app);
  final App app;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 2),
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(color: blue, shape: BoxShape.circle),
          child: const Center(
            child: Ic(Glyph.tick, size: 18, color: Colors.white),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(child: _Two(count(app.got ?? 0, 'file'), 'Saved')),
        const SizedBox(width: 10),
        Btn('Open', onTap: () => app.openTab(Section.files)),
      ],
    ),
  );
}

class _Two extends StatelessWidget {
  const _Two(this.top, this.bottom);
  final String top, bottom;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          top,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type(14, p.ink, 600),
        ),
        Text(
          bottom,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: figures(type(12, p.sub)),
        ),
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Press(
      label: app.settings.fresh.isEmpty ? 'Show menu' : 'Show menu, new files',
      onTap: app.showMenu,
      scale: .88,
      child: Frost(
        child: SizedBox.square(
          dimension: 56,
          child: Stack(
            children: [
              Center(child: Ic(Glyph.menu, color: p.ink)),
              if (app.settings.fresh.isNotEmpty)
                const Positioned(right: 13, top: 13, child: Dot()),
            ],
          ),
        ),
      ),
    );
  }
}

/// The plus, or the way back to what the tabs are hiding.
class _Right extends StatelessWidget {
  const _Right(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final job = app.mainJob;
    final picked = app.model.picked.length;
    final back =
        app.barMode == BarMode.tabs &&
        app.waitingElsewhere &&
        (job != null || picked > 0);
    final Widget child;
    final String label;
    final VoidCallback onTap;
    VoidCallback? onLong;
    if (!back) {
      label = 'Add files to send';
      onTap = app.addFiles;
      // Folders, on computers: press and hold, or right-click.
      if (app.services.desktop) onLong = app.addFolder;
      child = _disc(
        const ValueKey('add'),
        plusRed,
        const Ic(Glyph.plus, size: 23, color: Colors.white),
        plusRed.withValues(alpha: .3),
      );
    } else if (job != null) {
      label = 'Show the current transfer';
      onTap = app.resume;
      child = SizedBox.square(
        key: const ValueKey('job'),
        dimension: 56,
        child: CustomPaint(
          painter: _Ring(job.waiting ? 0 : job.fraction, p.fill),
          child: Center(
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(
                job.waiting ? '…' : '${(job.fraction * 100).floor()}%',
                style: figures(type(13, p.ink, 600)),
              ),
            ),
          ),
        ),
      );
    } else {
      label = 'Back to ${count(picked, 'picked file')}';
      onTap = app.resume;
      child = _disc(
        const ValueKey('files'),
        blueTile,
        Text('$picked', style: type(18, Colors.white, 600)),
        blueTile.withValues(alpha: .3),
      );
    }
    return Press(
      label: label,
      onTap: onTap,
      onLongPress: onLong,
      scale: .88,
      child: AnimatedSwitcher(
        duration: motion(context, gentle),
        switchInCurve: springy,
        transitionBuilder: (child, a) =>
            ScaleTransition(scale: a, child: child),
        child: child,
      ),
    );
  }

  Widget _disc(Key key, Color color, Widget child, Color shadow) => Container(
    key: key,
    width: 56,
    height: 56,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: shadow, blurRadius: 28, offset: const Offset(0, 12)),
      ],
    ),
    child: Center(child: child),
  );
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.rest);
  final double value;
  final Color rest;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(rect, Paint()..color = rest);
    canvas.drawArc(
      rect,
      -1.5707963,
      value * 6.2831853,
      true,
      Paint()..color = blue,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value || old.rest != rest;
}
