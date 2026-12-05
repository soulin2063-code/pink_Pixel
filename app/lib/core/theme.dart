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
    const background = Color(0xFF07110D);
    const surface = Color(0xFF0F1F19);
    const surfaceContainer = Color(0xFF152922);
    const surfaceInput = Color(0xFF12241D);
    const primary = Color(0xFF34D399);
    const onPrimaryDark = Color(0xFF032217);
    const primaryContainer = Color(0xFF133D2E);
    const onPrimaryContainer = Color(0xFFD1FAE5);
    const outline = Color(0xFF2B5747);
    const outlineVariant = Color(0xFF1F4235);
    const onSurface = Color(0xFFF4FAF7);
    const muted = Color(0xFFB7CDC3);
    const errorColor = Color(0xFFFCA5A5);
    const onErrorDark = Color(0xFF450A0A);

    final colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: onPrimaryDark,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      secondary: const Color(0xFF5EEAD4),
      onSecondary: onPrimaryDark,
      secondaryContainer: const Color(0xFF134E4A),
      onSecondaryContainer: const Color(0xFFCCFBF1),
      tertiary: const Color(0xFFE6F76A),
      onTertiary: const Color(0xFF07150F),
      surface: surface,
      onSurface: onSurface,
      surfaceContainerHighest: surfaceContainer,
      onSurfaceVariant: muted,
      error: errorColor,
      onError: onErrorDark,
      errorContainer: const Color(0xFF7F1D1D),
      onErrorContainer: const Color(0xFFFEE2E2),
      outline: outline,
      outlineVariant: outlineVariant,
    );

    final baseDark = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
      fontFamily: DesignTokens.fontFamily,
    );

    return baseDark.copyWith(
      textTheme: baseDark.textTheme.apply(
        bodyColor: onSurface,
        displayColor: onSurface,
      ),
      iconTheme: const IconThemeData(color: onSurface),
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
          side: const BorderSide(color: outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceContainer,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: baseDark.textTheme.titleLarge?.copyWith(
          color: onSurface,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: baseDark.textTheme.bodyMedium?.copyWith(
          color: muted,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: outlineVariant),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceContainer,
        surfaceTintColor: Colors.transparent,
        textStyle: baseDark.textTheme.bodyMedium?.copyWith(color: onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: outlineVariant),
        ),
      ),
      dividerTheme: const DividerThemeData(color: outlineVariant),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimaryDark,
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
          foregroundColor: onSurface,
          side: const BorderSide(color: outline),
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
          foregroundColor: primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: onSurface,
          minimumSize: const Size(48, 48),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        minTileHeight: 48,
        textColor: onSurface,
        iconColor: muted,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: surfaceContainer,
        contentTextStyle: TextStyle(color: onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceInput,
        labelStyle: const TextStyle(color: muted),
        hintStyle: const TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: errorColor),
        ),
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
    );
  }
}
