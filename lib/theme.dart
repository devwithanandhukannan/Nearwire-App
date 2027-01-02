// The design's colours, type and motion.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Palette {
  const Palette._({
    required this.dark,
    required this.background,
    required this.card,
    required this.fill,
    required this.ink,
    required this.onInk,
    required this.sub,
    required this.link,
    required this.redText,
    required this.liquid,
    required this.other,
  });

  final bool dark;

  /// Page, tiles, and secondary buttons and fields.
  final Color background, card, fill;

  /// Text, wires and the main button, with what is written on it.
  final Color ink, onInk;

  /// Secondary text, blue text, and destructive text.
  final Color sub, link, redText;

  /// The moving liquid in the free space tile, and "Other" files.
  final Color liquid, other;

  static const light = Palette._(
    dark: false,
    background: Color(0xFFF2F2F4),
    card: Color(0xFFFFFFFF),
    fill: Color(0xFFE8E8EC),
    ink: Color(0xFF0C0C0E),
    onInk: Color(0xFFFFFFFF),
    sub: Color(0xFF626268),
    link: Color(0xFF0068D6),
    redText: Color(0xFFC4271E),
    liquid: Color(0xFFCFE3FF),
    other: Color(0xFFC9CCD3),
  );

  static const night = Palette._(
    dark: true,
    background: Color(0xFF0E0E10),
    card: Color(0xFF1B1B1E),
    fill: Color(0xFF29292D),
    ink: Color(0xFFF6F6F8),
    onInk: Color(0xFF0C0C0E),
    sub: Color(0xFFA3A3AA),
    link: Color(0xFF3B9BFF),
    redText: Color(0xFFFF7A70),
    liquid: Color(0xFF1D3D77),
    other: Color(0xFF6D7078),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? night : light;
}

// The same in both themes.
const blue = Color(0xFF2F7BFF);
const blueTile = Color(0xFF2459D9);
const plusRed = Color(0xFFE0382F);
const dotRed = Color(0xFFF0433A);
const notchBlack = Color(0xFF000000);
const speedTile = Color(0xFF161618);

/// San Francisco on Apple devices, Inter everywhere else.
// Not final, so that screenshot tests can set the bundled font.
String? fontFamily = Platform.isIOS || Platform.isMacOS ? null : 'Inter';

// Not on Apple devices: the system finds emoji by itself there, and naming the
// emoji font makes it draw digits and spaces too, spaced far apart.
final emojiFallback = Platform.isIOS || Platform.isMacOS
    ? const <String>[]
    : const ['Segoe UI Emoji', 'Noto Color Emoji'];

TextStyle type(double size, Color color, [int weight = 400, double? spacing]) =>
    TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: emojiFallback,
      fontSize: size,
      height: 1.3,
      color: color,
      letterSpacing: spacing ?? (weight >= 700 ? -0.035 * size : 0),
      fontWeight: FontWeight.values[weight ~/ 100 - 1],
      fontVariations: [FontVariation('wght', weight.toDouble())],
    );

/// Equal-width digits, for numbers that change.
TextStyle figures(TextStyle style) =>
    style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

/// The main easing, and the springy one for taps and the bar.
const soft = Cubic(.2, .9, .25, 1);
const springy = Cubic(.3, 1.25, .4, 1);

const quick = Duration(milliseconds: 250);
const gentle = Duration(milliseconds: 420);
const slow = Duration(milliseconds: 550);

/// Whether the system asks for no movement.
/// The system's bars: see-through, with icons that can be read on what is
/// behind them. [underNotch] is for when the black notch is at the top.
SystemUiOverlayStyle chrome(bool dark, {bool underNotch = false}) {
  final top = dark || underNotch ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: const Color(0x00000000),
    statusBarIconBrightness: top,
    statusBarBrightness: dark || underNotch
        ? Brightness.dark
        : Brightness.light,
    systemNavigationBarColor: const Color(0x00000000),
    systemNavigationBarDividerColor: const Color(0x00000000),
    systemNavigationBarContrastEnforced: false,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
  );
}

bool calm(BuildContext context) => MediaQuery.disableAnimationsOf(context);

Duration motion(BuildContext context, Duration d) =>
    calm(context) ? Duration.zero : d;

/// At this width and below, the phone layout.
const narrowWidth = 720.0;

bool narrow(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= narrowWidth;

ThemeData themeFor(Palette p) => ThemeData(
  fontFamily: fontFamily,
  brightness: p.dark ? Brightness.dark : Brightness.light,
  scaffoldBackgroundColor: p.background,
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: blue,
        brightness: p.dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: p.ink,
        onPrimary: p.onInk,
        surface: p.card,
        onSurface: p.ink,
      ),
  splashFactory: NoSplash.splashFactory,
  highlightColor: Colors.transparent,
  textSelectionTheme: TextSelectionThemeData(
    cursorColor: blue,
    selectionColor: blue.withValues(alpha: .3),
    selectionHandleColor: blue,
  ),
);
