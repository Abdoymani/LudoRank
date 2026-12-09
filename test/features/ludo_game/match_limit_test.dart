import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state_json_codec.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_state_validator.dart';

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

const _colors = [
  LudoPlayerColor.green,
  LudoPlayerColor.yellow,
  LudoPlayerColor.blue,
  LudoPlayerColor.red,
];

class _Game {
  final LudoGameEngine engine;
  final Match match;
  final List<MatchPlayer> matchPlayers;

  _Game(this.engine, this.match, this.matchPlayers);
}

_Game _newGame({
  required int players,
  required MatchLimit limit,
  int seed = 1,
  GameMode mode = GameMode.fast,
}) {
  final list = [
    for (var i = 0; i < players; i++) _player('p$i', i + 1, _colors[i]),
  ];
  final now = DateTime(2026);
  final match = Match(
    id: 'm',
    tournamentId: 't',
    playersCount: players,
    status: MatchStatus.playing,
    createdAt: now,
    updatedAt: now,
    gameModeId: mode.id,
    limit: limit,
  );
  final matchPlayers = [
    for (final p in list)
      MatchPlayer(
        id: 'mp-${p.playerId}',
        matchId: 'm',
        playerId: p.playerId,
        seat: p.seat,
        points: 0,
        finished: false,
      ),
  ];
  final engine = LudoGameEngine(
    initialState: LudoGameState.initial(
      players: list,
      rules: mode.rules,
      limit: limit,
    ),
    random: Random(seed),
  )..startGame();
  return _Game(engine, match, matchPlayers);
}

/// Random play until the match ends; checks the saved state on the way.
void _playOut(_Game game, int seed) {
  final choice = Random(seed + 99);
  var actions = 0;
  while (!game.engine.isFinished) {
    expect(++actions, lessThan(100000));
    if (game.engine.state.turnState.phase == TurnPhase.rolling) {
      game.engine.rollDice();
    } else {
      final moves = game.engine.getValidMoves();
      game.engine.executeMove(moves[choice.nextInt(moves.length)]);
    }
    final state = game.engine.state;
    expect(
      LudoGameStateJsonCodec.decode(LudoGameStateJsonCodec.encode(state)),
      state,
    );
    if (!state.isFinished) {
      const MatchGameStateValidator().validate(
        match: game.match,
        matchPlayers: game.matchPlayers,
        state: state,
      );
    }
  }
}

