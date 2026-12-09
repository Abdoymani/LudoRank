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
  static const String themePresetDarkKey = 'theme_preset_dark';
  static const String themeBackgroundDarkKey = 'theme_background_dark';
  static const String lastBackupAtKey = 'last_backup_at';
  static const String backupReminderSnoozedUntilKey =
      'backup_reminder_snoozed_until';
  static const String twoPlayerColorPairKey = 'two_player_color_pair';
  static const String threePlayerColorSetKey = 'three_player_color_set';

  final SharedPreferences _prefs;

  AppSettings(this._prefs);

  static Future<AppSettings> load() async {
    return AppSettings(await SharedPreferences.getInstance());
  }

  /// 'light', 'dark' or 'system' (default).
  String get themeMode => _prefs.getString(themeModeKey) ?? 'system';

  Future<void> setThemeMode(String value) =>
      _prefs.setString(themeModeKey, value);

  /// Id of the colour preset of the light look (see `AppThemePreset`),
  /// 'gold' by default. Before 2026-12-09 it was the one look of both.
  String get themePreset => _prefs.getString(themePresetKey) ?? 'gold';

  Future<void> setThemePreset(String value) =>
      _prefs.setString(themePresetKey, value);

  /// Id of the background pattern of the light look (see
  /// `AppBackground`), 'none' by default.
  String get themeBackground => _prefs.getString(themeBackgroundKey) ?? 'none';

  Future<void> setThemeBackground(String value) =>
      _prefs.setString(themeBackgroundKey, value);

  /// The dark look's colour preset. Until it is chosen it is the light
  /// one, so a look saved before the split stays the same in both.
  String get themePresetDark =>
      _prefs.getString(themePresetDarkKey) ?? themePreset;

  Future<void> setThemePresetDark(String value) =>
      _prefs.setString(themePresetDarkKey, value);

  /// The dark look's background pattern (the light one until chosen).
  String get themeBackgroundDark =>
      _prefs.getString(themeBackgroundDarkKey) ?? themeBackground;

  Future<void> setThemeBackgroundDark(String value) =>
      _prefs.setString(themeBackgroundDarkKey, value);

  bool get soundEnabled => _prefs.getBool(soundEnabledKey) ?? true;

  Future<void> setSoundEnabled(bool value) =>
      _prefs.setBool(soundEnabledKey, value);

  /// Interface sounds (buttons, pages, sheets) on top of [soundEnabled].
  bool get uiSoundEnabled => _prefs.getBool(uiSoundEnabledKey) ?? true;

  Future<void> setUiSoundEnabled(bool value) =>
      _prefs.setBool(uiSoundEnabledKey, value);

  /// When the user last made a backup (export shared), or null.
  DateTime? get lastBackupAt => _readDate(lastBackupAtKey);

  Future<void> setLastBackupAt(DateTime value) =>
      _prefs.setString(lastBackupAtKey, value.toUtc().toIso8601String());

  /// The backup reminder stays hidden until then ("بعدين").
  DateTime? get backupReminderSnoozedUntil =>
      _readDate(backupReminderSnoozedUntilKey);

  Future<void> setBackupReminderSnoozedUntil(DateTime value) =>
      _prefs.setString(
        backupReminderSnoozedUntilKey,
        value.toUtc().toIso8601String(),
      );

  /// The colour pair the last 2-player match was made with (an index of
  /// SeatColors.twoPlayerPairs), 0 (green and blue) by default.
  int get twoPlayerColorPair => _prefs.getInt(twoPlayerColorPairKey) ?? 0;

  Future<void> setTwoPlayerColorPair(int value) =>
      _prefs.setInt(twoPlayerColorPairKey, value);

  /// The colours the last 3-player match was made with (an index of
  /// SeatColors.threePlayerSets), 0 (red sits out) by default.
  int get threePlayerColorSet => _prefs.getInt(threePlayerColorSetKey) ?? 0;

  Future<void> setThreePlayerColorSet(int value) =>
      _prefs.setInt(threePlayerColorSetKey, value);

  DateTime? _readDate(String key) {
    final value = _prefs.getString(key);
    return value == null ? null : DateTime.tryParse(value)?.toLocal();
  }
}
