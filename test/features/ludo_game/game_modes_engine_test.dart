import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_state_normalizer.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_move_tracer.dart';

/// Rule tests for every game mode other than Fast (Fast keeps its own
/// tests in ludo_game_engine_test.dart and engine_regressions_test.dart).
void main() {
  final green = LudoPaths.green;
  final yellow = LudoPaths.yellow;

  /// Yellow token standing on green's main-loop [greenStep].
  LudoToken yellowOnGreenStep(int index, int greenStep) {
    final cell = green.positionAt(step: greenStep, useHomeLane: false);
    return _token(
      'b',
      index,
      state: LudoTokenState.normal,
      step: yellow.mainLoopPath.indexOf(cell),
      position: cell,
    );
  }

  LudoGameEngine engineFor(
    GameRules rules, {
    required List<LudoToken> a,
    List<LudoToken>? b,
    int aCaptures = 0,
    int bCaptures = 0,
  }) {
    return LudoGameEngine(
      initialState: LudoGameState.initial(
        rules: rules,
        players: [
          _player('a', 1, LudoPlayerColor.green, a, aCaptures),
          _player(
            'b',
            2,
            LudoPlayerColor.yellow,
            b ?? [for (var i = 0; i < 4; i++) _token('b', i)],
            bCaptures,
          ),
        ],
      ),
    )..startGame();
  }

  group('Classic', () {
    test('every token starts at home', () {
      final engine = engineFor(
        GameRules.classic,
        a: [for (var i = 0; i < 4; i++) _token('a', i)],
      );

      for (final player in engine.state.players) {
        expect(player.tokens.every((t) => t.isInitial), isTrue);
      }
    });

    test('the home lane is open without any capture', () {
      final engine = engineFor(
        GameRules.classic,
        a: [
          _onMainLoop(green, 'a', 0, 49),
          for (var i = 1; i < 4; i++) _token('a', i),
        ],
      );

      engine.registerDiceRoll(value: 3, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 3, rollSequence: 1),
      );

      final token = engine.state.players[0].tokens[0];
      expect(token.positionInPath, 52);
      expect(token.position, green.homePath[1]);
    });

    test('a token reaching the finish gives a bonus roll', () {
      final engine = engineFor(
        GameRules.classic,
        a: [
          _inLane(green, 'a', 0, 55),
          _onMainLoop(green, 'a', 1, 10),
          _token('a', 2),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 1, rollSequence: 1),
      );

      final player = engine.state.players[0];
      expect(player.tokens[0].isFinished, isTrue);
      // Not finished yet (one of four), and the other tokens stay.
      expect(engine.state.finishedPlayerIds, isEmpty);
      expect(player.tokens[1].positionInPath, 10);
      // Bonus roll: same player rolls again.
      expect(engine.currentPlayer.playerId, 'a');
      expect(engine.state.turnState.phase, TurnPhase.rolling);
    });

    test('the six played to reach home no longer counts toward three', () {
      final engine = engineFor(
        GameRules.classic,
        a: [
          _inLane(green, 'a', 0, 50, onMainLoop: true),
          _onMainLoop(green, 'a', 1, 10),
          _token('a', 2),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 6, sequence: 1);
      engine.registerDiceRoll(value: 6, sequence: 2);
      engine.registerDiceRoll(value: 2, sequence: 3);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 6, rollSequence: 1),
      );

      expect(engine.state.players[0].tokens[0].isFinished, isTrue);
      expect(engine.state.turnState.phase, TurnPhase.rolling);

      // Hand 6,2 + bonus 6: the six played is gone, no cancel.
      engine.registerDiceRoll(value: 6, sequence: 4);
      expect(engine.currentPlayer.playerId, 'a');
      expect(engine.state.turnState.availableRolls.values, [6, 2, 6]);

      // 6,2,6,6: two sixes in a row, still fine.
      engine.registerDiceRoll(value: 6, sequence: 5);
      expect(engine.currentPlayer.playerId, 'a');

      // 6,2,6,6,6: three sixes in a row in the hand cancel the turn.
      engine.registerDiceRoll(value: 6, sequence: 6);
      expect(engine.currentPlayer.playerId, 'b');
      expect(engine.state.turnState.availableRolls.rolls, isEmpty);
    });

    test('a player finishes only with all four tokens home', () {
      final engine = engineFor(
        GameRules.classic,
        a: [
          _finished(green, 'a', 0),
          _finished(green, 'a', 1),
          _finished(green, 'a', 2),
          _inLane(green, 'a', 3, 55),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-3', steps: 1, rollSequence: 1),
      );

      expect(engine.state.finishedPlayerIds, ['a']);
      expect(engine.isFinished, isTrue);
      expect(engine.getResult().players.first.playerId, 'a');
    });
  });

  group('Two tokens', () {
    test('the first token home neither finishes nor resets the player', () {
      final engine = engineFor(
        GameRules.twoTokens,
        aCaptures: 1,
        a: [
          _inLane(green, 'a', 0, 55),
          _onMainLoop(green, 'a', 1, 20),
          _token('a', 2),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 1, rollSequence: 1),
      );

      final player = engine.state.players[0];
      expect(player.tokens[0].isFinished, isTrue);
      expect(player.tokens[1].positionInPath, 20);
      expect(engine.state.finishedPlayerIds, isEmpty);
      // No bonus roll in this mode.
      expect(engine.currentPlayer.playerId, 'b');
    });

    test('the second token home finishes the player', () {
      final engine = engineFor(
        GameRules.twoTokens,
        aCaptures: 1,
        a: [
          _finished(green, 'a', 0),
          _inLane(green, 'a', 1, 55),
          _onMainLoop(green, 'a', 2, 20),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 1, rollSequence: 1),
      );

      final player = engine.state.players[0];
      expect(engine.state.finishedPlayerIds, ['a']);
      expect(player.tokens.where((t) => t.isFinished), hasLength(2));
      expect(player.tokens[2].isInitial, isTrue);
    });
  });

  group('Hunter', () {
    LudoGameEngine captureSetup({int aCaptures = 0, int bCaptures = 0}) =>
        engineFor(
          GameRules.hunter,
          aCaptures: aCaptures,
          bCaptures: bCaptures,
          a: [
            _onMainLoop(green, 'a', 0, 10),
            for (var i = 1; i < 4; i++) _token('a', i),
          ],
          b: [
            yellowOnGreenStep(0, 14),
            for (var i = 1; i < 4; i++) _token('b', i),
          ],
        );

    void captureOnce(LudoGameEngine engine) {
      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
      );
    }

    test('one capture keeps the lane closed, the second opens it', () {
      for (final (captures, entersLane) in [(1, false), (2, true)]) {
        final engine = engineFor(
          GameRules.hunter,
          aCaptures: captures,
          a: [
            _onMainLoop(green, 'a', 0, 49),
            for (var i = 1; i < 4; i++) _token('a', i),
          ],
        );

        engine.registerDiceRoll(value: 4, sequence: 1);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
        );

        final token = engine.state.players[0].tokens[0];
        expect(
          green.isInsideHomeLane(
            step: token.positionInPath,
            position: token.position,
          ),
          entersLane,
          reason: '$captures captures',
        );
      }
    });

    test('the second capture opens the lane and logs it', () {
      final engine = captureSetup(aCaptures: 1);
      captureOnce(engine);

      expect(engine.state.players[0].captureCount, 2);
      expect(engine.state.homeLaneOpenFor(engine.state.players[0]), isTrue);
      expect(
        [
          for (final e in engine.state.record.events)
            if (e.type == MatchEventType.lockOpened) (e.playerId, e.lock),
        ],
        [('a', 1)],
      );
    });

    test('being captured takes no capture away', () {
      for (final captures in [0, 1, 2]) {
        final engine = captureSetup(bCaptures: captures);
        captureOnce(engine);

        expect(
          engine.state.players[1].captureCount,
          captures,
          reason: 'from $captures',
        );
        expect(
          engine.state.record.events.where(
            (e) => e.type == MatchEventType.lockClosed,
          ),
          isEmpty,
        );
      }
    });

    test('two tokens must reach the finish', () {
      final engine = engineFor(
        GameRules.hunter,
        aCaptures: 2,
        a: [
          _inLane(green, 'a', 0, 55),
          _inLane(green, 'a', 1, 54),
          _token('a', 2),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 1, rollSequence: 1),
      );
      expect(engine.state.finishedPlayerIds, isEmpty);
      expect(engine.currentPlayer.playerId, 'b');

      // b plays any move with a 1, then it is a's turn again.
      final bMoves = engine.registerDiceRoll(value: 1, sequence: 1);
      if (bMoves.isNotEmpty) engine.executeMove(bMoves.first);
      expect(engine.currentPlayer.playerId, 'a');

      engine.registerDiceRoll(value: 2, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 2, rollSequence: 1),
      );
      expect(engine.state.finishedPlayerIds, ['a']);
    });
  });

  group('Hunter, old two-lock rules (saved matches keep them)', () {
    test('one capture opens the lane but not the finish', () {
      final engine = engineFor(
        GameRules.hunterV1,
        aCaptures: 1,
        a: [
          _inLane(green, 'a', 0, 55),
          _onMainLoop(green, 'a', 1, 20),
          _token('a', 2),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);

      // Only token 1 can move: token 0 would step onto the locked finish.
      expect(engine.getValidMoves().map((m) => (m as MoveToken).tokenId), [
        'a-token-1',
      ]);
    });

    test('two captures open the finish', () {
      final engine = engineFor(
        GameRules.hunterV1,
        aCaptures: 2,
        a: [
          _inLane(green, 'a', 0, 55),
          _onMainLoop(green, 'a', 1, 20),
          _token('a', 2),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 1, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 1, rollSequence: 1),
      );

      expect(engine.state.finishedPlayerIds, ['a']);
    });

    test('a capture adds one, up to two', () {
      for (final start in [0, 1, 2]) {
        final engine = engineFor(
          GameRules.hunterV1,
          aCaptures: start,
          a: [
            _onMainLoop(green, 'a', 0, 10),
            for (var i = 1; i < 4; i++) _token('a', i),
          ],
          b: [
            yellowOnGreenStep(0, 14),
            for (var i = 1; i < 4; i++) _token('b', i),
          ],
        );

        engine.registerDiceRoll(value: 4, sequence: 1);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
        );

        expect(
          engine.state.players[0].captureCount,
          start == 2 ? 2 : start + 1,
          reason: 'from $start',
        );
      }
    });

    test('being captured closes the upper lock, then the lower one', () {
      for (final (from, to) in [(2, 1), (1, 0), (0, 0)]) {
        final engine = engineFor(
          GameRules.hunterV1,
          bCaptures: from,
          a: [
            _onMainLoop(green, 'a', 0, 10),
            for (var i = 1; i < 4; i++) _token('a', i),
          ],
          b: [
            yellowOnGreenStep(0, 14),
            for (var i = 1; i < 4; i++) _token('b', i),
          ],
        );

        engine.registerDiceRoll(value: 4, sequence: 1);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
        );

        expect(engine.state.players[1].captureCount, to, reason: 'from $from');
      }
    });

    test('the match log records each lock that opens or closes', () {
      List<(MatchEventType, String?, int?)> lockEvents(LudoGameEngine e) => [
        for (final event in e.state.record.events)
          if (event.type == MatchEventType.lockOpened ||
              event.type == MatchEventType.lockClosed)
            (event.type, event.playerId, event.lock),
      ];

      for (final (aFrom, bFrom, expected) in [
        (0, 0, [(MatchEventType.lockOpened, 'a', 1)]),
        (
          1,
          2,
          [
            (MatchEventType.lockClosed, 'b', 2),
            (MatchEventType.lockOpened, 'a', 2),
          ],
        ),
        (2, 1, [(MatchEventType.lockClosed, 'b', 1)]),
      ]) {
        final engine = engineFor(
          GameRules.hunterV1,
          aCaptures: aFrom,
          bCaptures: bFrom,
          a: [
            _onMainLoop(green, 'a', 0, 10),
            for (var i = 1; i < 4; i++) _token('a', i),
          ],
          b: [
            yellowOnGreenStep(0, 14),
            for (var i = 1; i < 4; i++) _token('b', i),
          ],
        );

        engine.registerDiceRoll(value: 4, sequence: 1);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
        );

        expect(lockEvents(engine), expected, reason: 'a $aFrom, b $bFrom');
      }
    });

    test('Fast logs no lock events', () {
      final engine = engineFor(
        GameRules.fast,
        a: [
          _onMainLoop(green, 'a', 0, 10),
          for (var i = 1; i < 4; i++) _token('a', i),
        ],
        b: [
          yellowOnGreenStep(0, 14),
          for (var i = 1; i < 4; i++) _token('b', i),
        ],
      );
      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
      );
      expect(engine.state.record.events.map((e) => e.type), [
        MatchEventType.capture,
      ]);
    });

    test('Fast: being captured does not close the lane', () {
      final engine = engineFor(
        GameRules.fast,
        bCaptures: 1,
        a: [
          _onMainLoop(green, 'a', 0, 10),
          for (var i = 1; i < 4; i++) _token('a', i),
        ],
        b: [
          yellowOnGreenStep(0, 14),
          for (var i = 1; i < 4; i++) _token('b', i),
        ],
      );

      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
      );

      expect(engine.state.players[1].captureCount, 1);
    });

    test(
      'a token already in the lane keeps moving after the lane re-locks',
      () {
        final engine = engineFor(
          GameRules.hunterV1,
          aCaptures: 0,
          a: [
            _inLane(green, 'a', 0, 52),
            _onMainLoop(green, 'a', 1, 20),
            _token('a', 2),
            _token('a', 3),
          ],
        );

        engine.registerDiceRoll(value: 2, sequence: 1);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 2, rollSequence: 1),
        );

        final token = engine.state.players[0].tokens[0];
        expect(token.positionInPath, 54);
        expect(token.position, green.homePath[3]);
      },
    );

    test('a closed lower lock keeps main-loop tokens circling', () {
      final engine = engineFor(
        GameRules.hunterV1,
        aCaptures: 0,
        a: [
          _onMainLoop(green, 'a', 0, 49),
          for (var i = 1; i < 4; i++) _token('a', i),
        ],
      );

      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
      );

      final token = engine.state.players[0].tokens[0];
      expect(token.positionInPath, 1);
      expect(token.position, green.mainLoopPath[1]);
    });

    test('the last token outside the lane keeps circling', () {
      final engine = engineFor(
        GameRules.hunterV1,
        aCaptures: 1,
        a: [
          _inLane(green, 'a', 0, 55),
          _inLane(green, 'a', 1, 54),
          _inLane(green, 'a', 2, 53),
          _onMainLoop(green, 'a', 3, 49),
        ],
      );

      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-3', steps: 4, rollSequence: 1),
      );

      final token = engine.state.players[0].tokens[3];
      expect(token.position, green.mainLoopPath[1]);
      expect(token.positionInPath, 1);
    });

    test('a token at home counts as outside the lane', () {
      final engine = engineFor(
        GameRules.hunterV1,
        aCaptures: 1,
        a: [
          _inLane(green, 'a', 0, 55),
          _inLane(green, 'a', 1, 54),
          _onMainLoop(green, 'a', 2, 49),
          _token('a', 3),
        ],
      );

      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-2', steps: 4, rollSequence: 1),
      );

      expect(engine.state.players[0].tokens[2].position, green.homePath[2]);
    });

    test('re-locking the lane clears the defender\'s pending lap', () {
      final engine = engineFor(
        GameRules.hunterV1,
        bCaptures: 1,
        a: [
          _onMainLoop(green, 'a', 0, 10),
          for (var i = 1; i < 4; i++) _token('a', i),
        ],
        b: [
          yellowOnGreenStep(0, 14),
          LudoToken(
            id: 'b-token-1',
            playerId: 'b',
            tokenIndex: 1,
            position: yellow.mainLoopPath[51],
            positionInPath: 51,
            state: LudoTokenState.normal,
            homeEntryPending: true,
          ),
          _token('b', 2),
          _token('b', 3),
        ],
      );

      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 4, rollSequence: 1),
      );

      final b = engine.state.players[1];
      expect(b.captureCount, 0);
      expect(b.tokens[1].homeEntryPending, isFalse);
      expect(LudoGameStateNormalizer.normalize(engine.state), engine.state);
    });
  });

  group('Tracer', () {
    test('a token in the lane stays in the lane with the lock closed', () {
      final trace = LudoMoveTracer.trace(
        path: green,
        homeLaneOpen: false,
        finishOpen: false,
        token: _inLane(green, 'a', 0, 51),
        steps: 2,
      );

      expect(trace!.map((s) => s.position), [
        green.homePath[1],
        green.homePath[2],
      ]);
    });

    test('the finish lock stops a move that passes or lands on it', () {
      expect(
        LudoMoveTracer.trace(
          path: green,
          homeLaneOpen: true,
          finishOpen: false,
          token: _inLane(green, 'a', 0, 54),
          steps: 2,
        ),
        isNull,
      );
      expect(
        LudoMoveTracer.trace(
          path: green,
          homeLaneOpen: true,
          finishOpen: false,
          token: _inLane(green, 'a', 0, 54),
          steps: 1,
        )!.single.step,
        55,
      );
    });
  });
}

