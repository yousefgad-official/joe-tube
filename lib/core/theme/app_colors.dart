import 'package:flutter/material.dart';

/// Colours taken verbatim from the JOE TUBE brand kit
/// (04_Brand_Guidelines/design-tokens.css and color-palette.json).
class AppColors {
  const AppColors._();

  static const Color orange = Color(0xFFFF8C00);
  static const Color orangeBright = Color(0xFFFF6B00);
  static const Color orangeDeep = Color(0xFFE85D04);
  static const Color black = Color(0xFF0B0B0D);
  static const Color surfaceDark = Color(0xFF1A1A1A);
  static const Color silver = Color(0xFFB6B6B6);
  static const Color white = Color(0xFFFFFFFF);

  // Light theme surfaces derived from the same tokens, keeping contrast high.
  static const Color lightBackground = Color(0xFFF7F7F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE3E3E6);
  static const Color darkBorder = Color(0xFF2A2A2E);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFFFFB21A), orange, orangeDeep],
    stops: <double>[0.0, 0.48, 1.0],
  );

  static const Color success = Color(0xFF3FBF6F);
  static const Color warning = Color(0xFFE0A800);
  static const Color danger = Color(0xFFE04545);
}
