import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import 'model.dart';
import 'motion.dart';
import 'profile.dart';
import 'theme.dart';

/// One wire, drawn as an N, joining two devices.
class Logo extends StatelessWidget {
  const Logo(this.palette, {super.key, this.size = 30});
  final Palette palette;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _LogoPainter(palette.background != morning)),
  );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.tile);
  final bool tile;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    if (tile) {
      canvas.drawRRect(
        RRect.fromLTRBR(0, 0, 100, 100, const Radius.circular(24)),
        Paint()..color = morning,
      );
    }
    final path = Path()
      ..moveTo(28, 74)
      ..lineTo(28, 42)
      ..cubicTo(28, 18, 50, 24, 50, 50)
      ..cubicTo(50, 76, 72, 82, 72, 58)
      ..lineTo(72, 26);
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round,
    );
    for (final end in const [Offset(28, 74), Offset(72, 26)]) {
      canvas.drawCircle(end, 10.5, Paint()..color = wire);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.tile != tile;
}

class Pill extends StatelessWidget {
  const Pill(this.label, this.palette, {super.key, this.icon, this.onTap});
  final String label;
  final Palette palette;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    child: AnimatedContainer(
      duration: slow,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: ShapeDecoration(
        color: palette.circle,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: palette.onBackground),
            const SizedBox(width: 8),
          ],
          Text(label, style: display(14, palette.onBackground, 700)),
        ],
      ),
    ),
  );
}

/// The wide rounded button at the bottom of the card.
class BigButton extends StatelessWidget {
  const BigButton(
    this.label,
    this.palette, {
    super.key,
    required this.onTap,
    this.quiet = false,
    this.icon,
  });

