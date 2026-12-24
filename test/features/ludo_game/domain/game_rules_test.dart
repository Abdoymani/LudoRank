import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state_json_codec.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

void main() {
  group('GameRules', () {
    test('presets are valid and distinct', () {
      final rules = [for (final mode in GameMode.values) mode.rules];
      for (final r in rules) {
        expect(r.isValid, isTrue);
      }
      expect(rules.toSet(), hasLength(GameMode.values.length));
    });

    test('Hunter: one lock that opens at two captures, never closes', () {
      const r = GameRules.hunter;
      expect(r.captureCap, 2);
      expect(
        [r.homeLaneOpen(0), r.homeLaneOpen(1), r.homeLaneOpen(2)],
        [false, false, true],
      );
      expect(r.hasFinishLock, isFalse);
      expect(r.loseCaptureWhenCaptured, isFalse);
      expect(r.tokensToFinish, 2);
      expect(r.capturesMatter, isTrue);
      expect(GameRules.fast.capturesMatter, isFalse);
      expect(GameRules.twoTokens.capturesMatter, isFalse);
    });

    test('old Hunter rules stay a Hunter match', () {
      expect(GameMode.hunter.acceptsRules(GameRules.hunterV1), isTrue);
      expect(GameMode.forRules(GameRules.hunterV1), GameMode.hunter);
      expect(GameMode.fast.acceptsRules(GameRules.hunterV1), isFalse);
      expect(
        GameRules.fromJson(GameRules.hunterV1.toJson()),
        GameRules.hunterV1,
      );
    });

    test('old Hunter: two locks, count kept in 0..2', () {
      const r = GameRules.hunterV1;
      expect(r.captureCap, 2);
      expect([r.homeLaneOpen(0), r.homeLaneOpen(1)], [false, true]);
      expect([r.finishOpen(1), r.finishOpen(2)], [false, true]);
      expect(r.clampCaptures(3), 2);
      expect(r.clampCaptures(-1), 0);
      expect(r.hasFinishLock, isTrue);
    });

    test('Classic: everything open from the start', () {
      const r = GameRules.classic;
      expect(r.captureCap, 0);
      expect(r.homeLaneOpen(0), isTrue);
      expect(r.finishOpen(0), isTrue);
    });

    test('Master: Classic, but one capture opens the home lane for good', () {
      const r = GameRules.master;
      expect([r.homeLaneOpen(0), r.homeLaneOpen(1)], [false, true]);
      expect(r.captureCap, 1);
      expect(r.loseCaptureWhenCaptured, isFalse);
      expect(r.hasFinishLock, isFalse);
      expect(r.capturesMatter, isFalse);
      // Everything else is Classic.
      expect(
        GameRules.fromJson({...r.toJson(), 'capturesToOpenHomeLane': 0}),
        GameRules.classic,
      );
    });

    test('json round-trip, strict on bad data', () {
      for (final mode in GameMode.values) {
        expect(GameRules.fromJson(mode.rules.toJson()), mode.rules);
      }

      final missing = GameRules.fast.toJson()..remove('tokensToFinish');
      expect(() => GameRules.fromJson(missing), throwsFormatException);

      final invalid = GameRules.fast.toJson()..['tokensToFinish'] = 5;
      expect(() => GameRules.fromJson(invalid), throwsFormatException);
    });
  });

  group('GameMode', () {
    test('isLegacy: only an earlier preset of the same mode', () {
      expect(GameMode.hunter.isLegacy(GameRules.hunterV1), isTrue);
      expect(GameMode.hunter.isLegacy(GameRules.hunter), isFalse);
      expect(GameMode.fast.isLegacy(GameRules.hunterV1), isFalse);
      for (final mode in GameMode.values) {
        expect(mode.isLegacy(mode.rules), isFalse, reason: mode.id);
      }
    });

    test('ids are stable', () {
      expect(GameMode.values.map((m) => m.id), [
        'fast',
        'classic',
        'two_tokens',
        'hunter',
        'master',
      ]);
      expect(GameMode.fromId('hunter'), GameMode.hunter);
      expect(GameMode.fromId('arrows'), isNull);
      expect(GameMode.forRules(GameRules.classic), GameMode.classic);
    });

    test('a set is stored in enum order and read back', () {
      expect(
        GameModeSet.encode({GameMode.hunter, GameMode.fast}),
        'fast,hunter',
      );
      expect(GameModeSet.decode('hunter,fast'), {
        GameMode.fast,
        GameMode.hunter,
      });
      expect(GameModeSet.decode('fast,arrows'), {GameMode.fast});
      expect(GameModeSet.decode(''), {GameMode.fast});
      expect(GameModeSet.decode(null), {GameMode.fast});
    });
  });

  group('snapshot format', () {
    test('every mode survives a round-trip with its rules', () {
      for (final mode in GameMode.values) {
        final engine = LudoGameEngine(
          initialState: LudoGameState.initial(
            players: [_player('a', 1, LudoPlayerColor.green)],
            rules: mode.rules,
          ),
        )..startGame();

        final restored = LudoGameStateJsonCodec.decode(
          LudoGameStateJsonCodec.encode(engine.state),
        );
        expect(restored, engine.state);
        expect(restored.rules, mode.rules);
      }
    });

    test('a version 1 snapshot is read as Fast with its capture', () {
      final v2 =
          jsonDecode(
                LudoGameStateJsonCodec.encode(
                  LudoGameState.initial(
                    players: [
                      _player('a', 1, LudoPlayerColor.green, captures: 1),
                      _player('b', 2, LudoPlayerColor.blue),
                    ],
                  ),
                ),
              )
              as Map<String, dynamic>;

      // Rewrite it the way version 1 stored it.
      final state = v2['state'] as Map<String, dynamic>;
      state.remove('rules');
      for (final p in (state['players'] as List).cast<Map<String, dynamic>>()) {
        p['hasCaptured'] = (p.remove('captureCount') as int) > 0;
      }
      v2['formatVersion'] = 1;

      final restored = LudoGameStateJsonCodec.decode(jsonEncode(v2));
      expect(restored.rules, GameRules.fast);
      expect(restored.players.map((p) => p.captureCount), [1, 0]);
    });

    test('a capture count outside the rules is rejected', () {
      final map =
          jsonDecode(
                LudoGameStateJsonCodec.encode(
                  LudoGameState.initial(
                    players: [_player('a', 1, LudoPlayerColor.green)],
                  ),
                ),
              )
              as Map<String, dynamic>;
      ((map['state'] as Map)['players'] as List).first['captureCount'] = 2;

      expect(
        () => LudoGameStateJsonCodec.decode(jsonEncode(map)),
        throwsFormatException,
      );
    });
  });
}

LudoPlayer _player(
  String id,
  int seat,
  LudoPlayerColor color, {
  int captures = 0,
}) {
  return LudoPlayer(
    id: id,
    playerId: id,
    name: id,
    color: color,
    seat: seat,
    captureCount: captures,
    tokens: [
      for (var i = 0; i < 4; i++)
        LudoToken(
          id: '$id-token-$i',
          playerId: id,
          tokenIndex: i,
          position: const Position(row: 0, column: 0),
          positionInPath: -1,
          state: LudoTokenState.initial,
        ),
    ],
  );
}
