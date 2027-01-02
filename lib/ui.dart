// The pieces every screen is made of. Borderless: space, tone and round
// corners separate things.

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
import 'settings.dart';
import 'theme.dart';

/// Shrinks a little while held. Works from the keyboard and screen readers.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.scale = .94,
    this.label,
    this.radius = 99,
    this.selected,
    this.tooltip,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale, radius;

  /// Replaces what a screen reader would read from the child.
  final String? label;
  final bool? selected;
  final String? tooltip;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  bool _hover = false;
  bool _focused = false;

  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  void _tap() {
    HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    Widget child = Semantics(
      // A node of its own: never merged with the words around it.
      container: true,
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.label != null && enabled ? _tap : null,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        onShowHoverHighlight: (on) => setState(() => _hover = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _tap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: enabled ? (_) => _set(false) : null,
          onTapCancel: () => _set(false),
          onTap: enabled ? _tap : null,
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onLongPress,
          child: AnimatedScale(
            scale: _down
                ? widget.scale
                : _hover && enabled
                ? 1.02
                : 1,
            duration: motion(context, quick),
            curve: springy,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.radius),
                border: _focused
                    ? Border.all(color: blue.withValues(alpha: .7), width: 3)
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      child = Tooltip(message: widget.tooltip!, child: child);
    }
    return child;
  }
}

enum Tone { main, quiet, red, ghost, white }

/// Fully round and 44 tall.
class Btn extends StatelessWidget {
  const Btn(
    this.text, {
    super.key,
    required this.onTap,
    this.tone = Tone.main,
    this.glyph,
    this.grow = false,
    this.tall = 44,
  });

  final String text;
  final VoidCallback? onTap;
  final Tone tone;
  final Glyph? glyph;

  /// Fills the width it is given.
  final bool grow;
  final double tall;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (back, front) = switch (tone) {
      Tone.main => (p.ink, p.onInk),
      Tone.quiet => (p.fill, p.ink),
      Tone.red => (p.fill, p.redText),
      Tone.ghost => (const Color(0xFF2A2A2E), Colors.white),
      Tone.white => (Colors.white, Colors.black),
    };
    return Press(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: quick,
        opacity: onTap == null ? .4 : 1,
        child: Container(
          constraints: BoxConstraints(minHeight: tall),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: back,
            borderRadius: BorderRadius.circular(tall / 2),
          ),
          child: Row(
            mainAxisSize: grow ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (glyph != null) ...[
                Ic(glyph!, size: 17, color: front),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(14, front, 600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A blue link.
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: type(14, Palette.of(context).link, 600),
        ),
      ),
    ),
  );
}

/// A round button with one icon.
class Round extends StatelessWidget {
  const Round(
    this.glyph, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = 44,
    this.color,
    this.ink,
  });
  final Glyph glyph;
  final String label;
  final VoidCallback? onTap;
  final double size;

  /// The circle, and the icon on it.
  final Color? color, ink;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Press(
      label: label,
      tooltip: label,
      onTap: onTap,
      scale: .88,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color ?? p.card,
          shape: BoxShape.circle,
        ),
        child: Opacity(
          opacity: onTap == null ? .4 : 1,
          child: Center(child: Ic(glyph, color: ink ?? p.ink)),
        ),
      ),
    );
  }
}

class Emoji extends StatelessWidget {
  const Emoji(this.emoji, this.size, {super.key});
  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      emoji,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: size,
        height: 1.15,
        fontFamilyFallback: emojiFallback,
        color: Colors.black,
      ),
    ),
  );
}

Glyph glyphFor(DeviceKind kind) => switch (kind) {
  DeviceKind.mac => Glyph.mac,
  DeviceKind.windows => Glyph.windows,
  DeviceKind.linux => Glyph.linux,
  DeviceKind.laptop => Glyph.laptop,
  DeviceKind.iphone => Glyph.iphone,
  DeviceKind.android => Glyph.android,
  DeviceKind.ipad => Glyph.ipad,
  DeviceKind.tablet => Glyph.tablet,
};

/// A person: their emoji in a circle, with a small badge for their device.
class Avatar extends StatelessWidget {
  const Avatar(
    this.emoji, {
    super.key,
    this.size = 64,
    this.kind,
    this.color,
    this.badge,
    this.badgeInk,
    this.ring,
    this.emojiSize,
  });

  final String emoji;
  final double size;
  final DeviceKind? kind;

  /// The circle, the badge and the badge's icon.
  final Color? color, badge, badgeInk;

