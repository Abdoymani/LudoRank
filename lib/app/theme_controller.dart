import 'package:flutter/material.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';

class ThemeController extends ChangeNotifier {
  final AppSettings _settings;

  late ThemeMode _themeMode;
  late AppThemePreset _preset;
  late AppBackground _background;

  ThemeController({required AppSettings settings}) : _settings = settings {
    _themeMode = _parseThemeMode(_settings.themeMode);
    _preset = AppThemePreset.byId(_settings.themePreset);
    _background = AppBackground.byId(_settings.themeBackground);
  }

  ThemeMode get themeMode => _themeMode;

  /// The colour scheme (accent and tinted backgrounds).
  AppThemePreset get preset => _preset;

  /// The pattern behind the pages.
  AppBackground get background => _background;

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

  Future<void> setPreset(AppThemePreset preset) async {
    if (_preset.id == preset.id) return;

    await _settings.setThemePreset(preset.id);

    _preset = preset;
    notifyListeners();
  }

  Future<void> setBackground(AppBackground background) async {
    if (_background == background) return;

    await _settings.setThemeBackground(background.id);

    _background = background;
    notifyListeners();
  }

  /// Back to the default colours and no pattern (the light/dark choice
  /// stays).
  Future<void> resetLook() async {
    await setPreset(AppThemePreset.gold);
    await setBackground(AppBackground.none);
  }
}
