// The pieces every page is built from.

import 'dart:math';

import 'package:flutter/material.dart';

import 'library.dart';
import 'model.dart' show extension;
import 'motion.dart';
import 'settings.dart';
import 'theme.dart';

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AnimatedContainer(
      duration: quick,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.line),
        boxShadow: [
          if (!p.dark)
            const BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 20,
              offset: Offset(0, 6),
            ),
        ],
      ),
      child: child,
    );
  }
}

enum Tone { primary, tonal, plain, danger }

class Button extends StatelessWidget {
  const Button(
    this.label, {
    super.key,
    required this.onTap,
    this.tone = Tone.primary,
    this.icon,
    this.small = false,
  });

  final String label;
  final VoidCallback? onTap;
  final Tone tone;
  final IconData? icon;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (fill, ink) = switch (tone) {
      Tone.primary => (p.accent, Colors.white),
      Tone.tonal => (p.soft, p.text),
      Tone.plain => (Colors.transparent, p.accent),
      Tone.danger => (p.soft, bad),
    };
    return Press(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: quick,
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          height: small ? 34 : 48,
          padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20),
          decoration: ShapeDecoration(
            color: fill,
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: small ? 16 : 19, color: ink),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(small ? 13 : 15, ink, 600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, {super.key, required this.onTap, this.tip});
  final IconData icon;
  final VoidCallback? onTap;
  final String? tip;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final button = Press(
      onTap: onTap,
      scale: 0.9,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
        child: Icon(icon, size: 19, color: p.text),
      ),
    );
    return tip == null ? button : Tooltip(message: tip!, child: button);
  }
}

/// A small pill that is on or off.
class Choice extends StatelessWidget {
  const Choice(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ink = selected ? p.background : p.text;
    return Press(
      onTap: onTap,
      child: AnimatedContainer(
        duration: quick,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: ShapeDecoration(
          color: selected ? p.text : p.soft,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: ink),
              const SizedBox(width: 6),
            ],
            Text(label, style: type(13, ink, 600)),
          ],
        ),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.avatar, {super.key, this.name, this.size = 40, this.ring});
  final int? avatar;
  final String? name;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final picture = avatarFor(avatar);
    final initial = (name ?? '').trim();
    return AnimatedContainer(
      duration: quick,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.soft,
        border: Border.all(width: 2.5, color: ring ?? Colors.transparent),
      ),
      child: picture != null
          ? Text(picture, style: TextStyle(fontSize: size * 0.48))
          : initial.isEmpty
          ? Icon(Icons.person_rounded, size: size * 0.5, color: p.muted)
          : Text(
              initial.characters.first.toUpperCase(),
              style: type(size * 0.38, p.text, 600),
            ),
    );
  }
}

Color colorFor(String path) => switch (extension(path)) {
  'pdf' => const Color(0xFFE5362F),
  'xls' || 'xlsx' || 'csv' || 'numbers' => const Color(0xFF2FAE72),
  'doc' || 'docx' || 'txt' || 'md' || 'pages' => const Color(0xFF2F7BEA),
  'ppt' || 'pptx' || 'key' || 'html' || 'htm' => const Color(0xFFEE6A2C),
  _ => switch (categoryOf(path)) {
    Category.photos => const Color(0xFF3B82F6),
    Category.videos => const Color(0xFFEC4899),
    Category.audio => const Color(0xFF9F6CF0),
    Category.archives => const Color(0xFF7C4DF2),
    Category.documents => const Color(0xFF2F7BEA),
    Category.other => const Color(0xFF7D828B),
  },
};

const categoryColors = {
  Category.photos: Color(0xFF7DB8FF),
  Category.videos: Color(0xFFF59AC0),
  Category.audio: Color(0xFFB79CF2),
  Category.documents: Color(0xFFFFB27A),
  Category.archives: Color(0xFF7FD6A8),
  Category.other: Color(0xFFB4B8C0),
};

/// A page with a folded corner and the file's type written on it.
class FileIcon extends StatelessWidget {
  const FileIcon(this.path, {super.key, this.size = 44});
  final String path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ext = extension(path).toUpperCase();
    return SizedBox(
      width: size * 0.84,
      height: size,
      child: CustomPaint(
        painter: _PagePainter(colorFor(path)),
        child: Align(
          alignment: const Alignment(0, 0.55),
          child: Text(
            ext.isEmpty ? 'FILE' : ext.substring(0, min(4, ext.length)),
            maxLines: 1,
            style: type(size * 0.2, Colors.white, 700),
          ),
        ),
      ),
    );
  }
}

class _PagePainter extends CustomPainter {
  _PagePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, r = w * 0.18, fold = w * 0.34;
    final page = Path()
      ..moveTo(r, 0)
      ..lineTo(w - fold, 0)
      ..lineTo(w, fold)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
    canvas.drawPath(page, Paint()..color = color);
    canvas.drawPath(
      Path()
        ..moveTo(w - fold, 0)
        ..lineTo(w - fold, fold * 0.72)
        ..quadraticBezierTo(w - fold, fold, w - fold * 0.72, fold)
        ..lineTo(w, fold)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.color != color;
}

class Bar extends StatelessWidget {
  const Bar(this.value, {super.key, this.height = 6, this.color});

  /// Null while there is nothing to measure yet.
  final double? value;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value ?? 0),
        duration: gentle,
        curve: smooth,
        builder: (_, v, _) => LinearProgressIndicator(
          value: value == null ? null : v,
          minHeight: height,
          color: color ?? p.accent,
          backgroundColor: p.soft,
        ),
      ),
    );
  }
}

class Blank extends StatelessWidget {
  const Blank(this.icon, this.title, this.note, {super.key, this.action});
  final IconData icon;
  final String title, note;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: p.muted),
            const SizedBox(height: 12),
            Text(title, style: type(17, p.text, 600)),
            const SizedBox(height: 4),
            Text(note, textAlign: TextAlign.center, style: type(14, p.muted)),
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// A page heading with room for buttons.
class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.note, this.trailing = const []});
  final String title;
  final String? note;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: type(32, p.text, 700)),
              if (note != null) Text(note!, style: type(14, p.muted)),
            ],
          ),
        ),
        for (final w in trailing) ...[const SizedBox(width: 8), w],
      ],
    );
  }
}

/// The app's mark: one wire drawn as an N, joining two devices.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 30});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _LogoPainter()),
  );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    const square = Rect.fromLTWH(0, 0, 100, 100);
    canvas.drawRRect(
      RRect.fromRectAndRadius(square, const Radius.circular(24)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A3A3F), Color(0xFF121214)],
        ).createShader(square),
    );
    canvas.drawPath(
      Path()
        ..moveTo(28, 74)
        ..lineTo(28, 42)
        ..cubicTo(28, 18, 50, 24, 50, 50)
        ..cubicTo(50, 76, 72, 82, 72, 58)
        ..lineTo(72, 26),
      Paint()
        ..color = const Color(0xFFF5F5F7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    for (final end in const [Offset(28, 74), Offset(72, 26)]) {
      canvas.drawCircle(end, 10, Paint()..color = const Color(0xFF3D8BFF));
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
