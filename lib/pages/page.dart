// The frame every page shares: centred content at most 1080 wide, room for the
// bar at the bottom and for the notch at the top.

import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// The height of the live notch, which pages keep clear of.
class NotchRoom extends InheritedNotifier<ValueNotifier<double>> {
  const NotchRoom({super.key, required super.notifier, required super.child});

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<NotchRoom>()
          ?.notifier
          ?.value ??
      0;
}

class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.children,
    this.controller,
    this.home = false,
    this.width = 1080,
  });

  /// The widest the content gets. It stays in the middle.
  final double width;

  final List<Widget> children;
  final ScrollController? controller;

  /// Whether this is Home.
  final bool home;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final low = narrow(context);
    final side = max(low ? 16.0 : 24.0, size.width / 2 - width / 2);
    final notch = NotchRoom.of(context);
    // The notch already covers the system's top inset.
    var top = padding.top + (low ? 12 : 22);
    if (notch > 0) top = max(top, notch + 14);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: top),
      duration: motion(context, slow),
      curve: soft,
      builder: (context, top, _) => ListView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          side + padding.left,
          top,
          side + padding.right,
          (low ? 110 : 130) + padding.bottom,
        ),
        children: children,
      ),
    );
  }
}

/// A page's title with whatever sits beside it.
class TopBar extends StatelessWidget {
  const TopBar(this.title, {super.key, this.trailing, this.above});
  final String title;
  final Widget? trailing, above;

  @override
  Widget build(BuildContext context) {
    final low = narrow(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?above,
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: type(low ? 28 : 32, Palette.of(context).ink, 700),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}
