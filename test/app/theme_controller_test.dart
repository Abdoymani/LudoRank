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
    expect(c.presetFor(Brightness.light), AppThemePreset.gold);
    expect(c.backgroundFor(Brightness.light), AppBackground.none);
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
      expect(restarted.presetFor(Brightness.light), AppThemePreset.ocean);
      expect(restarted.backgroundFor(Brightness.light), AppBackground.dots);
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
      expect(c.presetFor(Brightness.light), AppThemePreset.gold);
      expect(c.backgroundFor(Brightness.light), AppBackground.none);
      expect(c.themeMode, ThemeMode.system);
    },
  );

  test('reset keeps light/dark but restores colours and background', () async {
    final c = await controller();
    await c.setThemeMode(ThemeMode.dark);
    await c.setPreset(AppThemePreset.ruby);
    await c.setBackground(AppBackground.ludo);

    await c.resetLook();
    expect(c.presetFor(Brightness.light), AppThemePreset.gold);
    expect(c.backgroundFor(Brightness.light), AppBackground.none);
    expect(c.themeMode, ThemeMode.dark);
  });

  test('each look keeps its own colour and background', () async {
    final c = await controller();
    await c.setPreset(AppThemePreset.ocean, only: Brightness.dark);
    await c.setBackground(AppBackground.ludo, only: Brightness.dark);
    await c.setPreset(AppThemePreset.ruby, only: Brightness.light);

    expect(c.presetFor(Brightness.light), AppThemePreset.ruby);
    expect(c.presetFor(Brightness.dark), AppThemePreset.ocean);
    expect(c.backgroundFor(Brightness.light), AppBackground.none);
    expect(c.backgroundFor(Brightness.dark), AppBackground.ludo);

    final restarted = ThemeController(settings: await AppSettings.load());
    expect(restarted.presetFor(Brightness.light), AppThemePreset.ruby);
    expect(restarted.presetFor(Brightness.dark), AppThemePreset.ocean);
    expect(restarted.backgroundFor(Brightness.dark), AppBackground.ludo);

    await c.resetLook();
    for (final look in Brightness.values) {
      expect(c.presetFor(look), AppThemePreset.gold);
      expect(c.backgroundFor(look), AppBackground.none);
    }
  });

  test(
    'changing only the light look leaves the dark one after a restart',
    () async {
      final c = await controller();
      await c.setPreset(AppThemePreset.ocean, only: Brightness.light);
      await c.setBackground(AppBackground.dots, only: Brightness.light);

      final restarted = ThemeController(settings: await AppSettings.load());
      expect(restarted.presetFor(Brightness.light), AppThemePreset.ocean);
      expect(restarted.backgroundFor(Brightness.light), AppBackground.dots);
      expect(restarted.presetFor(Brightness.dark), AppThemePreset.gold);
      expect(restarted.backgroundFor(Brightness.dark), AppBackground.none);
    },
  );

  test('a look saved before the split stays the same in both', () async {
    final c = await controller({
      'theme_preset': 'emerald',
      'theme_background': 'dots',
    });
    for (final look in Brightness.values) {
      expect(c.presetFor(look), AppThemePreset.emerald);
      expect(c.backgroundFor(look), AppBackground.dots);
    }
  });
}