  /// A thick ring, for the sharing scene.
  final Color? ring;
  final double? emojiSize;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final badgeSize = size * .41;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: motion(context, quick),
              decoration: BoxDecoration(
                color: color ?? p.card,
                shape: BoxShape.circle,
                border: ring == null
                    ? null
                    : Border.all(color: ring!, width: 5),
              ),
              child: Center(child: Emoji(emoji, emojiSize ?? size * .48)),
            ),
          ),
          if (kind != null)
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                width: badgeSize + 6,
                height: badgeSize + 6,
                decoration: BoxDecoration(
                  color: badge ?? p.ink,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.background, width: 3),
                ),
                child: Center(
                  child: Ic(
                    glyphFor(kind!),
                    size: badgeSize * .58,
                    color: badgeInk ?? p.background,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The app's mark on a rounded square.
class Logo extends StatelessWidget {
  const Logo(this.size, {super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.ink,
        borderRadius: BorderRadius.circular(size * .27),
      ),
      child: Center(child: Mark(size * .54, color: p.background)),
    );
  }
}

/// The N on its own.
class Mark extends StatelessWidget {
  const Mark(this.size, {super.key, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _MarkPainter(color)),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    canvas.drawPath(markPath, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

class Toggle extends StatelessWidget {
  const Toggle(this.on, {super.key});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AnimatedContainer(
      duration: motion(context, quick),
      width: 51,
      height: 31,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: on
            ? const Color(0xFF2FB457)
            : (p.dark ? const Color(0xFF48484D) : const Color(0xFFD9D9DE)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: AnimatedAlign(
        duration: motion(context, gentle),
        curve: springy,
        // Position and a tick, so colour is not the only sign.
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 27,
          height: 27,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: on
              ? const Center(
                  child: Ic(Glyph.tick, size: 13, color: Color(0xFF2FB457)),
                )
              : null,
        ),
      ),
    );
  }
}

class Card extends StatelessWidget {
  const Card({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    this.color,
    this.radius = 22,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? Palette.of(context).card,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

/// Translucent, with what is behind it blurred.
class Frost extends StatelessWidget {
  const Frost({super.key, required this.child, this.radius = 28});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x290A0E1E),
            blurRadius: 36,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: ColoredBox(color: p.card.withValues(alpha: .9), child: child),
        ),
      ),
    );
  }
}

class Field extends StatelessWidget {
  const Field({
    super.key,
    this.controller,
    this.hint,
    this.label,
    this.onSubmitted,
    this.onChanged,
    this.color,
    this.glyph,
    this.center = false,
    this.autofocus = false,
    this.maxLength,
    this.focusNode,
  });

  final TextEditingController? controller;
  final String? hint, label;
  final ValueChanged<String>? onSubmitted, onChanged;
  final Color? color;
  final Glyph? glyph;
  final bool center, autofocus;
  final int? maxLength;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // 16 on touch screens, so iPhones do not zoom in.
    final touch =
        Theme.of(context).platform == TargetPlatform.iOS ||
        Theme.of(context).platform == TargetPlatform.android;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: color ?? p.fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          if (glyph != null) ...[
            Ic(glyph!, size: 17, color: p.sub),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                textAlign: center ? TextAlign.center : TextAlign.start,
                style: type(touch ? 16 : 14, p.ink, center ? 600 : 400),
                onSubmitted: onSubmitted,
                onChanged: onChanged,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                inputFormatters: [
                  if (maxLength != null)
                    LengthLimitingTextInputFormatter(maxLength),
                ],
                decoration: InputDecoration.collapsed(
                  hintText: hint,
                  hintStyle: type(touch ? 16 : 14, p.sub),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot({super.key, this.size = 10});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(color: dotRed, shape: BoxShape.circle),
  );
}

/// Nothing to show: the mark, a line or two, and perhaps one thing to do.
class Empty extends StatelessWidget {
  const Empty(this.title, this.text, {super.key, this.action});
  final String title, text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 20),
      child: Column(
        children: [
          const Logo(52),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: type(16, p.ink, 600)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: type(14, p.sub)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// A sheet: from the bottom on phones, in the middle otherwise.
Future<T?> sheet<T>(BuildContext context, WidgetBuilder builder) {
  final low = narrow(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x52000000),
    transitionDuration: motion(context, gentle),
    pageBuilder: (context, _, _) {
      final p = Palette.of(context);
      final inset = MediaQuery.viewInsetsOf(context).bottom;
      final padding = MediaQuery.paddingOf(context);
      return Padding(
        padding: EdgeInsets.only(
          bottom: inset + (low ? 0 : 16),
          top: padding.top + 16,
          left: low ? 0 : 16,
          right: low ? 0 : 16,
        ),
        child: Align(
          alignment: low ? Alignment.bottomCenter : Alignment.center,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: low ? 720 : 430),
            child: Material(
              color: p.card,
              borderRadius: low
                  ? const BorderRadius.vertical(top: Radius.circular(28))
                  : BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'Dialog',
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    22,
                    22,
                    22,
                    22 + (low && inset == 0 ? padding.bottom : 0),
                  ),
                  child: builder(context),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: springy, reverseCurve: soft);
      return FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: soft),
        child: AnimatedBuilder(
          animation: t,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 40 * (1 - t.value)),
            child: child,
          ),
          child: child,
        ),
      );
    },
  );
}

/// The title of a sheet.
Widget sheetTitle(BuildContext context, String text) => Semantics(
  header: true,
  child: Text(text, style: type(18, Palette.of(context).ink, 700)),
);

/// An [AnimatedSize] that steps aside when motion is reduced: with no time to
/// animate in, it would lay itself out again while being laid out.
class Grow extends StatelessWidget {
  const Grow({
    super.key,
    required this.child,
    required this.duration,
    this.curve = soft,
    this.alignment = Alignment.center,
    this.clipBehavior = Clip.hardEdge,
  });

  final Widget child;
  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) => calm(context)
      ? child
      : AnimatedSize(
          duration: duration,
          curve: curve,
          alignment: alignment,
          clipBehavior: clipBehavior,
          child: child,
        );
}
