import 'package:flutter/material.dart';

import 'package:ludo_rank/core/theme/app_colors.dart';

/// One colour scheme of the app: the accent colour and the tinted
/// backgrounds, each for the dark and the light look. Text colours and the
/// Ludo player colours are shared by every preset.
@immutable
class AppThemePreset {
  /// Saved in the settings; never change an id.
  final String id;

  /// Arabic name shown in the theme sheet.
  final String name;

  /// Buttons, focus, highlights (the "gold" of the default look).
  final Color accent;
  final Color accentDark;

  /// Text and icons on top of [accent].
  final Color onAccent;

  final Color darkBackground;
  final Color darkSurface;
  final Color darkBorder;
  final Color darkContainer;
  final Color onDarkContainer;

  final Color lightBackground;
  final Color lightSurface;
  final Color lightBorder;
  final Color lightContainer;
  final Color onLightContainer;

  const AppThemePreset({
    required this.id,
    required this.name,
    required this.accent,
    required this.accentDark,
    required this.onAccent,
    required this.darkBackground,
    required this.darkSurface,
    required this.darkBorder,
    required this.darkContainer,
    required this.onDarkContainer,
    required this.lightBackground,
    required this.lightSurface,
    required this.lightBorder,
    required this.lightContainer,
    required this.onLightContainer,
  });

  Color background(Brightness brightness) =>
      brightness == Brightness.dark ? darkBackground : lightBackground;

  Color surface(Brightness brightness) =>
      brightness == Brightness.dark ? darkSurface : lightSurface;

  Color border(Brightness brightness) =>
      brightness == Brightness.dark ? darkBorder : lightBorder;

  /// The default look, exactly the colours the app always had.
  static const AppThemePreset gold = AppThemePreset(
    id: 'gold',
    name: 'ذهبي',
    accent: AppColors.gold,
    accentDark: AppColors.goldDark,
    onAccent: AppColors.navy,
    darkBackground: AppColors.darkBackground,
    darkSurface: AppColors.darkSurface,
    darkBorder: AppColors.darkBorder,
    darkContainer: Color(0xFF493B25),
    onDarkContainer: Color(0xFFFFE8B8),
    lightBackground: AppColors.lightBackground,
    lightSurface: AppColors.lightSurface,
    lightBorder: AppColors.lightBorder,
    lightContainer: Color(0xFFFFE8B8),
    onLightContainer: Color(0xFF493B25),
  );

  static const AppThemePreset ocean = AppThemePreset(
    id: 'ocean',
    name: 'ياقوتي',
    accent: Color(0xFF5AA9FF),
    accentDark: Color(0xFF1F5FA8),
    onAccent: Color(0xFF08131F),
    darkBackground: Color(0xFF08121F),
    darkSurface: Color(0xFF111E30),
    darkBorder: Color(0xFF263A55),
    darkContainer: Color(0xFF1D3A5C),
    onDarkContainer: Color(0xFFCFE4FF),
    lightBackground: Color(0xFFF2F7FD),
    lightSurface: Color(0xFFFFFFFF),
    lightBorder: Color(0xFFD5E2F1),
    lightContainer: Color(0xFFD6E8FF),
    onLightContainer: Color(0xFF0F3157),
  );

  static const AppThemePreset emerald = AppThemePreset(
    id: 'emerald',
    name: 'زمردي',
    accent: Color(0xFF3FCB8B),
    accentDark: Color(0xFF1B7A4F),
    onAccent: Color(0xFF06150E),
    darkBackground: Color(0xFF08150F),
    darkSurface: Color(0xFF10241A),
    darkBorder: Color(0xFF214634),
    darkContainer: Color(0xFF1B4632),
    onDarkContainer: Color(0xFFC8F3DD),
    lightBackground: Color(0xFFF1F8F4),
    lightSurface: Color(0xFFFFFFFF),
    lightBorder: Color(0xFFD2E6DB),
    lightContainer: Color(0xFFCDEFDD),
    onLightContainer: Color(0xFF0E3A25),
  );

  static const AppThemePreset ruby = AppThemePreset(
    id: 'ruby',
    name: 'عقيقي',
    accent: Color(0xFFF0707A),
    accentDark: Color(0xFFA32835),
    onAccent: Color(0xFF1A060A),
    darkBackground: Color(0xFF160A0D),
    darkSurface: Color(0xFF24141A),
    darkBorder: Color(0xFF4A2530),
    darkContainer: Color(0xFF55242D),
    onDarkContainer: Color(0xFFFFD9DD),
    lightBackground: Color(0xFFFBF3F4),
    lightSurface: Color(0xFFFFFFFF),
    lightBorder: Color(0xFFEBD3D7),
    lightContainer: Color(0xFFFFD6DA),
    onLightContainer: Color(0xFF4A1019),
  );

  static const AppThemePreset violet = AppThemePreset(
    id: 'violet',
    name: 'بنفسجي',
    accent: Color(0xFFB48CFF),
    accentDark: Color(0xFF5B2FB0),
    onAccent: Color(0xFF120A24),
    darkBackground: Color(0xFF0F0A1C),
    darkSurface: Color(0xFF1B1530),
    darkBorder: Color(0xFF392D5C),
    darkContainer: Color(0xFF3A2A66),
    onDarkContainer: Color(0xFFE5D8FF),
    lightBackground: Color(0xFFF7F4FD),
    lightSurface: Color(0xFFFFFFFF),
    lightBorder: Color(0xFFDDD3EE),
    lightContainer: Color(0xFFE6DAFF),
    onLightContainer: Color(0xFF2D1763),
  );

  static const List<AppThemePreset> all = <AppThemePreset>[
    gold,
    ocean,
    emerald,
    ruby,
    violet,
  ];

  /// The preset saved as [id]; the default one when it is unknown (an
  /// older or newer app version saved something else).
  static AppThemePreset byId(String? id) {
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return gold;
  }
}
