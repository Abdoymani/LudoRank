import 'dart:math';

import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

/// Picks a move for the player whose turn it is.
typedef Policy = MoveOption Function(LudoGameState state, Random random);

MoveOption randomPolicy(LudoGameState state, Random random) {
  final moves = LudoGameEngine(initialState: state).getValidMoves();
  return moves[random.nextInt(moves.length)];
}

/// The simple bot: eat if it can, else bring a piece out, else move the
/// piece that is furthest along.
MoveOption greedyPolicy(LudoGameState state, Random random) {
  final moves = LudoGameEngine(initialState: state).getValidMoves();
  final me = state.currentPlayer.playerId;
  int captures(LudoGameState s) =>
      s.record.events.where((e) => e.type == MatchEventType.capture).length;
  final before = captures(state);
  for (final move in moves) {
    final after = (LudoGameEngine(
      initialState: state,
    )..executeMove(move)).state;
    if (captures(after) > before) return move;
  }
  for (final move in moves) {
    if (move is ExitToken) return move;
  }
  final player = state.players.firstWhere((p) => p.playerId == me);
  MoveOption best = moves.first;
  var far = -2;
  for (final move in moves) {
    if (move is! MoveToken) continue;
    final token = player.tokens.firstWhere((t) => t.id == move.tokenId);
    if (token.positionInPath > far) {
      far = token.positionInPath;
      best = move;
    }
  }
  return best;
}

Policy botPolicy([LudoBot bot = const LudoBot()]) =>
    (state, random) => bot.chooseMove(state);

/// Plays one match; returns the player ids in finishing order.
List<String> playMatch({
  required List<Policy> policies,
  required GameMode mode,
  required int seed,
}) {
  final count = policies.length;
  final colors = count == 2
      ? const [LudoPlayerColor.green, LudoPlayerColor.blue]
      : LudoPlayerColor.values.take(count).toList();
  final players = [
    for (var i = 0; i < count; i++)
      LudoPlayer(
        id: 'p$i',
        playerId: 'p$i',
        name: 'p$i',
        color: colors[i],
        seat: i + 1,
        tokens: List.generate(
          4,
          (t) => LudoToken(
            id: 'p$i-token-$t',
            playerId: 'p$i',
            tokenIndex: t,
            position: const Position(row: 0, column: 0),
            positionInPath: -1,
            state: LudoTokenState.initial,
          ),
        ),
      ),
  ];
  final random = Random(seed);
  final engine = LudoGameEngine(
    initialState: LudoGameState.initial(players: players, rules: mode.rules),
    random: Random(seed * 31 + 7),
  )..startGame();

  var actions = 0;
  while (!engine.isFinished) {
    if (++actions > 200000) throw StateError('never ends');
    if (engine.state.turnState.phase == TurnPhase.rolling) {
      engine.rollDice();
      continue;
    }
    final index = engine.state.currentPlayerIndex;
    final moves = engine.getValidMoves();
    final move = moves.length == 1
        ? moves.single
        : policies[index](engine.state, random);
    engine.executeMove(move);
  }
  return [
    for (final r in engine.getResult().players..sort((a, b) => a.rank - b.rank))
      r.playerId,
  ];
}

/// Share of heads-up games [hero] wins against [villain], seats swapped
/// every game.
double winRate({
  required Policy hero,
  required Policy villain,
  required GameMode mode,
  required int games,
  int seed = 0,
  int players = 2,
}) {
  var wins = 0;
  for (var g = 0; g < games; g++) {
    final heroSeat = g % players;
    final policies = [
      for (var i = 0; i < players; i++) i == heroSeat ? hero : villain,
    ];
    final order = playMatch(policies: policies, mode: mode, seed: seed + g);
    if (order.first == 'p$heroSeat') wins++;
  }
  return wins / games;
}
