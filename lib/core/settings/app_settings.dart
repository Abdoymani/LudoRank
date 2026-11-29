import 'package:shared_preferences/shared_preferences.dart';

/// Small key-value settings store for user preferences
/// (theme mode, colours, background, sound and interface sounds on/off).
///
/// Backed by `shared_preferences`, which replaced Hive in this app.
/// Game data itself lives in the Drift database, not here.
class AppSettings {
  static const String themeModeKey = 'theme_mode';
  static const String soundEnabledKey = 'sound_enabled';
  static const String uiSoundEnabledKey = 'ui_sound_enabled';
  static const String themePresetKey = 'theme_preset';
  static const String themeBackgroundKey = 'theme_background';

  final SharedPreferences _prefs;

  AppSettings(this._prefs);

  static Future<AppSettings> load() async {
    return AppSettings(await SharedPreferences.getInstance());
  }

  /// 'light', 'dark' or 'system' (default).
  String get themeMode => _prefs.getString(themeModeKey) ?? 'system';

  Future<void> setThemeMode(String value) =>
      _prefs.setString(themeModeKey, value);

  /// Id of the colour preset (see `AppThemePreset`), 'gold' by default.
  String get themePreset => _prefs.getString(themePresetKey) ?? 'gold';

  Future<void> setThemePreset(String value) =>
      _prefs.setString(themePresetKey, value);

  /// Id of the background pattern (see `AppBackground`), 'none' by default.
  String get themeBackground => _prefs.getString(themeBackgroundKey) ?? 'none';

  Future<void> setThemeBackground(String value) =>
      _prefs.setString(themeBackgroundKey, value);

  bool get soundEnabled => _prefs.getBool(soundEnabledKey) ?? true;

  Future<void> setSoundEnabled(bool value) =>
      _prefs.setBool(soundEnabledKey, value);

  /// Interface sounds (buttons, pages, sheets) on top of [soundEnabled].
  bool get uiSoundEnabled => _prefs.getBool(uiSoundEnabledKey) ?? true;

  Future<void> setUiSoundEnabled(bool value) =>
      _prefs.setBool(uiSoundEnabledKey, value);
}
