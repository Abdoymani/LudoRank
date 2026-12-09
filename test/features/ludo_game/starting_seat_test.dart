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
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_state_validator.dart';
import 'package:ludo_rank/features/matches/domain/services/seat_draw.dart';

const _colors = [
  LudoPlayerColor.green,
  LudoPlayerColor.yellow,
  LudoPlayerColor.blue,
  LudoPlayerColor.red,
];

LudoPlayer _player(int seat) => LudoPlayer(
  id: 'p$seat',
  playerId: 'p$seat',
  name: 'p$seat',
  color: _colors[seat - 1],
  seat: seat,
  tokens: List.generate(
    4,
    (i) => LudoToken(
      id: 'p$seat-token-$i',
      playerId: 'p$seat',
      tokenIndex: i,
      position: const Position(row: 0, column: 0),
      positionInPath: -1,
      state: LudoTokenState.initial,
    ),
  ),
);

Match _match({
  required int players,
  int startingSeat = 1,
  GameMode mode = GameMode.fast,
  MatchLimit limit = MatchLimit.none,
}) {
  final now = DateTime(2026, 11, 30);
  return Match(
    id: 'm',
    tournamentId: 't',
    playersCount: players,
    status: MatchStatus.playing,
    createdAt: now,
    updatedAt: now,
    gameModeId: mode.id,
    limit: limit,
    startingSeat: startingSeat,
  );
}

List<MatchPlayer> _matchPlayers(int players) => [
  for (var seat = 1; seat <= players; seat++)
    MatchPlayer(
      id: 'mp$seat',
      matchId: 'm',
      playerId: 'p$seat',
      seat: seat,
      points: 0,
      finished: false,
    ),
];

LudoGameEngine _engine({
  required int players,
  required int startingSeat,
  GameMode mode = GameMode.fast,
  MatchLimit limit = MatchLimit.none,
  int seed = 1,
}) {
  return LudoGameEngine(
    initialState: LudoGameState.initial(
      // Given out of order on purpose: the state sorts by seat.
      players: [for (var s = players; s >= 1; s--) _player(s)],
      rules: mode.rules,
      limit: limit,
      startingSeat: startingSeat,
    ),
    random: Random(seed),
  )..startGame();
}

/// Classic mode keeps every token at home, so a 1 has no legal move and
/// the turn passes straight on.
void _passTurn(LudoGameEngine engine) {
  engine.registerDiceRoll(value: 1, sequence: 1);
}

