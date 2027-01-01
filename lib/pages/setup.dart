// Setup: four steps, shown once.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart' hide Card;

import '../app.dart';
import '../icons.dart';
import '../settings.dart';
import '../theme.dart';
import '../ui.dart';
import 'settings.dart';
import 'sheets.dart';

class SetupPage extends StatefulWidget {
  const SetupPage(this.app, {super.key});
  final App app;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  int _step = 0;

  App get app => widget.app;

  Future<void> _next() async {
    // Leaving a text field saves it.
    FocusScope.of(context).unfocus();
    if (_step < 3) return setState(() => _step++);
    final notify = app.settings.notify;
    app.change((s) => s.setupDone = true);
    unawaited(app.services.setBackground(app.settings.background));
    if (notify && !await app.services.requestNotifications()) {
      app.say(
        'Notifications are off',
        'Allow them for NearWire in your system settings.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget title(String text) => Semantics(
      header: true,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: type(30, p.ink, 700),
      ),
    );
    Widget words(String text) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Text(text, textAlign: TextAlign.center, style: type(15, p.sub)),
    );
    const gap = SizedBox(height: 16);
    final body = switch (_step) {
      0 => [
        const _Orbit(),
        gap,
        // One line, as in the design: the type shrinks a little if it must.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: title('Share with anyone nearby'),
        ),
        gap,
        words(
          'Phones and computers, any brand. Tap a device and your files are '
          'on their way.',
        ),
      ],
      1 => [
        Avatar(avatarFor(app.avatar)!, size: 84, emojiSize: 43, kind: app.kind),
        gap,
        title('Pick your icon'),
        gap,
        SizedBox(width: 280, child: NameField(app, center: true)),
        gap,
        AvatarGrid(app, ground: p.background),
        gap,
        KindGrid(app, ground: p.background),
      ],
      2 => [
        title('Where should files go?'),
        gap,
        words('You can change this any time.'),
        gap,
        SaveFolders(app),
      ],
      _ => [
        title('Stay in the loop'),
        gap,
        words('Requests and progress show at the top of the screen.'),
        gap,
        AlertSwitches(app),
      ],
    };
    return ColoredBox(
      color: p.background,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 484),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
              child: Column(
                children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: motion(context, slow),
                      reverseDuration: motion(context, quick),
                      switchInCurve: soft,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: a.drive(
                            Tween(
                              begin: const Offset(.12, 0),
                              end: Offset.zero,
                            ),
                          ),
                          child: child,
                        ),
                      ),
                      child: LayoutBuilder(
                        key: ValueKey(_step),
                        builder: (context, box) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                              minWidth: box.maxWidth,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: body,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    label: 'Step ${_step + 1} of 4',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 4; i++)
                          AnimatedContainer(
                            duration: motion(context, gentle),
                            curve: springy,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _step ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: i == _step ? p.ink : p.fill,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (_step > 0) ...[
                        SizedBox(
                          width: 110,
                          child: Btn(
                            'Back',
                            tone: Tone.quiet,
                            grow: true,
                            tall: 50,
                            onTap: () => setState(() => _step--),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Btn(
                          const [
                            'Get started',
                            'Continue',
                            'Continue',
                            'Start sharing',
                          ][_step],
                          grow: true,
                          tall: 50,
                          onTap: app.model.name == null ? null : _next,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark, wired to four device icons that float gently.
class _Orbit extends StatefulWidget {
  const _Orbit();

  @override
  State<_Orbit> createState() => _OrbitState();
}

class _OrbitState extends State<_Orbit> with TickerProviderStateMixin {
  late final _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _bob = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _draw.value = 1;
      _bob.stop();
    } else {
      if (_draw.value == 0) _draw.forward();
      if (!_bob.isAnimating) _bob.repeat();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const places = [
      (52.0, 58.0, '🦊', DeviceKind.iphone),
      (236.0, 44.0, '🦁', DeviceKind.mac),
      (66.0, 196.0, '🐸', DeviceKind.android),
      (250.0, 190.0, '🦉', DeviceKind.windows),
    ];
    return ExcludeSemantics(
      child: FittedBox(
        child: SizedBox(
          width: 300,
          height: 240,
          child: AnimatedBuilder(
            animation: Listenable.merge([_draw, _bob]),
            builder: (context, _) {
              double pop(double start) =>
                  springy.transform(((_draw.value - start) / .4).clamp(0, 1));
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _Strings(
                        soft.transform((_draw.value / .8).clamp(0, 1)),
                        p.ink,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 98,
                    top: 73,
                    child: Transform.scale(
                      scale: pop(0),
                      child: const Logo(104),
                    ),
                  ),
                  for (final (i, (x, y, emoji, kind)) in places.indexed)
                    Positioned(
                      left: x - 29,
                      top:
                          y -
                          29 +
                          (calm(context)
                              ? 0
                              : sin(_bob.value * 2 * pi + i * 1.6) * 4),
                      child: Transform.scale(
                        scale: pop(.25 + i * .08),
                        child: Avatar(
                          emoji,
                          size: 58,
                          emojiSize: 28,
                          kind: kind,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Strings extends CustomPainter {
  _Strings(this.drawn, this.ink);
  final double drawn;
  final Color ink;

  static final _path = svgPath(
    'M150 125C150 78 52 104 52 58M150 125C150 70 236 92 236 44M150 125C150 176 66 150 66 196M150 125C150 180 250 150 250 190',
  );

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final metric in _path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * drawn), pen);
    }
  }

  @override
  bool shouldRepaint(_Strings old) => old.drawn != drawn || old.ink != ink;
}