void main() {
  test('limit choices are valid and none is the default', () {
    expect(MatchLimit.none.isNone, isTrue);
    for (final r in MatchLimit.roundChoices) {
      expect(MatchLimit(rounds: r).isValid, isTrue);
    }
    for (final m in MatchLimit.minuteChoices) {
      expect(MatchLimit(minutes: m).isValid, isTrue);
    }
    expect(const MatchLimit(rounds: 0).isValid, isFalse);
    expect(
      () => MatchLimit.fromJson({'minutes': 'ten'}),
      throwsFormatException,
    );
  });

  test('a rounds limit ends the match at a turn boundary', () {
    for (var seed = 0; seed < 60; seed++) {
      final game = _newGame(
        players: 2 + seed % 3,
        limit: const MatchLimit(rounds: 6),
        seed: seed,
      );
      _playOut(game, seed);
      final state = game.engine.state;

      expect(state.endedByLimit, isTrue, reason: 'seed $seed');
      expect(state.record.rounds, 6, reason: 'seed $seed');
      expect(state.record.events.last.type, MatchEventType.limitReached);

      const MatchGameStateValidator().validateFinished(
        match: game.match,
        matchPlayers: game.matchPlayers,
        state: state,
      );

      // Everyone gets a distinct rank; finishers first, then by progress.
      final result = game.engine.getResult();
      final ranks = result.players.map((p) => p.rank).toList()..sort();
      expect(ranks, [for (var i = 1; i <= state.players.length; i++) i]);

      final unfinished = [
        for (final r in [
          ...result.players,
        ]..sort((a, b) => a.rank.compareTo(b.rank)))
          if (!r.finished)
            state.players.firstWhere((p) => p.playerId == r.playerId),
      ];
      for (var i = 1; i < unfinished.length; i++) {
        final before = game.engine.progressOf(unfinished[i - 1]);
        final after = game.engine.progressOf(unfinished[i]);
        expect(
          before.$1 > after.$1 ||
              (before.$1 == after.$1 && before.$2 > after.$2) ||
              (before.$1 == after.$1 &&
                  before.$2 == after.$2 &&
                  before.$3 >= after.$3),
          isTrue,
          reason: 'seed $seed: ranked by progress',
        );
      }
    }
  });

  test('a time limit counts only added play time', () {
    final game = _newGame(players: 2, limit: const MatchLimit(minutes: 1));
    game.engine.addPlayTime(59);
    expect(game.engine.state.limitReached, isFalse);
    game.engine.addPlayTime(1);
    expect(game.engine.state.limitReached, isTrue);
    expect(game.engine.isFinished, isFalse, reason: 'ends after the turn');

    _playOut(game, 3);
    expect(game.engine.state.endedByLimit, isTrue);
    // Only the turn that was being played when the time ran out.
    expect(game.engine.state.record.turns, lessThanOrEqualTo(2));
  });

  test('without a limit the match never ends by limit', () {
    final game = _newGame(players: 2, limit: MatchLimit.none, seed: 5);
    _playOut(game, 5);
    expect(game.engine.state.endedByLimit, isFalse);
    expect(game.engine.state.finishedPlayerIds, isNotEmpty);
  });

  test('tallies add up and the summary round-trips', () {
    final game = _newGame(
      players: 4,
      limit: const MatchLimit(rounds: 30),
      seed: 11,
      mode: GameMode.classic,
    );
    _playOut(game, 11);
    final record = game.engine.state.record;

    var captures = 0;
    var captured = 0;
    var rolls = 0;
    for (final p in game.engine.state.players) {
      final tally = record.tallyOf(p.playerId);
      captures += tally.captures;
      captured += tally.timesCaptured;
      rolls += tally.rolls;
      expect(tally.sixes, lessThanOrEqualTo(tally.rolls));
    }
    expect(captures, captured);
    expect(rolls, greaterThan(0));
    expect(
      record.events.where((e) => e.type == MatchEventType.capture).length,
      captures,
    );

    final summary = MatchSummary.decode(
      MatchSummary.encode(
        record: record,
        limit: game.engine.state.limit,
        endedByLimit: game.engine.state.endedByLimit,
      ),
      tallies: record.tallies,
    );
    expect(summary.rounds, record.rounds);
    expect(summary.events, record.events);
    expect(summary.limit, const MatchLimit(rounds: 30));
    expect(MatchSummary.decode('not json').events, isEmpty);
  });

  test('the record survives the codec, and old snapshots load', () {
    final game = _newGame(players: 3, limit: const MatchLimit(minutes: 20));
    game.engine.rollDice();
    game.engine.addPlayTime(42);
    final state = game.engine.state;
    final restored = LudoGameStateJsonCodec.decode(
      LudoGameStateJsonCodec.encode(state),
    );
    expect(restored.record, state.record);
    expect(restored.limit, state.limit);
    expect(restored.record.playSeconds, 42);

    // A snapshot saved before the match log existed has none of these.
    final old = jsonDecode(LudoGameStateJsonCodec.encode(state)) as Map;
    (old['state'] as Map)
      ..remove('record')
      ..remove('limit')
      ..remove('endedByLimit');
    final loaded = LudoGameStateJsonCodec.decode(jsonEncode(old));
    expect(loaded.limit, MatchLimit.none);
    expect(loaded.record, MatchRecord.empty);
    expect(loaded.endedByLimit, isFalse);
  });

  test('Hunter by progress: captures toward the lock rank before distance', () {
    LudoPlayer at(String id, int seat, int captures, int step) {
      final p = _player(id, seat, _colors[seat - 1]);
      return p.copyWith(
        captureCount: captures,
        tokens: [
          p.tokens.first.copyWith(
            positionInPath: step,
            state: LudoTokenState.normal,
          ),
          ...p.tokens.skip(1),
        ],
      );
    }

    final players = [
      at('far', 1, 0, 40), // furthest, no capture
      at('two', 2, 2, 5), // lock open (two captures)
      at('one', 3, 1, 20), // one capture
    ];
    final state = LudoGameState.initial(
      players: players,
      rules: GameMode.hunter.rules,
    ).copyWith(isFinished: true, endedByLimit: true);
    final engine = LudoGameEngine(initialState: state);
    expect(engine.capturesTowardLocksOf(players[0]), 0);
    expect(engine.capturesTowardLocksOf(players[1]), 2);
    expect(engine.capturesTowardLocksOf(players[2]), 1);
    final order = [
      for (final r
          in engine.getResult().players
            ..sort((a, b) => a.rank.compareTo(b.rank)))
        r.playerId,
    ];
    expect(order, ['two', 'one', 'far']);
  });

  test('other modes still rank by distance only', () {
    final engine = LudoGameEngine(
      initialState: LudoGameState.initial(
        players: [_player('a', 1, _colors[0])],
        rules: GameMode.fast.rules,
      ),
    );
    expect(
      engine.capturesTowardLocksOf(
        _player('a', 1, _colors[0]).copyWith(captureCount: 2),
      ),
      0,
    );
  });
}
