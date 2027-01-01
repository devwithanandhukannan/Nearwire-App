// Calm surfaces, one accent, and Apple's type where the system has it.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class Palette {
  const Palette({
    required this.dark,
    required this.background,
    required this.sidebar,
    required this.surface,
    required this.soft,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
  });

  final bool dark;
  final Color background, sidebar, surface, soft, line, text, muted, accent;

  static const light = Palette(
    dark: false,
    background: Color(0xFFF5F5F7),
    sidebar: Color(0xFFEDEDF0),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFEFEFF2),
    line: Color(0x14000000),
    text: Color(0xFF1D1D1F),
    muted: Color(0xFF6E6E73),
    accent: Color(0xFF0A6CFF),
  );

  /// Matte black: soft charcoal, neither pure black nor tinted.
  static const night = Palette(
    dark: true,
    background: Color(0xFF1C1C1E),
    sidebar: Color(0xFF171719),
    surface: Color(0xFF272729),
    soft: Color(0xFF343437),
    line: Color(0x1AFFFFFF),
    text: Color(0xFFF5F5F7),
    muted: Color(0xFF9F9FA6),
    accent: Color(0xFF3D8BFF),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? night : light;
}

const good = Color(0xFF30B66A);
const bad = Color(0xFFE5484D);

/// San Francisco is the system font on Apple devices. Apple does not allow it
/// to be shipped elsewhere, so other systems get Inter, its closest relative.
String? get fontFamily => switch (defaultTargetPlatform) {
  TargetPlatform.iOS || TargetPlatform.macOS => null,
  _ => 'Inter',
};

TextStyle type(double size, Color color, [int weight = 400]) => TextStyle(
  fontFamily: fontFamily,
  fontSize: size,
  color: color,
  height: size >= 24 ? 1.15 : 1.35,
  letterSpacing: size >= 24 ? -0.6 : (size >= 17 ? -0.25 : 0),
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  fontVariations: fontFamily == null
      ? null
      : [FontVariation('wght', weight.toDouble())],
  fontFeatures: const [FontFeature.tabularFigures()],
);
