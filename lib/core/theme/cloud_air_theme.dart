import 'package:material_ui/material_ui.dart';

import 'cloud_air_tokens.dart';

/// Builds and caches Material 3 light and dark [ThemeData] configured with the
/// Cloud Air design language.
abstract final class CloudAirTheme {
  static final ThemeData _light = _build(Brightness.light, CloudAirTokens.light);
  static final ThemeData _dark = _build(Brightness.dark, CloudAirTokens.dark);

  /// Cached light theme instance.
  static ThemeData light() => _light;

  /// Cached dark theme instance.
  static ThemeData dark() => _dark;

  static ThemeData _build(Brightness brightness, CloudAirTokens tokens) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.brand,
      onPrimary: Colors.white,
      primaryContainer: tokens.brandSoft,
      onPrimaryContainer: tokens.brandText,
      secondary: tokens.brandText,
      onSecondary: Colors.white,
      secondaryContainer: tokens.surfaceVariant,
      onSecondaryContainer: tokens.ink,
      error: tokens.danger,
      onError: Colors.white,
      surface: tokens.surface,
      onSurface: tokens.ink,
      surfaceContainerLowest: tokens.canvas,
      surfaceContainerLow: tokens.sidebar,
      surfaceContainer: tokens.surface,
      surfaceContainerHigh: tokens.surfaceVariant,
      onSurfaceVariant: tokens.inkSecondary,
      outline: tokens.hairline,
      outlineVariant: tokens.hairline,
    );

    final baseTextTheme = isDark
        ? ThemeData.dark(useMaterial3: true).textTheme
        : ThemeData.light(useMaterial3: true).textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvas,
      dividerColor: tokens.hairline,
      extensions: [tokens],
      textTheme: baseTextTheme.apply(
        bodyColor: tokens.ink,
        displayColor: tokens.ink,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: tokens.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
          side: isDark
              ? BorderSide(color: tokens.hairline)
              : BorderSide.none,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? tokens.surfaceVariant : tokens.canvas,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: tokens.inkTertiary, fontSize: 14),
        labelStyle: TextStyle(color: tokens.inkSecondary, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          borderSide: BorderSide(color: tokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          borderSide: BorderSide(color: tokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          borderSide: BorderSide(color: tokens.brand, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          borderSide: BorderSide(color: tokens.danger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          borderSide: BorderSide(color: tokens.danger, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: tokens.brand,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.ink,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: tokens.hairline),
          backgroundColor: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(CloudAirTokens.radiusSheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? tokens.surfaceVariant : const Color(0xFF1F2430),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        ),
      ),
    );
  }
}
