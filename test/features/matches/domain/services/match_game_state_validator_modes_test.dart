import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_state_validator.dart';

/// The validator follows the snapshot's own rules.
void main() {
  final green = LudoPaths.green;

  LudoGameState started(GameRules rules) => LudoGameEngine(
    initialState: LudoGameState.initial(
      rules: rules,
      players: [
        _player('a', 1, LudoPlayerColor.green),
        _player('b', 2, LudoPlayerColor.blue),
      ],
    ),
  ).startGame();

  LudoGameState withA(
    LudoGameState state, {
    int? captures,
    Map<int, LudoToken Function(LudoToken)> tokens = const {},
  }) {
    final a = state.players[0];
    final updated = [...a.tokens];
    tokens.forEach((i, f) => updated[i] = f(updated[i]));
    return state.copyWith(
      players: [
        a.copyWith(tokens: updated, captureCount: captures),
        state.players[1],
      ],
    );
  }

  LudoToken inLane(LudoToken t, int step) => t.copyWith(
    positionInPath: step,
    position: green.positionAt(step: step, useHomeLane: true),
    state: LudoTokenState.safe,
  );

  LudoToken finished(LudoToken t) => t.copyWith(
    positionInPath: LudoPath.finishStep,
    position: green.finishPosition,
    state: LudoTokenState.finished,
  );

  test('old Hunter: a lane token after the lane re-locked is accepted', () {
    final state = withA(
      started(GameRules.hunterV1),
      captures: 0,
      tokens: {1: (t) => inLane(t, 53)},
    );
    expect(_verdict(state), isNull);
  });

  test('a saved match on the old Hunter rules is still a valid Hunter', () {
    final state = withA(started(GameRules.hunterV1), captures: 1);
    expect(_verdict(state, modeId: 'hunter'), isNull);
  });

  test('Hunter: a lane token after one capture is rejected', () {
    final state = withA(
      started(GameRules.hunter),
      captures: 1,
      tokens: {1: (t) => inLane(t, 53)},
    );
    expect(_verdict(state), contains('ممر البيت'));
  });

  test('Fast: a lane token without a capture is rejected', () {
    final state = withA(
      started(GameRules.fast),
      captures: 0,
      tokens: {1: (t) => inLane(t, 53)},
    );
    expect(_verdict(state), contains('ممر البيت'));
  });

  test('Classic: three tokens home, player still playing, is accepted', () {
    final state = withA(
      started(GameRules.classic),
      tokens: {0: finished, 1: finished, 2: finished},
    );
    expect(_verdict(state), isNull);
  });

  test('Classic: four tokens home but not registered is rejected', () {
    final state = withA(
      started(GameRules.classic),
      tokens: {0: finished, 1: finished, 2: finished, 3: finished},
    );
    expect(_verdict(state), isNotNull);
  });

  test('rules that differ from the match\'s mode are rejected', () {
    final state = started(GameRules.hunter);
    expect(_verdict(state, modeId: 'fast'), contains('نمط المباراة'));
  });

  test('a capture count above the rules is rejected', () {
    final state = withA(started(GameRules.fast), captures: 2);
    expect(_verdict(state), contains('أكلات'));
  });
}

String? _verdict(LudoGameState s, {String? modeId}) {
  final now = DateTime(2026);
  try {
    const MatchGameStateValidator().validate(
      match: Match(
        id: 'm',
        tournamentId: 't',
        playersCount: s.players.length,
        status: MatchStatus.playing,
        createdAt: now,
        updatedAt: now,
        gameModeId: modeId ?? GameMode.forRules(s.rules)!.id,
      ),
      matchPlayers: [
        for (final p in s.players)
          MatchPlayer(
            id: 'mp-${p.playerId}',
            matchId: 'm',
            playerId: p.playerId,
            seat: p.seat,
            points: 0,
            finished: false,
          ),
      ],
      state: s,
    );
    return null;
  } on StateError catch (e) {
    return e.message;
  }
}

LudoPlayer _player(String id, int seat, LudoPlayerColor color) => LudoPlayer(
  id: id,
  playerId: id,
  name: id,
  color: color,
  seat: seat,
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
