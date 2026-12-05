import 'package:flutter/material.dart';

import 'design_tokens.g.dart';

class AppTheme {
  const AppTheme._();

  static const Color primary = DesignTokens.primary;
  static const Color primaryDark = DesignTokens.primaryDark;
  static const Color primarySoft = DesignTokens.primarySoft;
  static const Color accent = DesignTokens.accent;
  static const Color success = DesignTokens.success;
  static const Color warning = DesignTokens.warning;
  static const Color danger = DesignTokens.danger;
  static const Color info = DesignTokens.info;
  static const Color onPrimary = DesignTokens.onPrimary;
  static const Color secondary = primaryDark;
  static const Color onSecondary = DesignTokens.onPrimary;
  static const Color surface = DesignTokens.surface;
  static const Color surfaceContainer = DesignTokens.background;
  static const Color scaffoldBackground = DesignTokens.background;
  static const Color onSurface = DesignTokens.onSurface;
  static const Color onSurfaceMuted = DesignTokens.textMuted;
  static const Color error = danger;
  static const Color onError = DesignTokens.onError;
  static const Color outline = DesignTokens.border;

  static ThemeData light() {
    final colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: primarySoft,
      onPrimaryContainer: primaryDark,
      secondary: secondary,
      onSecondary: onSecondary,
      secondaryContainer: primarySoft,
      onSecondaryContainer: primaryDark,
      surface: surface,
      onSurface: onSurface,
      surfaceContainerHighest: surfaceContainer,
      onSurfaceVariant: onSurfaceMuted,
      error: error,
      onError: onError,
      errorContainer: DesignTokens.dangerSoft,
      onErrorContainer: DesignTokens.onErrorContainer,
      outline: outline,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      visualDensity: VisualDensity.standard,
      fontFamily: DesignTokens.fontFamily,
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
          side: const BorderSide(color: outline),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 20,
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusInput),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 20,
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusInput),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      listTileTheme: const ListTileThemeData(minTileHeight: 48),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusInput),
          borderSide: const BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
    );
  }

  static ThemeData dark() {
    const background = DesignTokens.darkBackground;
    const surface = DesignTokens.darkSurface;
    const surfaceVariant = DesignTokens.darkSurface;
    const primary = DesignTokens.darkPrimary;
    const primaryContainer = DesignTokens.darkPrimarySoft;
    const outline = DesignTokens.darkBorder;
    const onSurface = DesignTokens.darkText;
    const muted = DesignTokens.darkTextMuted;
    final colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: primaryContainer,
      onPrimaryContainer: const Color(0xFFE6F4EF),
      secondary: const Color(0xFF2F8F72),
      onSecondary: onPrimary,
      secondaryContainer: primaryContainer,
      onSecondaryContainer: const Color(0xFFE6F4EF),
      surface: surface,
      onSurface: onSurface,
      surfaceContainerHighest: surfaceVariant,
      onSurfaceVariant: muted,
      error: const Color(0xFFF87171),
      onError: const Color(0xFF450A0A),
      errorContainer: const Color(0xFF7F1D1D),
      onErrorContainer: const Color(0xFFFEE2E2),
      outline: outline,
    );
    final light = AppTheme.light();
    return light.copyWith(
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surfaceVariant,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
          side: const BorderSide(color: outline),
        ),
        margin: EdgeInsets.zero,
      ),
    );
  }
}