void main() {
  group('starting seat in the engine', () {
    test('the chosen seat plays the first turn', () {
      for (var players = 2; players <= 4; players++) {
        for (var seat = 1; seat <= players; seat++) {
          final engine = _engine(players: players, startingSeat: seat);
          expect(engine.currentPlayer.seat, seat);
          expect(engine.state.startingPlayer.seat, seat);
          expect(engine.state.turnState.playerId, 'p$seat');
          expect(engine.state.record.rounds, 0);
        }
      }
    });

    test('seat 1 is still the default', () {
      final state = LudoGameState.initial(players: [_player(2), _player(1)]);
      expect(state.startingPlayerIndex, 0);
      expect(state.currentPlayer.seat, 1);
    });

    test('a seat that is not in the match is refused', () {
      expect(
        () => LudoGameState.initial(
          players: [_player(1), _player(2)],
          startingSeat: 3,
        ),
        throwsArgumentError,
      );
    });

    test('turns follow seat order from the starter and a round ends when '
        'play comes back to the starter', () {
      final engine = _engine(
        players: 4,
        startingSeat: 3,
        mode: GameMode.classic,
      );

      final seats = <int>[];
      final rounds = <int>[];
      for (var i = 0; i < 9; i++) {
        seats.add(engine.currentPlayer.seat);
        rounds.add(engine.state.record.rounds);
        _passTurn(engine);
      }

      expect(seats, [3, 4, 1, 2, 3, 4, 1, 2, 3]);
      // Seat 1 coming after seat 4 is not the end of a round any more.
      expect(rounds, [0, 0, 0, 0, 1, 1, 1, 1, 2]);
      // The turn being played counts too (turn 1 = the first turn).
      expect(engine.state.record.turns, 10);
    });

    test('a rounds limit counts whole rounds from the starter', () {
      for (var players = 2; players <= 4; players++) {
        for (var seat = 1; seat <= players; seat++) {
          final engine = _engine(
            players: players,
            startingSeat: seat,
            mode: GameMode.classic,
            limit: const MatchLimit(rounds: 2),
          );
          var turns = 0;
          while (!engine.isFinished) {
            _passTurn(engine);
            turns++;
          }
          // Every player had exactly two turns.
          expect(turns, players * 2, reason: '$players players, seat $seat');
          expect(engine.state.endedByLimit, isTrue);
          expect(engine.state.record.rounds, 2);
        }
      }
    });

    test('turnOrderOf counts seats after the starter', () {
      final state = _engine(players: 4, startingSeat: 2).state;
      expect([for (var i = 0; i < 4; i++) state.turnOrderOf(i)], [3, 0, 1, 2]);
    });

    test('random full games in every mode, from every seat, stay valid', () {
      for (final mode in GameMode.values) {
        for (var players = 2; players <= 4; players++) {
          for (var seat = 1; seat <= players; seat++) {
            final seed = mode.index * 100 + players * 10 + seat;
            final engine = _engine(
              players: players,
              startingSeat: seat,
              mode: mode,
              seed: seed,
            );
            final match = _match(
              players: players,
              startingSeat: seat,
              mode: mode,
            );
            final matchPlayers = _matchPlayers(players);
            final choice = Random(seed);
            var guard = 0;

            while (!engine.isFinished) {
              expect(++guard, lessThan(100000));
              if (engine.state.turnState.phase == TurnPhase.rolling) {
                engine.rollDice();
              } else {
                final moves = engine.getValidMoves();
                engine.executeMove(moves[choice.nextInt(moves.length)]);
              }
              final state = engine.state;
              expect(state.startingPlayer.seat, seat);
              final restored = LudoGameStateJsonCodec.decode(
                LudoGameStateJsonCodec.encode(state),
              );
              expect(restored, state);
              if (!state.isFinished) {
                const MatchGameStateValidator().validate(
                  match: match,
                  matchPlayers: matchPlayers,
                  state: restored,
                );
              }
            }

            const MatchGameStateValidator().validateFinished(
              match: match,
              matchPlayers: matchPlayers,
              state: engine.state,
            );
          }
        }
      }
    });

    test('six-heavy random games stay valid after every step', () {
      // Sixes come up about half the time, so long hands of sixes, bonus
      // rolls with sixes still in hand and three-sixes cancels all happen
      // often. Every state the engine reaches must pass the validator,
      // otherwise saving it fails and the match is stuck.
      final rulesToPlay = [
        for (final mode in GameMode.values) (mode, mode.rules),
        (GameMode.hunter, GameRules.hunterV1),
      ];
      for (final (mode, rules) in rulesToPlay) {
        for (var players = 2; players <= 4; players++) {
          for (var game = 0; game < 6; game++) {
            final seed = mode.index * 1000 + players * 100 + game;
            final engine = LudoGameEngine(
              initialState: LudoGameState.initial(
                players: [for (var s = 1; s <= players; s++) _player(s)],
                rules: rules,
              ),
              random: _SixHeavyRandom(seed),
            )..startGame();
            final match = _match(players: players, mode: mode);
            final matchPlayers = _matchPlayers(players);
            final choice = Random(seed);
            var guard = 0;

            while (!engine.isFinished) {
              expect(++guard, lessThan(100000));
              if (engine.state.turnState.phase == TurnPhase.rolling) {
                engine.rollDice();
              } else {
                final moves = engine.getValidMoves();
                engine.executeMove(moves[choice.nextInt(moves.length)]);
              }
              if (!engine.state.isFinished) {
                const MatchGameStateValidator().validate(
                  match: match,
                  matchPlayers: matchPlayers,
                  state: engine.state,
                );
              }
            }
          }
        }
      }
    });
  });

  group('saved state', () {
    test('the starter survives a save and a resume', () {
      final engine = _engine(
        players: 3,
        startingSeat: 2,
        mode: GameMode.classic,
      );
      _passTurn(engine);

      final json = LudoGameStateJsonCodec.encode(engine.state);
      final restored = LudoGameEngine(
        initialState: LudoGameStateJsonCodec.decode(json),
      );

      expect(restored.state.startingPlayerIndex, 1);
      expect(restored.currentPlayer.seat, 3);

      // Rounds keep counting from the starter after the resume.
      _passTurn(restored); // seat 3 -> seat 1
      expect(restored.state.record.rounds, 0);
      _passTurn(restored); // seat 1 -> seat 2 (the starter)
      expect(restored.state.record.rounds, 1);
    });

    test('older snapshots have no starter field and mean seat 1', () {
      final state = _engine(players: 2, startingSeat: 1).state;
      final json = LudoGameStateJsonCodec.encode(state);

      // Seat 1 writes nothing, exactly like before this change.
      final root = jsonDecode(json) as Map<String, dynamic>;
      expect(
        (root['state'] as Map<String, dynamic>).containsKey(
          'startingPlayerIndex',
        ),
        isFalse,
      );
      expect(LudoGameStateJsonCodec.decode(json).startingPlayerIndex, 0);
    });

    test('the validator rejects a snapshot whose starter differs from the '
        'match', () {
      final state = _engine(players: 4, startingSeat: 3).state;
      const validator = MatchGameStateValidator();

      validator.validate(
        match: _match(players: 4, startingSeat: 3),
        matchPlayers: _matchPlayers(4),
        state: state,
      );

      expect(
        () => validator.validate(
          match: _match(players: 4),
          matchPlayers: _matchPlayers(4),
          state: state,
        ),
        throwsA(anything),
      );
      expect(
        () => validator.validate(
          match: _match(players: 4, startingSeat: 3),
          matchPlayers: _matchPlayers(4),
          state: state.copyWith(startingPlayerIndex: 7),
        ),
        throwsA(anything),
      );
    });
  });

  group('making a match', () {
    test('drawStartingSeat gives every seat and nothing else', () {
      for (var players = 2; players <= 4; players++) {
        final random = Random(players);
        final seen = <int>{};
        for (var i = 0; i < 200; i++) {
          seen.add(drawStartingSeat(players, random));
        }
        expect(seen, {for (var s = 1; s <= players; s++) s});
      }
    });

    test('CreateMatch refuses a starting seat outside the match', () async {
      final create = CreateMatch(
        matchRepository: _NoMatchRepo(),
        matchPlayerRepository: _NoMatchPlayerRepo(),
      );
      for (final seat in [0, 4]) {
        await expectLater(
          create(
            match: _match(players: 3, startingSeat: seat),
            players: _matchPlayers(3),
          ),
          throwsArgumentError,
        );
      }
    });

    test('CreateMatch refuses a rounds limit and a time limit together', () {
      expect(const MatchLimit(rounds: 30, minutes: 15).isSingle, isFalse);
      expect(const MatchLimit(rounds: 30).isSingle, isTrue);
      expect(MatchLimit.none.isSingle, isTrue);
      final create = CreateMatch(
        matchRepository: _NoMatchRepo(),
        matchPlayerRepository: _NoMatchPlayerRepo(),
      );
      return expectLater(
        create(
          match: _match(
            players: 2,
            limit: const MatchLimit(rounds: 30, minutes: 15),
          ),
          players: _matchPlayers(2),
        ),
        throwsArgumentError,
      );
    });
  });
}

/// Never reached: validation fails first.
class _NoMatchRepo implements MatchRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('not expected');
}

class _NoMatchPlayerRepo implements MatchPlayerRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('not expected');
}

/// A die that shows a six about half the time.
class _SixHeavyRandom implements Random {
  _SixHeavyRandom(int seed) : _inner = Random(seed);

  final Random _inner;

  @override
  int nextInt(int max) {
    if (max == 6 && _inner.nextBool()) return 5;
    return _inner.nextInt(max);
  }

  @override
  bool nextBool() => _inner.nextBool();

  @override
  double nextDouble() => _inner.nextDouble();
}
