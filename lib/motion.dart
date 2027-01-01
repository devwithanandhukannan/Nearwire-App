// How things move: springs, a give under the finger, and the banner.

import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// A lightly damped spring, as a curve from 0 to 1.
class SpringCurve extends Curve {
  const SpringCurve({this.damping = 0.8, this.stiffness = 12});
  final double damping, stiffness;

  @override
  double transformInternal(double t) {
    final wd = stiffness * sqrt(1 - damping * damping);
    final decay = exp(-damping * stiffness * t);
    return 1 - decay * (cos(wd * t) + damping * stiffness / wd * sin(wd * t));
  }
}

const spring = SpringCurve();
const smooth = Curves.easeOutCubic;
const quick = Duration(milliseconds: 220);
const gentle = Duration(milliseconds: 420);
const slow = Duration(milliseconds: 600);

/// Shrinks a little while held, like a button on a phone. Also works from the
/// keyboard.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.scale = 0.95,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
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
    return Semantics(
      button: true,
      enabled: enabled,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _tap(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: enabled ? _tap : null,
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onLongPress,
          child: AnimatedScale(
            scale: _down || _focused ? widget.scale : 1,
            // Quick on the way in, springy on the way out.
            duration: _down ? const Duration(milliseconds: 90) : gentle,
            curve: _down ? smooth : spring,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Cross-fades to a new child, which rises into place. Give each state its own
/// key; the same key updates in place.
class Swap extends StatelessWidget {
  const Swap({
    super.key,
    required this.child,
    this.rise = 0.08,
    this.fill = false,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double rise;

  /// For children that take all the space given.
  final bool fill;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: gentle,
    reverseDuration: const Duration(milliseconds: 140),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: smooth),
      child: SlideTransition(
        position: animation
            .drive(CurveTween(curve: spring))
            .drive(Tween(begin: Offset(0, rise), end: Offset.zero)),
        child: child,
      ),
    ),
    layoutBuilder: (current, previous) => Stack(
      alignment: alignment,
      fit: fill ? StackFit.expand : StackFit.loose,
      clipBehavior: Clip.none,
      children: [
        // Leaving children cannot be tapped and do not set the size.
        for (final old in previous)
          fill
              ? IgnorePointer(key: old.key, child: old)
              : Positioned(
                  key: old.key,
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(child: old),
                ),
        ?current,
      ],
    ),
    child: child,
  );
}

class Notice {
  Notice(this.message);
  final String message;
}

/// A banner that drops from the top, and leaves by itself or with a flick.
class Toast extends StatefulWidget {
  const Toast(this.notice, {super.key, required this.dark});
  final ValueListenable<Notice?> notice;
  final bool dark;

  @override
  State<Toast> createState() => _ToastState();
}

class _ToastState extends State<Toast> with SingleTickerProviderStateMixin {
  late final _show = AnimationController(
    vsync: this,
    duration: slow,
    reverseDuration: quick,
  );
  Timer? _timer;
  String _message = '';

  @override
  void initState() {
    super.initState();
    widget.notice.addListener(_arrived);
  }

  void _arrived() {
    final notice = widget.notice.value;
    if (notice == null) return;
    setState(() => _message = notice.message);
    _show.forward(from: _show.value > 0.9 ? 0.85 : _show.value);
    _timer?.cancel();
    // Longer messages get longer to be read.
    _timer = Timer(
      Duration(milliseconds: 2200 + _message.length * 25),
      _show.reverse,
    );
  }

  @override
  void dispose() {
    widget.notice.removeListener(_arrived);
    _timer?.cancel();
    _show.dispose();
    super.dispose();
  }

  (IconData, Color) get _mark {
    if (_message.startsWith('Paired') || _message.endsWith('copied')) {
      return (Icons.check_rounded, const Color(0xFF2FB463));
    }
    if (_message == 'Cancelled') return (Icons.close_rounded, Colors.grey);
    return (Icons.priority_high_rounded, const Color(0xFFFF8A34));
  }

  @override
  Widget build(BuildContext context) {
    final (icon, colour) = _mark;
    final text = widget.dark ? Colors.white : ink;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 10,
      left: 16,
      right: 16,
      child: AnimatedBuilder(
        animation: _show,
        builder: (context, child) {
          if (_show.isDismissed) return const SizedBox.shrink();
          final t = _show.status == AnimationStatus.reverse
              ? Curves.easeIn.transform(_show.value)
              : spring.transform(_show.value);
          return Opacity(
            opacity: t.clamp(0, 1),
            child: Transform.translate(
              offset: Offset(0, -90 * (1 - t)),
              child: Transform.scale(scale: 0.9 + 0.1 * t, child: child),
            ),
          );
        },
        child: Center(
          child: GestureDetector(
            onTap: _show.reverse,
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) < 0) _show.reverse();
            },
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  shape: StadiumBorder(),
                  shadows: [
                    BoxShadow(
                      color: Color(0x29000000),
                      blurRadius: 28,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 420),
                      color:
                          (widget.dark ? const Color(0xFF38383B) : Colors.white)
                              .withValues(alpha: 0.86),
                      padding: const EdgeInsets.fromLTRB(10, 10, 20, 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: colour,
                            child: Icon(icon, size: 19, color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              _message,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: body(14, text, 600),
                            ),
                          ),
                        ],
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
