import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSettings', () {
    test('defaults: sound on, system theme', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = await AppSettings.load();

      expect(settings.soundEnabled, isTrue);
      expect(settings.themeMode, 'system');
    });
  });

  group('SoundController', () {
    test('mute is saved and survives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = SoundController(await AppSettings.load());
      expect(controller.enabled, isTrue);

      var notified = 0;
      controller.addListener(() => notified++);
      await controller.toggle();

      expect(controller.enabled, isFalse);
      expect(notified, 1);

      final restarted = SoundController(await AppSettings.load());
      expect(restarted.enabled, isFalse);
    });

    test('every sound has its generated WAV under assets/', () {
      for (final sound in GameSound.values) {
        final file = File('assets/${sound.asset}');
        expect(file.existsSync(), isTrue, reason: sound.asset);
        final bytes = file.readAsBytesSync();
        // RIFF/WAVE, mono, 16-bit.
        expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
        expect(bytes[22], 1, reason: '${sound.asset} is mono');
        expect(bytes[34], 16, reason: '${sound.asset} is 16-bit');
        expect(bytes.length, lessThan(80 * 1024));
      }
    });

    test('vibrations follow the sound switch', () async {
      final calls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              calls.add(call.arguments);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      SharedPreferences.setMockInitialValues({});
      final controller = SoundController(await AppSettings.load());
      controller.haptic(GameHaptic.light);
      controller.haptic(GameHaptic.medium);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
      ]);

      await controller.setEnabled(false);
      controller.haptic(GameHaptic.medium);
      await Future<void>.delayed(Duration.zero);
      expect(calls, hasLength(2));
    });

    test('preload loads every step player, one player for other sounds', () {
      expect(SoundController.preloadedPlayersFor(GameSound.step), 3);
      expect(SoundController.preloadedPlayersFor(GameSound.dice), 1);
    });

    test('pool players are created one after the other', () async {
      final log = <String>[];
      Future<int> make(int n) async {
        log.add('start $n');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        log.add('end $n');
        return n;
      }

      final first = SoundController.afterPrevious(null, () => make(0));
      final second = SoundController.afterPrevious(first, () => make(1));
      final third = SoundController.afterPrevious(second, () => make(2));
      await Future.wait([first, second, third]);

      expect(log, [
        'start 0', 'end 0', 'start 1', 'end 1', 'start 2', 'end 2', //
      ]);
    });

    test('a failed player does not block the next one', () async {
      final failed = SoundController.afterPrevious<int>(
        null,
        () async => throw StateError('load failed'),
      );
      final next = SoundController.afterPrevious(failed, () async => 7);
      expect(await next, 7);
      await expectLater(failed, throwsStateError);
    });

    test('the effects context never takes audio focus from other apps', () {
      expect(
        SoundController.effectsAudioContext.android.audioFocus.name,
        'none',
      );
    });
  });

  group('ThemeController', () {
    test('reads and saves the theme through AppSettings', () async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
      final controller = ThemeController(settings: await AppSettings.load());
      expect(controller.themeMode, ThemeMode.dark);

      await controller.setThemeMode(ThemeMode.light);
      final reloaded = ThemeController(settings: await AppSettings.load());
      expect(reloaded.themeMode, ThemeMode.light);
    });
  });
}
