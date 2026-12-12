import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/engine_action.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

/// [LudoGameEngine.replay]: the actions of a match, played again from the
/// state it started with, give exactly the same state after every action.
void main() {
  for (final mode in GameMode.values) {
    test('${mode.id}: 60 recorded games replay exactly', () {
      for (var seed = 0; seed < 60; seed++) {
        final game = _record(mode: mode, seed: seed, bots: seed % 5 == 0);
        final replayed = LudoGameEngine.replay(
          initial: game.initial,
          actions: game.actions,
        );
        expect(replayed, game.states, reason: '${mode.id} seed $seed');
      }
    });
  }

  test('a replay can start from a match that was not started yet', () {
    final game = _record(mode: GameMode.classic, seed: 3);
    final notStarted = _initial(GameMode.classic, 3);
    expect(notStarted.isStarted, isFalse);
    expect(
      LudoGameEngine.replay(initial: notStarted, actions: game.actions),
      game.states,
    );
  });

  group('actions that do not fit are refused', () {
    final game = _record(mode: GameMode.fast, seed: 1);

    test('a move that is not legal', () {
      final firstMove = game.actions.indexWhere((a) => a is MoveAction);
      final bad = [
        ...game.actions.take(firstMove),
        const MoveAction(
          MoveToken(tokenId: 'nobody', steps: 3, rollSequence: 1),
        ),
      ];
      expect(
        () => LudoGameEngine.replay(initial: game.initial, actions: bad),
        throwsStateError,
      );
    });

    test('a roll while a move is due', () {
      final firstMove = game.actions.indexWhere((a) => a is MoveAction);
      final bad = [...game.actions.take(firstMove), const RollAction(4)];
      expect(
        () => LudoGameEngine.replay(initial: game.initial, actions: bad),
        throwsStateError,
      );
    });

    test('a die value outside 1..6', () {
      expect(
        () => LudoGameEngine.replay(
          initial: game.initial,
          actions: const [RollAction(7)],
        ),
        throwsStateError,
      );
    });

    test('a computer player withdrawing', () {
      final withBot = _record(mode: GameMode.fast, seed: 2, bots: true);
      expect(
        () => LudoGameEngine.replay(
          initial: withBot.initial,
          actions: [WithdrawAction(BotPlayers.idOf(1))],
        ),
        throwsStateError,
      );
    });

    Matcher refusedAt(int index) => throwsA(
      isA<StateError>().having(
        (e) => e.message,
        'message',
        startsWith('action $index:'),
      ),
    );

    test('play time that is not positive, during play', () {
      final firstMove = game.actions.indexWhere((a) => a is MoveAction);
      for (final seconds in [-5, 0]) {
        expect(
          () => LudoGameEngine.replay(
            initial: game.initial,
            actions: [...game.actions.take(firstMove), PlayTimeAction(seconds)],
          ),
          refusedAt(firstMove),
          reason: '$seconds seconds',
        );
      }
    });

    test('play time after the end', () {
      expect(game.states.last.isFinished, isTrue);
      for (final seconds in [-1, 0, 1]) {
        expect(
          () => LudoGameEngine.replay(
            initial: game.initial,
            actions: [...game.actions, PlayTimeAction(seconds)],
          ),
          refusedAt(game.actions.length),
          reason: '$seconds seconds',
        );
      }
    });
  });

  test('the same move compares equal as an action', () {
    expect(
      const MoveAction(MoveToken(tokenId: 'a', steps: 3, rollSequence: 2)),
      const MoveAction(MoveToken(tokenId: 'a', steps: 3, rollSequence: 2)),
    );
    expect(
      const MoveAction(ExitToken(tokenId: 'a', rollSequence: 1)),
      isNot(
        const MoveAction(MoveToken(tokenId: 'a', steps: 6, rollSequence: 1)),
      ),
    );
  });
}

typedef _Game = ({
  LudoGameState initial,
  List<EngineAction> actions,
  List<LudoGameState> states,
});

LudoGameState _initial(GameMode mode, int seed, {bool bots = false}) {
  final count = 2 + seed % 3;
  final options = SeatColors.choices(count);
  final colors = options[seed % options.length];
  return LudoGameState.initial(
    players: [
      for (var i = 0; i < count; i++)
        _player(bots && i > 0 ? BotPlayers.idOf(i) : 'p$i', i + 1, colors[i]),
    ],
    rules: mode.rules,
    limit: switch (seed % 4) {
      1 => MatchLimit(rounds: 5 + seed % 4),
      2 => MatchLimit(minutes: 2 + seed % 3),
      _ => MatchLimit.none,
    },
    startingSeat: 1 + seed % count,
  );
}

/// Plays a match live (random dice, random or bot choices, play time and
/// a withdrawal) and writes down every action and the state after it.
_Game _record({required GameMode mode, required int seed, bool bots = false}) {
  final engine = LudoGameEngine(
    initialState: _initial(mode, seed, bots: bots),
    random: Random(seed * 13 + 5),
  )..startGame();
  final initial = engine.state;
  final choice = Random(seed);
  const bot = LudoBot(searchBudget: 60);

  final actions = <EngineAction>[];
  final states = <LudoGameState>[];
  void did(EngineAction action) {
    actions.add(action);
    states.add(engine.state);
  }

  final withdrawAt = seed.isOdd ? 15 + seed % 30 : -1;
  var step = 0;
  while (!engine.isFinished) {
    step++;
    if (step > 100000) fail('seed $seed never ends');

    if (step == withdrawAt) {
      final who = [
        for (final p in engine.state.players)
          if (engine.canWithdraw(p.playerId)) p.playerId,
      ];
      if (who.isNotEmpty) {
        final id = who[choice.nextInt(who.length)];
        engine.withdraw(id);
        did(WithdrawAction(id));
        continue;
      }
    }

    if (engine.state.turnState.rolls.isEmpty && step.isEven) {
      final seconds = 3 + choice.nextInt(15);
      engine.addPlayTime(seconds);
      did(PlayTimeAction(seconds));
      if (engine.isFinished) break;
    }

    if (engine.state.turnState.phase == TurnPhase.rolling) {
      engine.rollDice();
      did(RollAction(engine.lastRolledValue!));
    } else {
      final moves = engine.getValidMoves();
      final move = engine.currentPlayer.isBot
          ? bot.chooseMove(engine.state)
          : moves[choice.nextInt(moves.length)];
      engine.executeMove(move);
      did(MoveAction(move));
    }
  }
  return (initial: initial, actions: actions, states: states);
}

LudoPlayer _player(String id, int seat, LudoPlayerColor color) => LudoPlayer(
  id: id,
  playerId: id,
  name: id,
  color: color,
  seat: seat,
  isBot: BotPlayers.isBot(id),
  tokens: List.generate(
    4,
    (i) => LudoToken(
      id: '$id-token-$i',
      playerId: id,
      tokenIndex: i,
      position: const Position(row: 0, column: 0),
      positionInPath: -1,
      state: LudoTokenState.initial,
    ),
  ),
);
