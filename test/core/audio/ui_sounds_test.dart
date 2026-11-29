import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';

import '../../helpers/test_app.dart';

class _FakeSounds implements GameSoundPlayer {
  final played = <GameSound>[];

  @override
  void play(GameSound sound) => played.add(sound);

  @override
  void haptic(GameHaptic kind) {}
}

void main() {
  group('interface sound switches', () {
    Future<SoundController> controller({
      Map<String, Object> prefs = const {},
      DateTime Function()? now,
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      return SoundController(
        await AppSettings.load(),
        playsAudio: false,
        now: now,
      );
    }

    test('are on by default, and the switch is saved', () async {
      final sounds = await controller();
      expect(sounds.uiEnabled, isTrue);
      expect(sounds.uiSoundsOn, isTrue);

      await sounds.setUiEnabled(false);
      expect(sounds.uiSoundsOn, isFalse);
      expect((await AppSettings.load()).uiSoundEnabled, isFalse);

      final restarted = await controller(
        prefs: {AppSettings.uiSoundEnabledKey: false},
      );
      expect(restarted.uiEnabled, isFalse);
    });

    test('turning interface sounds off keeps the game sounds', () async {
      final sounds = await controller(
        prefs: {AppSettings.uiSoundEnabledKey: false},
      );
      sounds.play(GameSound.uiTap);
      sounds.play(GameSound.dice);
      sounds.play(GameSound.step);
      expect(sounds.debugPlayed, [GameSound.dice, GameSound.step]);
    });

    test('the main switch silences interface sounds too', () async {
      final sounds = await controller(prefs: {'sound_enabled': false});
      sounds.play(GameSound.uiIntro);
      sounds.play(GameSound.uiTap);
      expect(sounds.debugPlayed, isEmpty);
      expect(sounds.uiSoundsOn, isFalse);
    });

    test('a lighter interface sound right after a heavier one is skipped', () {
      var clock = DateTime(2026, 1, 1);
      return controller(now: () => clock).then((sounds) {
        sounds.play(GameSound.uiTap); // weight 0
        sounds.play(GameSound.uiSuccess); // heavier: plays
        sounds.play(GameSound.uiSheetClose); // lighter, same moment: skipped
        clock = clock.add(const Duration(milliseconds: 100));
        sounds.play(GameSound.uiForward); // still inside the window
        clock = clock.add(SoundController.uiQuietWindow);
        sounds.play(GameSound.uiBack); // window over: plays
        sounds.play(GameSound.uiTap); // lighter than back, right away
        // Game sounds are never held back.
        sounds.play(GameSound.capture);

        expect(sounds.debugPlayed, [
          GameSound.uiTap,
          GameSound.uiSuccess,
          GameSound.uiBack,
          GameSound.capture,
        ]);
      });
    });

    test('taps of the same weight are never skipped', () async {
      final sounds = await controller();
      for (var i = 0; i < 5; i++) {
        sounds.play(GameSound.uiTap);
      }
      expect(sounds.debugPlayed, List.filled(5, GameSound.uiTap));
    });
  });

  group('preload', () {
    test('loads the splash intro first, then the taps, then the rest', () {
      final order = SoundController.preloadOrder;
      expect(order.take(2), [GameSound.uiIntro, GameSound.uiTap]);
      expect(order.toSet(), GameSound.values.toSet());
      expect(order.length, GameSound.values.length);
    });

    test('taps get a full pool like token steps', () {
      expect(
        SoundController.preloadedPlayersFor(GameSound.uiTap),
        SoundController.preloadedPlayersFor(GameSound.step),
      );
      expect(SoundController.preloadedPlayersFor(GameSound.uiIntro), 1);
    });

    test('interface sounds stay short and quiet next to the game', () {
      for (final sound in GameSound.values.where((s) => s.ui)) {
        expect(sound.asset, startsWith('audio/ui_'), reason: sound.name);
        expect(sound.volume, lessThanOrEqualTo(0.7), reason: sound.name);
      }
      expect(GameSound.uiTap.volume, lessThan(GameSound.step.volume));
      expect(
        GameSound.values.where((s) => !s.ui).every((s) => s.weight == 0),
        isTrue,
      );
    });
  });

  group('button clicks', () {
    Future<_FakeSounds> pump(
      WidgetTester tester,
      Widget body, {
      bool on = true,
    }) async {
      final sounds = _FakeSounds();
      await tester.pumpWidget(
        MaterialApp(
          theme: withUiSounds(ThemeData(), sounds, on: on),
          home: Scaffold(body: body),
        ),
      );
      return sounds;
    }

    testWidgets('every kind of button clicks once per press', (tester) async {
      final sounds = await pump(
        tester,
        ListView(
          children: [
            FilledButton(onPressed: () {}, child: const Text('filled')),
            TextButton(onPressed: () {}, child: const Text('text')),
            IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
            ListTile(onTap: () {}, title: const Text('tile')),
            ChoiceChip(
              label: const Text('chip'),
              selected: false,
              onSelected: (_) {},
            ),
          ],
        ),
      );

      for (final finder in [
        find.text('filled'),
        find.text('text'),
        find.byIcon(Icons.add),
        find.text('tile'),
        find.text('chip'),
      ]) {
        await tester.tap(finder);
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(sounds.played, List.filled(5, GameSound.uiTap));
    });

    testWidgets('a disabled button or a scroll makes no click', (tester) async {
      final sounds = await pump(
        tester,
        ListView(
          children: [
            const FilledButton(onPressed: null, child: Text('off')),
            for (var i = 0; i < 30; i++)
              ListTile(onTap: () {}, title: Text('row $i')),
          ],
        ),
      );

      await tester.tap(find.text('off'));
      await tester.pump();
      await tester.drag(find.text('row 3'), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(sounds.played, isEmpty);
    });

    test('while on, buttons and tiles skip the system click', () {
      final sounds = _FakeSounds();
      final on = withUiSounds(ThemeData(), sounds, on: true);
      expect(on.filledButtonTheme.style?.enableFeedback, isFalse);
      expect(on.textButtonTheme.style?.enableFeedback, isFalse);
      expect(on.iconButtonTheme.style?.enableFeedback, isFalse);
      expect(on.listTileTheme.enableFeedback, isFalse);

      final off = withUiSounds(ThemeData(), sounds, on: false);
      expect(off.filledButtonTheme.style?.enableFeedback, isNull);
      expect(off.listTileTheme.enableFeedback, isNull);
    });

    test('building the theme again gives an equal theme', () {
      final sounds = _FakeSounds();
      final base = ThemeData();
      expect(
        withUiSounds(base, sounds, on: true).splashFactory,
        withUiSounds(base, sounds, on: true).splashFactory,
      );
    });
  });

  group('navigation sounds', () {
    Future<(_FakeSounds, GlobalKey<NavigatorState>)> pump(
      WidgetTester tester,
    ) async {
      final sounds = _FakeSounds();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [UiSoundObserver(sounds: () => sounds)],
          home: const Scaffold(body: Text('first')),
        ),
      );
      return (sounds, navigator);
    }

    testWidgets('pages, dialogs and sheets each have their sound', (
      tester,
    ) async {
      final (sounds, navigator) = await pump(tester);
      expect(sounds.played, isEmpty, reason: 'the first page is quiet');

      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('second')),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      showDialog<void>(
        context: navigator.currentContext!,
        builder: (_) => const AlertDialog(title: Text('dialog')),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      showModalBottomSheet<void>(
        context: navigator.currentContext!,
        builder: (_) => const Text('sheet'),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      expect(sounds.played, [
        GameSound.uiForward,
        GameSound.uiBack,
        GameSound.uiSheetOpen,
        GameSound.uiSheetClose,
        GameSound.uiSheetOpen,
        GameSound.uiSheetClose,
      ]);
    });

    testWidgets('a dropdown menu only gets the tap', (tester) async {
      final sounds = _FakeSounds();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [UiSoundObserver(sounds: () => sounds)],
          home: Scaffold(
            body: DropdownButton<int>(
              value: 1,
              items: const [
                DropdownMenuItem(value: 1, child: Text('one')),
                DropdownMenuItem(value: 2, child: Text('two')),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('one'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('two').last);
      await tester.pumpAndSettle();
      expect(sounds.played, isEmpty);
    });
  });

  group('in the app', () {
    final app = TestApp();
    setUp(app.setUp);
    tearDown(app.tearDown);

    testWidgets('the splash plays the intro and home opens without a page '
        'sound; opening a page then plays one', (tester) async {
      final sounds = sl<SoundController>();
      await sounds.setEnabled(true);

      await app.pump(tester, location: AppRoutes.splash);
      await tester.pump();
      expect(sounds.debugPlayed, [GameSound.uiIntro]);

      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(sounds.debugPlayed, [GameSound.uiIntro]);

      // The quiet window runs on the real clock (pumps only move the fake
      // one), so let it pass before the next, lighter sound.
      await tester.runAsync(
        () => Future<void>.delayed(SoundController.uiQuietWindow),
      );
      GoRouter.of(
        tester.element(find.byType(Scaffold).first),
      ).push(AppRoutes.players);
      await tester.pumpAndSettle();
      expect(sounds.debugPlayed, [GameSound.uiIntro, GameSound.uiForward]);
    });
  });
}
