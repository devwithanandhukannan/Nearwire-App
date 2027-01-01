// The colour follows the time of day.

import 'package:flutter/material.dart';

const wire = Color(0xFF1F3BFF);
const ink = Color(0xFF15171A);
const morning = Color(0xFFFFD84A);
const day = Color(0xFF9ED8FF);
const evening = Color(0xFFFFB3C6);

/// Matte black: a soft charcoal, neither pure black nor tinted.
const night = Color(0xFF1C1C1E);

class Palette {
  const Palette({
    required this.background,
    required this.sheet,
    required this.circle,
    required this.onBackground,
    required this.line,
    required this.soft,
    required this.muted,
    required this.primary,
    required this.onPrimary,
    required this.dark,
  });

  final Color background, sheet, circle, onBackground, line;

  /// Quiet fill for secondary buttons and tiles.
  final Color soft;
  final Color muted, primary, onPrimary;
  final bool dark;

  Color get onSheet => onBackground;

  static Palette _light(Color background, Color soft) => Palette(
    background: background,
    sheet: Colors.white,
    circle: Colors.white,
    onBackground: ink,
    line: ink,
    soft: soft,
    muted: const Color(0xFF5C6066),
    primary: ink,
    onPrimary: Colors.white,
    dark: false,
  );

  static const _night = Palette(
    background: night,
    sheet: Color(0xFF29292C),
    circle: Color(0xFF29292C),
    onBackground: Color(0xFFF2F2F4),
    line: Color(0xFF8E8E93),
    soft: Color(0xFF38383B),
    muted: Color(0xFFAEAEB2),
    primary: evening,
    onPrimary: night,
    dark: true,
  );

  static Palette at(int hour) => switch (hour) {
    >= 5 && < 11 => _light(morning, const Color(0xFFF1F2EE)),
    >= 11 && < 17 => _light(day, const Color(0xFFEEF3F6)),
    >= 17 && < 20 => _light(evening, const Color(0xFFF6EFF1)),
    _ => _night,
  };
}

/// Gabarito for headlines and buttons, Figtree for everything you read.
TextStyle display(double size, Color color, [int weight = 800]) =>
    _style('Gabarito', size, color, weight, 1.1);

TextStyle body(double size, Color color, [int weight = 500]) =>
    _style('Figtree', size, color, weight, 1.35);

TextStyle _style(
  String family,
  double size,
  Color color,
  int weight,
  double height,
) => TextStyle(
  fontFamily: family,
  fontSize: size,
  color: color,
  height: height,
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  fontVariations: [FontVariation('wght', weight.toDouble())],
);
