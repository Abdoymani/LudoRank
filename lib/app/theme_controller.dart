import 'package:flutter/material.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';

/// Light/dark mode, and a colour and a background for each of the two
/// looks: "تلقائي" switches between the light look and the dark look.
class ThemeController extends ChangeNotifier {
  final AppSettings _settings;

  late ThemeMode _themeMode;
  late AppThemePreset _lightPreset;
  late AppThemePreset _darkPreset;
  late AppBackground _lightBackground;
  late AppBackground _darkBackground;

  ThemeController({required AppSettings settings}) : _settings = settings {
    _themeMode = _parseThemeMode(_settings.themeMode);
    _lightPreset = AppThemePreset.byId(_settings.themePreset);
    _darkPreset = AppThemePreset.byId(_settings.themePresetDark);
    _lightBackground = AppBackground.byId(_settings.themeBackground);
    _darkBackground = AppBackground.byId(_settings.themeBackgroundDark);
  }

  ThemeMode get themeMode => _themeMode;

  /// The colour scheme (accent and tinted backgrounds) of the
  /// [brightness] look.
  AppThemePreset presetFor(Brightness brightness) =>
      brightness == Brightness.dark ? _darkPreset : _lightPreset;

  /// The pattern behind the pages in the [brightness] look.
  AppBackground backgroundFor(Brightness brightness) =>
      brightness == Brightness.dark ? _darkBackground : _lightBackground;

  ThemeMode _parseThemeMode(dynamic value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;

    final savedValue = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };

    // Save the new setting before updating the UI.
    await _settings.setThemeMode(savedValue);

    _themeMode = mode;
    notifyListeners();
  }

  /// Sets the colour of the [only] look, or of both when null.
  Future<void> setPreset(AppThemePreset preset, {Brightness? only}) async {
    final light = only != Brightness.dark && _lightPreset.id != preset.id;
    final dark = only != Brightness.light && _darkPreset.id != preset.id;
    if (!light && !dark) return;

    if (light) _lightPreset = preset;
    if (dark) _darkPreset = preset;
    // Both are written: an unsaved dark look reads the light key, so a
    // light-only change must pin the dark one too.
    await _settings.setThemePreset(_lightPreset.id);
    await _settings.setThemePresetDark(_darkPreset.id);
    notifyListeners();
  }

  /// Sets the background of the [only] look, or of both when null.
  Future<void> setBackground(
    AppBackground background, {
    Brightness? only,
  }) async {
    final light = only != Brightness.dark && _lightBackground != background;
    final dark = only != Brightness.light && _darkBackground != background;
    if (!light && !dark) return;

    if (light) _lightBackground = background;
    if (dark) _darkBackground = background;
    await _settings.setThemeBackground(_lightBackground.id);
    await _settings.setThemeBackgroundDark(_darkBackground.id);
    notifyListeners();
  }

  /// Back to the default colours and no pattern in both looks (the
  /// light/dark choice stays).
  Future<void> resetLook() async {
    await setPreset(AppThemePreset.gold);
    await setBackground(AppBackground.none);
  }
}
