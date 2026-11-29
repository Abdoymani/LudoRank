import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';

/// Anything that can play a [GameSound]. Lets game logic trigger sounds
/// without depending on audio plugins (and lets tests use a fake).
abstract interface class GameSoundPlayer {
  void play(GameSound sound);

  /// A short vibration, under the same on/off switch as the sounds.
  void haptic(GameHaptic kind);
}

/// App-wide sound effects with persisted on/off switches: one for every
/// sound, and one more for the interface sounds outside the match.
///
/// Sounds are played as short effects that mix with whatever the user is
/// already listening to: on Android no audio focus is requested (so Spotify,
/// YouTube, etc. keep playing), and on iOS the `ambient` session category is
/// used (mixes with other audio and respects the silent switch).
class SoundController extends ChangeNotifier implements GameSoundPlayer {
  /// Players kept per sound, so rapid repeats (token steps) can overlap
  /// instead of cutting each other off.
  static const int _playersPerSound = 3;

  static final AudioContext effectsAudioContext = AudioContext(
    android: const AudioContextAndroid(
      audioFocus: AndroidAudioFocus.none,
      usageType: AndroidUsageType.game,
      contentType: AndroidContentType.sonification,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  /// How long a heavier interface sound keeps lighter ones quiet.
  static const Duration uiQuietWindow = Duration(milliseconds: 300);

  final AppSettings _settings;
  final DateTime Function() _now;
  final bool _playsAudio;
  final Map<GameSound, List<Future<AudioPlayer>>> _players = {};
  final Map<GameSound, int> _next = {};
  bool _enabled;
  bool _uiEnabled;
  bool _disposed = false;
  GameSound? _lastUi;
  DateTime? _lastUiAt;

  /// Sounds that passed every switch, in order. Only kept when
  /// [playsAudio] is false (tests, which have no audio plugin).
  @visibleForTesting
  final List<GameSound> debugPlayed = [];

  /// With [playsAudio] false nothing reaches the audio plugin: sounds are
  /// only recorded in [debugPlayed]. Widget tests use that.
  SoundController(
    this._settings, {
    bool playsAudio = true,
    @visibleForTesting DateTime Function()? now,
  }) : _playsAudio = playsAudio,
       _now = now ?? DateTime.now,
       _enabled = _settings.soundEnabled,
       _uiEnabled = _settings.uiSoundEnabled;

  /// The main switch: every sound and vibration.
  bool get enabled => _enabled;

  /// The interface sounds switch (buttons, pages, sheets, events outside
  /// the match). Only matters while [enabled] is on.
  bool get uiEnabled => _uiEnabled;

  /// Whether interface sounds actually play now.
  bool get uiSoundsOn => _enabled && _uiEnabled;

  Future<void> setUiEnabled(bool value) async {
    if (_uiEnabled == value) return;
    _uiEnabled = value;
    notifyListeners();
    await _settings.setUiSoundEnabled(value);
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    if (!value) unawaited(_stopAll());
    await _settings.setSoundEnabled(value);
  }

  Future<void> toggle() => setEnabled(!_enabled);

  @override
  void play(GameSound sound) {
    if (!_enabled || _disposed) return;
    if (sound.ui && !_admitUi(sound)) return;
    if (!_playsAudio) {
      debugPlayed.add(sound);
      return;
    }
    unawaited(_play(sound));
  }

  /// Interface sounds stay light: they follow their own switch, and one is
  /// skipped when a heavier one started within [uiQuietWindow] (the dialog
  /// closing right after "saved", the page sound right after the intro).
  bool _admitUi(GameSound sound) {
    if (!_uiEnabled) return false;
    final now = _now();
    final last = _lastUi;
    final lastAt = _lastUiAt;
    if (last != null &&
        lastAt != null &&
        sound.weight < last.weight &&
        now.difference(lastAt) < uiQuietWindow) {
      return false;
    }
    _lastUi = sound;
    _lastUiAt = now;
    return true;
  }

  @override
  void haptic(GameHaptic kind) {
    if (!_enabled || _disposed) return;
    unawaited(_vibrate(kind));
  }

  Future<void> _vibrate(GameHaptic kind) async {
    try {
      switch (kind) {
        case GameHaptic.light:
          await HapticFeedback.lightImpact();
        case GameHaptic.medium:
          await HapticFeedback.mediumImpact();
      }
    } catch (error) {
      debugPrint('Haptic ${kind.name} failed: $error');
    }
  }

  /// How many players [preload] loads for [sound]. Steps play in quick
  /// succession and rotate through the whole pool during the first move,
  /// so all of their players are loaded up front.
  /// Button taps can come just as fast, so theirs are loaded too.
  @visibleForTesting
  static int preloadedPlayersFor(GameSound sound) {
    return sound == GameSound.step || sound == GameSound.uiTap
        ? _playersPerSound
        : 1;
  }

  /// The order [preload] loads sounds in: the splash's intro first (it
  /// plays right away), then button taps, then the rest.
  @visibleForTesting
  static List<GameSound> get preloadOrder => [
    GameSound.uiIntro,
    GameSound.uiTap,
    for (final sound in GameSound.values)
      if (sound != GameSound.uiIntro && sound != GameSound.uiTap) sound,
  ];

  /// Loads every sound once (asset copy + native decode), so the first roll
  /// and the first token steps play on time instead of after a load.
  /// Sounds load one after another, never at the same time.
  Future<void> preload() async {
    if (!_playsAudio) return;
    for (final sound in preloadOrder) {
      if (_disposed) return;
      try {
        await _playerAt(sound, preloadedPlayersFor(sound) - 1);
      } catch (error) {
        debugPrint('Sound ${sound.name} preload failed: $error');
      }
    }
  }

  /// Returns pool slot [index] for [sound], creating it with its source
  /// already loaded. Players are reused: replaying is stop + resume, never a
  /// new load, which is what made step sounds lag behind the token.
  Future<AudioPlayer> _playerAt(GameSound sound, int index) {
    final pool = _players.putIfAbsent(sound, () => <Future<AudioPlayer>>[]);
    while (pool.length <= index) {
      final slot = pool.length;
      // Players of one sound share a single native sound id, which exists
      // only once the first player has finished loading. A player created
      // while that load is still running gets no sound id and then plays
      // nothing, ever (so only every third step tick was heard). Each slot
      // therefore waits for the one before it.
      final created = afterPrevious(
        slot == 0 ? null : pool[slot - 1],
        () => _createPlayer(sound),
      );
      pool.add(created);
      // A failed load is retried on the next play instead of staying broken.
      unawaited(
        created.then<void>(
          (_) {},
          onError: (Object _) {
            if (slot < pool.length && identical(pool[slot], created)) {
              pool.removeRange(slot, pool.length);
            }
          },
        ),
      );
    }
    return pool[index];
  }

  /// Runs [create] once [previous] has finished (whether it worked or not).
  @visibleForTesting
  static Future<T> afterPrevious<T>(
    Future<Object?>? previous,
    Future<T> Function() create,
  ) async {
    if (previous != null) {
      try {
        await previous;
      } catch (_) {}
    }
    return create();
  }

  Future<AudioPlayer> _createPlayer(GameSound sound) async {
    final player = AudioPlayer()
      // Effects never read their position. The default updater asks the
      // platform for it on every frame while "playing" (and low-latency
      // players never report completion), which kept the app drawing
      // frames non-stop: that is lag and battery for nothing.
      ..positionUpdater = null;
    await player.setAudioContext(effectsAudioContext);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setVolume(sound.volume);
    await player.setSource(AssetSource(sound.asset));
    return player;
  }

  Future<void> _play(GameSound sound) async {
    try {
      final index = _next[sound] ?? 0;
      _next[sound] = (index + 1) % _playersPerSound;

      final player = await _playerAt(sound, index);
      if (!_enabled || _disposed) return;
      // Low-latency players never report completion, so always stop first:
      // it rewinds the loaded sound and lets resume() start a fresh stream.
      // stop() must finish before resume(): AudioPlayer.stop() skips the
      // native stop when a resume() was asked for meanwhile, and the
      // sound would then never play again.
      await player.stop();
      await player.resume();
    } catch (error) {
      // Sound is never allowed to break the game.
      debugPrint('Sound ${sound.name} failed: $error');
    }
  }

  Future<void> _stopAll() async {
    for (final pool in _players.values) {
      for (final pending in pool) {
        try {
          await (await pending).stop();
        } catch (_) {}
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final pool in _players.values) {
      for (final pending in pool) {
        unawaited(pending.then((player) => player.dispose(), onError: (_) {}));
      }
    }
    _players.clear();
    super.dispose();
  }
}
