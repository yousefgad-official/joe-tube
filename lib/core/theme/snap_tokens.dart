import 'package:flutter/material.dart';

/// Surfaces, text tones and component sizes measured from the reference build
/// the user asked us to match. The accent stays JOE TUBE's own orange: the
/// reference's yellow is the other app's trade dress, and its own document says
/// a different hue is what keeps the two apart.
class SnapTokens {
  const SnapTokens._();

  // Light theme.
  static const Color lightPage = Color(0xFFFFFFFF);
  static const Color lightField = Color(0xFFF5F5F5);
  static const Color lightBlock = Color(0xFFF1F1F1);
  static const Color lightDivider = Color(0xFFE6E6E6);
  static const Color lightText = Color(0xFF2F2F2F);
  static const Color lightTextSoft = Color(0xFF929292);
  static const Color lightTextWeak = Color(0xFFADADAD);

  // Dark theme.
  static const Color darkPage = Color(0xFF171717);
  static const Color darkBar = Color(0xFF212121);
  static const Color darkCard = Color(0xFF282828);
  static const Color darkBorder = Color(0xFF333333);
  static const Color darkSelected = Color(0xFF424242);
  static const Color darkText = Color(0xFFFFFFFF);
  static const Color darkTextWeak = Color(0xFF676767);

  // Shape and size, in dp.
  static const double radiusCard = 5;
  static const double radiusSheet = 8;
  static const double radiusFlow = 12;
  static const double radiusMiniBar = 22;
  static const double navHeight = 56;
  static const double fabSize = 56;
  static const double searchFieldHeight = 44;
  static const double tabStripHeight = 44;
  static const double rowHeight = 95;
  static const double rowThumbWidth = 136;
  static const double rowThumbHeight = 76;
  static const double formatCardWidth = 103;
  static const double formatCardHeight = 80;
  static const double formatGutter = 9;
  static const double sideMargin = 16;
  static const double dividerThickness = 1;
}