  final String label;
  final Palette palette;
  final VoidCallback? onTap;
  final bool quiet;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final text = quiet ? palette.onSheet : palette.onPrimary;
    return Press(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedOpacity(
        duration: quick,
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          height: 56,
          decoration: ShapeDecoration(
            color: quiet ? palette.soft : palette.primary,
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: text),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: display(16, text, 700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SendReceive extends StatelessWidget {
  const SendReceive(
    this.palette, {
    super.key,
    required this.receive,
    required this.onChanged,
  });

  final Palette palette;
  final bool receive;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    padding: const EdgeInsets.all(5),
    decoration: ShapeDecoration(
      color: palette.soft,
      shape: const StadiumBorder(),
    ),
    child: Stack(
      children: [
        AnimatedAlign(
          alignment: receive ? Alignment.centerRight : Alignment.centerLeft,
          duration: gentle,
          curve: spring,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: palette.primary,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final side in const [false, true])
              Expanded(
                child: Press(
                  onTap: () => onChanged(side),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: quick,
                      style: display(
                        15,
                        side == receive ? palette.onPrimary : palette.onSheet,
                        700,
                      ),
                      child: Text(side ? 'Receive' : 'Send'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// A square preview of one picked item.
class Tile extends StatelessWidget {
  const Tile(this.item, this.palette, {super.key, this.onRemove});
  final Picked item;
  final Palette palette;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final Widget fallback = ColoredBox(
      color: palette.soft,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            item.folder
                ? Icons.folder_outlined
                : Icons.insert_drive_file_outlined,
            color: palette.onSheet,
          ),
          if (!item.folder && extension(item.path).isNotEmpty)
            Text(
              extension(item.path).toUpperCase(),
              maxLines: 1,
              style: body(10, palette.muted, 700),
            ),
        ],
      ),
    );
    return Tooltip(
      message: '${baseName(item.path)} · tap to remove',
      child: Press(
        onTap: onRemove,
        scale: 0.9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox.square(
            dimension: 68,
            child: isImage(item.path)
                ? Image.file(
                    File(item.path),
                    fit: BoxFit.cover,
                    cacheWidth: 204,
                    errorBuilder: (_, _, _) => fallback,
                  )
                : fallback,
          ),
        ),
      ),
    );
  }
}

/// How a device circle looks.
enum Look { normal, faded, active, done }

class Node {
  const Node(this.device, this.look);
  final Device device;
  final Look look;
}

IconData _iconFor(Kind kind) => switch (kind) {
  Kind.phone => Icons.smartphone_outlined,
  Kind.tablet => Icons.tablet_outlined,
  Kind.laptop => Icons.laptop_outlined,
};

class _Circle extends StatelessWidget {
  const _Circle(this.node, this.palette, this.size);
  final Node node;
  final Palette palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    final lit = node.look == Look.active || node.look == Look.done;
    return AnimatedContainer(
      duration: gentle,
      curve: smooth,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: lit
            ? wire
            : palette.circle.withValues(
                alpha: node.look == Look.faded ? 0.45 : 1,
              ),
      ),
      alignment: Alignment.center,
      // The tick springs in when the files have arrived.
      child: AnimatedSwitcher(
        duration: slow,
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation.drive(CurveTween(curve: spring)),
          child: child,
        ),
        child: node.look != Look.done && avatarFor(node.device.avatar) != null
            ? Opacity(
                opacity: node.look == Look.faded ? 0.45 : 1,
                child: Text(
                  avatarFor(node.device.avatar)!,
                  style: TextStyle(fontSize: size * 0.46),
                ),
              )
            : Icon(
                node.look == Look.done
                    ? Icons.check_rounded
                    : _iconFor(kindOf(node.device.name)),
                key: ValueKey(node.look == Look.done),
                size: size * 0.38,
                color: lit
                    ? Colors.white
                    : palette.onBackground.withValues(
                        alpha: node.look == Look.faded ? 0.45 : 1,
                      ),
              ),
      ),
    );
  }
}

class _Wires extends CustomPainter {
  _Wires(this.paths, this.looks, this.palette, this.progress, this.reverse);
  final List<Path> paths;
  final List<Look> looks;
  final Palette palette;

  /// How much of the active wire is filled.
  final double progress;

  /// Fill from the far end of the path (the shared point) to the device.
  final bool reverse;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (var i = 0; i < paths.length; i++) {
      // Once one wire is chosen, the black lines step back.
      final chosen = looks.any((l) => l == Look.active || l == Look.done);
      stroke.color = palette.line.withValues(alpha: chosen ? 0.25 : 1);
      canvas.drawPath(paths[i], stroke);
    }
    for (var i = 0; i < paths.length; i++) {
      if (looks[i] != Look.active && looks[i] != Look.done) continue;
      final blue = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = wire;
      for (final m in paths[i].computeMetrics()) {
        final part = m.length * progress.clamp(0, 1);
        if (part <= 0) continue;
        canvas.drawPath(
          reverse
              ? m.extractPath(m.length - part, m.length)
              : m.extractPath(0, part),
          blue,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Wires old) => true;
}

/// Wires whose blue part glides between progress reports.
class _WireLayer extends StatelessWidget {
  const _WireLayer(
    this.paths,
    this.looks,
    this.palette,
    this.progress,
    this.reverse,
  );
  final List<Path> paths;
  final List<Look> looks;
  final Palette palette;
  final double progress;
  final bool reverse;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: progress),
    duration: gentle,
    curve: smooth,
    builder: (_, value, _) =>
        CustomPaint(painter: _Wires(paths, looks, palette, value, reverse)),
  );
}

/// Phone layout: circles in an arc, wires joining at the bottom.
class Fan extends StatelessWidget {
  const Fan(
    this.nodes,
    this.palette, {
    super.key,
    required this.onTap,
    required this.onLongPress,
    this.progress = 0,
    this.sending = true,
  });

  final List<Node> nodes;
  final Palette palette;
  final ValueChanged<Device> onTap, onLongPress;
  final double progress;
  final bool sending;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final height = box.maxHeight;
      final shown = max(1, min(nodes.length, 4));
      final slot = min(140.0, box.maxWidth / shown);
      final width = max(box.maxWidth, slot * nodes.length);
      final circle = min(min(88.0, slot - 14), max(44.0, height * 0.3));
      final left = (width - slot * nodes.length) / 2;
      final low = max(0.0, height - circle - 24 - max(60.0, height * 0.34));
      final tops = <double>[];
      final paths = <Path>[];
      for (var i = 0; i < nodes.length; i++) {
        // Odd counts raise the middle one, as in a little tree.
        final raised = nodes.length.isOdd
            ? (i - nodes.length ~/ 2).isEven
            : false;
        final top = raised ? max(0.0, low - circle * 0.75) : low;
        tops.add(top);
        final x = left + slot * i + slot / 2;
        final from = top + 24 + circle;
        final middle = (height - from) / 2;
        paths.add(
          Path()
            ..moveTo(x, from)
            ..cubicTo(
              x,
              from + middle,
              width / 2,
              height - middle,
              width / 2,
              height,
            ),
        );
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: _WireLayer(
                  paths,
                  [for (final n in nodes) n.look],
                  palette,
                  progress,
                  sending,
                ),
              ),
              for (var i = 0; i < nodes.length; i++)
                Positioned(
                  left: left + slot * i,
                  top: tops[i],
                  width: slot,
                  child: Press(
                    onTap: () => onTap(nodes[i].device),
                    onLongPress: () => onLongPress(nodes[i].device),
                    scale: 0.92,
                    child: Column(
                      children: [
                        SizedBox(
                          height: 24,
                          child: Text(
                            nodes[i].device.name,
                            overflow: TextOverflow.ellipsis,
                            style: display(
                              13,
                              palette.onBackground.withValues(
                                alpha: nodes[i].look == Look.faded ? 0.45 : 1,
                              ),
                              700,
                            ),
                          ),
                        ),
                        _Circle(nodes[i], palette, circle),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Desktop layout: a column of circles, wires joining at the left edge.
class Branches extends StatelessWidget {
  const Branches(
    this.nodes,
    this.palette, {
    super.key,
    required this.onTap,
    required this.onLongPress,
    this.progress = 0,
    this.sending = true,
  });

  final List<Node> nodes;
  final Palette palette;
  final ValueChanged<Device> onTap, onLongPress;
  final double progress;
  final bool sending;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final height = box.maxHeight;
      final row = min(150.0, height / max(3, nodes.length));
      final full = max(height, row * nodes.length);
      final circle = min(104.0, row * 0.82);
      final x = max(40.0, box.maxWidth - circle - 210);
      final top = (full - row * nodes.length) / 2;
      final paths = [
        for (var i = 0; i < nodes.length; i++)
          Path()
            ..moveTo(x, top + row * i + row / 2)
            ..cubicTo(
              x / 2,
              top + row * i + row / 2,
              x / 2,
              height / 2,
              0,
              height / 2,
            ),
      ];
      return SingleChildScrollView(
        child: SizedBox(
          height: full,
          child: Stack(
            children: [
              Positioned.fill(
                child: _WireLayer(
                  paths,
                  [for (final n in nodes) n.look],
                  palette,
                  progress,
                  sending,
                ),
              ),
              for (var i = 0; i < nodes.length; i++)
                Positioned(
                  left: x,
                  right: 0,
                  top: top + row * i,
                  height: row,
                  child: Press(
                    onTap: () => onTap(nodes[i].device),
                    onLongPress: () => onLongPress(nodes[i].device),
                    scale: 0.92,
                    child: Row(
                      children: [
                        _Circle(nodes[i], palette, circle),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Opacity(
                            opacity: nodes[i].look == Look.faded ? 0.45 : 1,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nodes[i].device.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: display(18, palette.onBackground, 700),
                                ),
                                Text(
                                  nodes[i].device.address == null
                                      ? 'Not nearby'
                                      : nodes[i].device.paired
                                      ? 'Paired'
                                      : 'New',
                                  style: body(14, palette.onBackground),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// This device's own picture, in the header. Tap to change it or the name.
class Me extends StatelessWidget {
  const Me(this.avatar, this.palette, {super.key, required this.onTap});
  final int? avatar;
  final Palette palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Your name and picture',
    child: Press(
      onTap: onTap,
      scale: 0.9,
      child: AnimatedContainer(
        duration: slow,
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette.circle,
          shape: BoxShape.circle,
        ),
        child: avatarFor(avatar) == null
            ? Icon(
                Icons.person_outline_rounded,
                size: 22,
                color: palette.onBackground,
              )
            : Text(avatarFor(avatar)!, style: const TextStyle(fontSize: 22)),
      ),
    ),
  );
}

/// The sheet where the name and picture are chosen. Pops with both.
class ProfileSheet extends StatefulWidget {
  const ProfileSheet(this.palette, {super.key, this.name, this.avatar});
  final Palette palette;
  final String? name;
  final int? avatar;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  late final _name = TextEditingController(text: widget.name);
  late int? _avatar = widget.avatar;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, (name, _avatar));
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        24,
        22,
        20 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('This is you', style: display(24, palette.onSheet)),
          const SizedBox(height: 4),
          Text('What others nearby see.', style: body(14, palette.muted)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 32,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            style: display(18, palette.onSheet, 700),
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: 'Your name',
              counterText: '',
              filled: true,
              fillColor: palette.soft,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < avatars.length; i++)
                Press(
                  // Tapping the chosen one again removes it.
                  onTap: () =>
                      setState(() => _avatar = _avatar == i ? null : i),
                  scale: 0.85,
                  child: AnimatedContainer(
                    duration: quick,
                    width: 54,
                    height: 54,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: palette.soft,
                      border: Border.all(
                        width: 3,
                        color: _avatar == i ? wire : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      avatars[i],
                      style: const TextStyle(fontSize: 26),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          BigButton('Save', palette, onTap: _save),
        ],
      ),
    );
  }
}
