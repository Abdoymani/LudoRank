import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_theme_preset.dart';

abstract final class AppTheme {
  // =========================
  // Default look (gold)
  // =========================
  static ThemeData get light =>
      forPreset(AppThemePreset.gold, Brightness.light);

  static ThemeData get dark => forPreset(AppThemePreset.gold, Brightness.dark);

  // =========================
  // Any colour preset
  // =========================
  static ThemeData forPreset(AppThemePreset preset, Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    return _buildTheme(
      preset: preset,
      brightness: brightness,
      background: preset.background(brightness),
      surface: preset.surface(brightness),
      text: isDark ? AppColors.darkText : AppColors.lightText,
      secondaryText: isDark
          ? AppColors.darkTextSecondary
          : AppColors.lightTextSecondary,
      border: preset.border(brightness),
    );
  }

  // =========================
  // Shared Theme Builder
  // =========================
  static ThemeData _buildTheme({
    required AppThemePreset preset,
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color text,
    required Color secondaryText,
    required Color border,
  }) {
    final isDark = brightness == Brightness.dark;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: preset.accent,
      onPrimary: preset.onAccent,
      secondary: preset.accentDark,
      onSecondary: Colors.white,
      error: const Color(0xFFE45B64),
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      // Supporting colors for Material components.
      primaryContainer: isDark ? preset.darkContainer : preset.lightContainer,
      onPrimaryContainer: isDark
          ? preset.onDarkContainer
          : preset.onLightContainer,
      secondaryContainer: isDark
          ? const Color(0xFF303B50)
          : const Color(0xFFE8EDF5),
      onSecondaryContainer: text,
      tertiary: isDark ? const Color(0xFF8DB8F5) : const Color(0xFF356FB8),
      onTertiary: Colors.white,
      errorContainer: isDark
          ? const Color(0xFF542B32)
          : const Color(0xFFFFDAD9),
      onErrorContainer: isDark
          ? const Color(0xFFFFDAD9)
          : const Color(0xFF410E0B),
      outline: border,
      outlineVariant: border,
      shadow: Colors.black,
      scrim: Colors.black54,
      inverseSurface: isDark ? AppColors.lightSurface : AppColors.darkSurface,
      onInverseSurface: isDark ? AppColors.lightText : AppColors.darkText,
      inversePrimary: preset.accentDark,
      surfaceTint: preset.accent,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,

      // App Bar
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: 0,
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: text),
      ),

      // Cards
      cardTheme: CardThemeData(
        color: surface,
        elevation: isDark ? 1 : 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border, width: 1),
        ),
        surfaceTintColor: Colors.transparent,
      ),

      // Text
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          color: text,
          fontSize: 28,
          fontWeight: FontWeight.bold,
        ),
        headlineMedium: TextStyle(
          color: text,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        titleLarge: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        titleMedium: TextStyle(
          color: text,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(color: text, fontSize: 16),
        bodyMedium: TextStyle(color: secondaryText, fontSize: 14),
        bodySmall: TextStyle(color: secondaryText, fontSize: 12),
      ),

      // Elevated Buttons
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: preset.accent,
          foregroundColor: preset.onAccent,
          elevation: 0,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      ),

      // Outlined Buttons
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: border),
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),

      // Text Fields
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: secondaryText),
        labelStyle: TextStyle(color: secondaryText),
        prefixIconColor: secondaryText,
        suffixIconColor: secondaryText,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: preset.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE45B64)),
        ),
      ),

      // Dividers
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),

      // Floating Action Button
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: preset.accent,
        foregroundColor: preset.onAccent,
        elevation: 2,
      ),

      // Dialogs
      // Dialogs: 16 from the sides (the default 40 left a 412dp phone a
      // 332dp dialog), at least 360 so short confirms do not shrink to
      // their text, and at most 520 on tablets. Both limits are capped
      // by the space there is (a 360dp phone gets 328).
      dialogTheme: DialogThemeData(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        constraints: const BoxConstraints(minWidth: 360, maxWidth: 520),
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border),
        ),
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        contentTextStyle: TextStyle(color: secondaryText, fontSize: 14),
      ),

      // Snackbars
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? const Color(0xFF26334A)
            : const Color(0xFF26334A),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),

      // Icons
      iconTheme: IconThemeData(color: secondaryText),

      // List Tiles
      listTileTheme: ListTileThemeData(
        iconColor: secondaryText,
        textColor: text,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
