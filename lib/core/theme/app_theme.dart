import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'snap_tokens.dart';

/// Theme built from the brand design tokens. Dark first, light optional.
class AppTheme {
  const AppTheme._();

  /// One control height and one corner radius for buttons, inputs and chips, so
  /// nothing looks hand-made next to its neighbour.
  static const double controlHeight = 48;
  static const double radius = 12;

  /// One typeface for the whole interface, Arabic and Latin.
  static const String _family = 'Cairo';

  static ThemeData dark() => _build(Brightness.dark);
  static ThemeData light() => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    // The brand orange is only 2.2:1 against the light background, so the light
    // theme accents use the deeper brand orange and a darker red. Measured with
    // the WCAG contrast formula, not by eye.
    final Color accent = isDark ? AppColors.orange : AppColors.orangeDeep;
    final Color errorColor = isDark ? AppColors.danger : const Color(0xFFC62828);
    // Small orange text needs 4.5:1: #B34700 is the deepest brand-adjacent tone
    // that still reads as the brand orange (5.14:1 on the light background).
    final Color accentText = isDark ? AppColors.orange : const Color(0xFFB34700);
    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.orange,
      onPrimary: AppColors.black,
      primaryContainer: AppColors.orangeDeep,
      onPrimaryContainer: AppColors.white,
      secondary: AppColors.orangeBright,
      onSecondary: AppColors.black,
      secondaryContainer: isDark ? AppColors.surfaceDark : const Color(0xFFFFF1E0),
      onSecondaryContainer: isDark ? AppColors.white : AppColors.black,
      tertiary: AppColors.silver,
      onTertiary: AppColors.black,
      error: errorColor,
      onError: AppColors.white,
      surface: isDark ? SnapTokens.darkPage : SnapTokens.lightPage,
      onSurface: isDark ? SnapTokens.darkText : SnapTokens.lightText,
      surfaceContainerHighest: isDark ? SnapTokens.darkCard : SnapTokens.lightBlock,
      onSurfaceVariant: isDark ? SnapTokens.darkTextWeak : SnapTokens.lightTextSoft,
      outline: isDark ? SnapTokens.darkBorder : SnapTokens.lightDivider,
      outlineVariant: isDark ? SnapTokens.darkBorder : SnapTokens.lightDivider,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: isDark ? AppColors.white : AppColors.black,
      onInverseSurface: isDark ? AppColors.black : AppColors.white,
      inversePrimary: AppColors.orangeDeep,
      surfaceTint: Colors.transparent,
    );

    final TextTheme base = ThemeData(brightness: brightness).textTheme;
    final TextTheme textTheme = base
        .apply(fontFamily: _family, bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
          titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
          bodySmall: base.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      fontFamily: _family,
      textTheme: textTheme,
      visualDensity: VisualDensity.standard,
      dividerTheme: DividerThemeData(color: scheme.outline, thickness: 0.6, space: 0.6),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerHighest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? SnapTokens.darkBar : SnapTokens.lightPage,
        indicatorColor: AppColors.orange.withValues(alpha: 0.18),
        labelTextStyle: WidgetStatePropertyAll<TextStyle?>(
          textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: accent);
          }
          return IconThemeData(color: scheme.onSurfaceVariant);
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: isDark ? AppColors.black : AppColors.lightSurface,
        selectedIconTheme: IconThemeData(color: accent),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: accentText, fontWeight: FontWeight.w700),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
        indicatorColor: AppColors.orange.withValues(alpha: 0.16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.orange,
          foregroundColor: AppColors.black,
          minimumSize: const Size(64, controlHeight),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          minimumSize: const Size(64, controlHeight),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accentText,
          minimumSize: const Size(64, controlHeight),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(controlHeight, controlHeight),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? SnapTokens.darkBar : SnapTokens.lightField,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: accent, width: 1.4),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.orange,
        thumbColor: AppColors.orange,
        inactiveTrackColor: scheme.outline,
        overlayColor: AppColors.orange.withValues(alpha: 0.16),
        trackHeight: 3,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) =>
            s.contains(WidgetState.selected) ? AppColors.orange : null),
        trackColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) =>
            s.contains(WidgetState.selected) ? AppColors.orange.withValues(alpha: 0.4) : scheme.outline),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.lightSurface,
        selectedColor: AppColors.orange.withValues(alpha: 0.2),
        labelStyle: textTheme.labelMedium,
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.black,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.lightSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.lightSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll<Color>(scheme.onSurfaceVariant.withValues(alpha: 0.5)),
      ),
    );
  }
}