LudoToken _token(
  String playerId,
  int index, {
  LudoTokenState state = LudoTokenState.initial,
  int step = -1,
  Position position = const Position(row: 0, column: 0),
}) {
  return LudoToken(
    id: '$playerId-token-$index',
    playerId: playerId,
    tokenIndex: index,
    position: position,
    positionInPath: step,
    state: state,
  );
}

LudoToken _onMainLoop(LudoPath path, String playerId, int index, int step) {
  return _token(
    playerId,
    index,
    state: LudoTokenState.normal,
    step: step,
    position: path.positionAt(step: step, useHomeLane: false),
  );
}

/// A token on [step] of the home-lane route (51..55 = lane cells).
/// [onMainLoop] for steps 0..50, which the two routes share.
LudoToken _inLane(
  LudoPath path,
  String playerId,
  int index,
  int step, {
  bool onMainLoop = false,
}) {
  return _token(
    playerId,
    index,
    state: onMainLoop ? LudoTokenState.normal : LudoTokenState.safe,
    step: step,
    position: path.positionAt(step: step, useHomeLane: true),
  );
}

LudoToken _finished(LudoPath path, String playerId, int index) {
  return _token(
    playerId,
    index,
    state: LudoTokenState.finished,
    step: LudoPath.finishStep,
    position: path.finishPosition,
  );
}

LudoPlayer _player(
  String id,
  int seat,
  LudoPlayerColor color,
  List<LudoToken> tokens,
  int captureCount,
) {
  return LudoPlayer(
    id: id,
    playerId: id,
    name: id,
    color: color,
    seat: seat,
    tokens: tokens,
    captureCount: captureCount,
  );
}
