import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';

void main() {
  Future<ThemeController> controller([Map<String, Object> saved = const {}]) {
    SharedPreferences.setMockInitialValues(saved);
    return AppSettings.load().then((s) => ThemeController(settings: s));
  }

  test('starts with the default look', () async {
    final c = await controller();
    expect(c.themeMode, ThemeMode.system);
    expect(c.preset, AppThemePreset.gold);
    expect(c.background, AppBackground.none);
  });

  test(
    'colour and background are saved and come back after a restart',
    () async {
      final c = await controller();
      var notified = 0;
      c.addListener(() => notified++);

      await c.setPreset(AppThemePreset.ocean);
      await c.setBackground(AppBackground.dots);
      await c.setBackground(AppBackground.dots); // same value: nothing happens
      expect(notified, 2);

      final settings = await AppSettings.load();
      final restarted = ThemeController(settings: settings);
      expect(restarted.preset, AppThemePreset.ocean);
      expect(restarted.background, AppBackground.dots);
    },
  );

  test(
    'values saved by another app version fall back to the default',
    () async {
      final c = await controller({
        'theme_preset': 'neon-pink',
        'theme_background': 'fireworks',
        'theme_mode': 'sepia',
      });
      expect(c.preset, AppThemePreset.gold);
      expect(c.background, AppBackground.none);
      expect(c.themeMode, ThemeMode.system);
    },
  );

  test('reset keeps light/dark but restores colours and background', () async {
    final c = await controller();
    await c.setThemeMode(ThemeMode.dark);
    await c.setPreset(AppThemePreset.ruby);
    await c.setBackground(AppBackground.ludo);

    await c.resetLook();
    expect(c.preset, AppThemePreset.gold);
    expect(c.background, AppBackground.none);
    expect(c.themeMode, ThemeMode.dark);
  });
}
