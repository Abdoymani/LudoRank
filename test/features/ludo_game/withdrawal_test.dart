import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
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
import 'package:ludo_rank/features/matches/domain/services/match_game_state_validator.dart';
import 'package:ludo_rank/features/matches/domain/services/match_points_calculator.dart';

const _colors = [
  LudoPlayerColor.green,
  LudoPlayerColor.yellow,
  LudoPlayerColor.blue,
  LudoPlayerColor.red,
];

LudoPlayer _player(String id, int seat) => LudoPlayer(
  id: id,
  playerId: id,
  name: id,
  color: _colors[seat - 1],
  seat: seat,
  // As the match service does when it makes the match.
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

class _Game {
  final LudoGameEngine engine;
  final Match match;
  final List<MatchPlayer> matchPlayers;
  final Random choice;

  _Game(this.engine, this.match, this.matchPlayers, this.choice);

  LudoGameState get state => engine.state;

  void check() {
    final s = state;
    expect(LudoGameStateJsonCodec.decode(LudoGameStateJsonCodec.encode(s)), s);
    if (s.isFinished) {
      const MatchGameStateValidator().validateFinished(
        match: match,
        matchPlayers: matchPlayers,
        state: s,
      );
    } else {
      const MatchGameStateValidator().validate(
        match: match,
        matchPlayers: matchPlayers,
        state: s,
      );
      expect(s.isOut(s.currentPlayer.playerId), isFalse);
    }
  }

  void step() {
    if (state.turnState.phase == TurnPhase.rolling) {
      engine.rollDice();
    } else {
      final moves = engine.getValidMoves();
      engine.executeMove(moves[choice.nextInt(moves.length)]);
    }
    check();
  }

  void playOut() {
    var actions = 0;
    while (!engine.isFinished) {
      expect(++actions, lessThan(100000));
      step();
    }
  }
}

_Game _newGame(
  List<String> ids, {
  int seed = 1,
  GameMode mode = GameMode.fast,
  MatchLimit limit = MatchLimit.none,
}) {
  final players = [for (var i = 0; i < ids.length; i++) _player(ids[i], i + 1)];
  final now = DateTime(2026);
  final match = Match(
    id: 'm',
    tournamentId: 't',
    playersCount: ids.length,
    status: MatchStatus.playing,
    createdAt: now,
    updatedAt: now,
    gameModeId: mode.id,
    limit: limit,
  );
  final matchPlayers = [
    for (final p in players)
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
      players: players,
      rules: mode.rules,
      limit: limit,
    ),
    random: Random(seed),
  )..startGame();
  return _Game(engine, match, matchPlayers, Random(seed + 7));
}

void main() {
  test('a withdrawn player is last with last-place points, and the match '
      'goes on without them (many random games)', () {
    for (var seed = 0; seed < 80; seed++) {
      final count = 3 + seed % 2;
      final ids = [for (var i = 0; i < count; i++) 'p$i'];
      final game = _newGame(
        ids,
        seed: seed,
        mode: GameMode.values[seed % GameMode.values.length],
      );
      final random = Random(seed);
      for (var i = random.nextInt(120); i > 0 && !game.engine.isFinished; i--) {
        game.step();
      }
      if (game.engine.isFinished) continue;

      final stillIn = [
        for (final p in game.state.players)
          if (!game.state.isOut(p.playerId)) p.playerId,
      ];
      final leaver = stillIn[random.nextInt(stillIn.length)];
      final wasCurrent = game.state.currentPlayer.playerId == leaver;
      final turnsBefore = game.state.record.turns;

      game.engine.withdraw(leaver);
      game.check();

      expect(game.state.isWithdrawn(leaver), isTrue, reason: 'seed $seed');
      final leaverTokens = game.state.getPlayerById(leaver)!.tokens;
      expect(
        leaverTokens.every((t) => t.isInitial || t.isFinished),
        isTrue,
        reason: 'seed $seed: tokens off the board',
      );
      expect(game.state.record.events.last.type, MatchEventType.withdrew);
      if (wasCurrent && !game.engine.isFinished) {
        expect(game.state.currentPlayer.playerId, isNot(leaver));
        expect(game.state.record.turns, greaterThan(turnsBefore));
      }
      expect(game.engine.canWithdraw(leaver), isFalse);
      expect(() => game.engine.withdraw(leaver), throwsStateError);

      game.playOut();

      final result = game.engine.getResult();
      final ranks = result.players.map((p) => p.rank).toList()..sort();
      expect(ranks, [for (var r = 1; r <= count; r++) r], reason: 'seed $seed');
      final mine = result.getPlayerResult(leaver)!;
      expect(mine.rank, count, reason: 'seed $seed');
      expect(mine.withdrawn, isTrue);
      expect(mine.finished, isFalse);
      expect(
        const MatchPointsCalculator().calculate(
          playersCount: count,
          rank: mine.rank,
        ),
        const MatchPointsCalculator().calculate(
          playersCount: count,
          rank: count,
        ),
      );
      // Three players: the other two decide it alone.
      final finishers = result.players.where((p) => p.finished).length;
      expect(finishers, count - 2, reason: 'seed $seed');
    }
  });

  test('when one of two withdraws, the other wins at once', () {
    final game = _newGame(['a', 'b']);
    for (var i = 0; i < 10; i++) {
      game.step();
    }
    game.engine.withdraw('a');
    game.check();

    expect(game.engine.isFinished, isTrue);
    final result = game.engine.getResult();
    expect(result.getPlayerResult('b')!.rank, 1);
    expect(result.getPlayerResult('a')!.rank, 2);
    expect(result.getPlayerResult('a')!.withdrawn, isTrue);
  });

  test('two withdrawals: the first to leave is last', () {
    final game = _newGame(['a', 'b', 'c', 'd'], seed: 4);
    for (var i = 0; i < 30; i++) {
      game.step();
    }
    game.engine.withdraw('b');
    game.check();
    game.engine.withdraw('d');
    game.check();
    expect(game.engine.isFinished, isFalse);
    game.playOut();

    final result = game.engine.getResult();
    expect(result.getPlayerResult('d')!.rank, 3);
    expect(result.getPlayerResult('b')!.rank, 4);
    expect(
      [result.getPlayerResult('a')!.rank, result.getPlayerResult('c')!.rank]
        ..sort(),
      [1, 2],
    );
  });

  test('when the last person withdraws, the computer players are ranked '
      'by progress and the match ends at once', () {
    for (var seed = 0; seed < 20; seed++) {
      final game = _newGame(['p', 'bot-1', 'bot-2'], seed: seed);
      for (var i = 0; i < 60 && !game.engine.isFinished; i++) {
        game.step();
      }
      if (game.engine.isFinished || game.state.isOut('p')) continue;

      game.engine.withdraw('p');
      game.check();

      expect(game.engine.isFinished, isTrue, reason: 'seed $seed');
      expect(game.state.endedByLimit, isFalse);
      final result = game.engine.getResult();
      expect(result.getPlayerResult('p')!.rank, 3);
      final bots = [
        for (final r in [
          ...result.players,
        ]..sort((a, b) => a.rank.compareTo(b.rank)))
          if (!r.withdrawn && !r.finished)
            game.state.getPlayerById(r.playerId)!,
      ];
      for (var i = 1; i < bots.length; i++) {
        final before = game.engine.progressOf(bots[i - 1]);
        final after = game.engine.progressOf(bots[i]);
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

  test('a person withdrawing with another person left keeps the match '
      'going with the computer', () {
    final game = _newGame(['a', 'b', 'bot-1'], seed: 2);
    for (var i = 0; i < 8; i++) {
      game.step();
    }
    game.engine.withdraw('a');
    game.check();
    expect(game.engine.isFinished, isFalse);
  });

  test('a person who finished leaves the computers playing: every saved '
      'state stays valid, and when the other person withdraws it ends', () {
    var reached = 0;
    for (var seed = 0; seed < 40; seed++) {
      final game = _newGame(['p', 'b', 'bot-1', 'bot-2'], seed: seed);
      var guard = 0;
      // check() (every step) saves, reloads and validates the state.
      while (!game.engine.isFinished &&
          !game.state.finishedPlayerIds.contains('p')) {
        expect(++guard, lessThan(100000));
        game.step();
      }
      if (game.engine.isFinished || game.state.isOut('b')) continue;
      reached++;
      game.engine.withdraw('b');
      game.check();
      expect(game.engine.isFinished, isTrue, reason: 'seed $seed');
      final result = game.engine.getResult();
      expect(
        result.getPlayerResult('p')!.rank,
        game.state.finishedPlayerIds.indexOf('p') + 1,
      );
      expect(result.getPlayerResult('b')!.rank, 4);
    }
    expect(reached, greaterThan(0));
  });

  test('a match where a person withdrew still resumes from its save and '
      'plays to the end', () {
    final game = _newGame(['a', 'b', 'c'], seed: 5);
    for (var i = 0; i < 10; i++) {
      game.step();
    }
    final leaver = game.state.players
        .firstWhere((p) => p.playerId != game.state.currentPlayer.playerId)
        .playerId;
    game.engine.withdraw(leaver);
    game.check();
    expect(game.engine.isFinished, isFalse);

    final saved = LudoGameStateJsonCodec.encode(game.state);
    final resumed = _Game(
      LudoGameEngine(
        initialState: LudoGameStateJsonCodec.decode(saved),
        random: Random(11),
      ),
      game.match,
      game.matchPlayers,
      Random(12),
    );
    resumed.check();
    resumed.playOut();
    expect(
      resumed.engine.getResult().getPlayerResult(leaver)!.withdrawn,
      isTrue,
    );
  });

  test('only a running match, and only a player still in it', () {
    final notStarted = LudoGameEngine(
      initialState: LudoGameState.initial(
        players: [_player('a', 1), _player('b', 2)],
      ),
    );
    expect(notStarted.canWithdraw('a'), isFalse);
    expect(() => notStarted.withdraw('a'), throwsStateError);

    final game = _newGame(['a', 'b', 'c']);
    expect(game.engine.canWithdraw('nobody'), isFalse);
    expect(() => game.engine.withdraw('nobody'), throwsStateError);
  });

  test('a computer player can never withdraw', () {
    final game = _newGame(['a', 'bot-1', 'bot-2'], seed: 4);
    expect(game.engine.canWithdraw('bot-1'), isFalse);
    expect(() => game.engine.withdraw('bot-1'), throwsStateError);
    expect(game.engine.state.withdrawnPlayerIds, isEmpty);
    expect(game.engine.canWithdraw('a'), isTrue);
  });

  test('snapshots without withdrawals keep their old shape', () {
    final game = _newGame(['a', 'b']);
    final json = LudoGameStateJsonCodec.encode(game.state);
    expect(json.contains('withdrawnPlayerIds'), isFalse);
    expect(LudoGameStateJsonCodec.decode(json).withdrawnPlayerIds, isEmpty);
  });

  group('saved states that cannot happen are refused', () {
    _Game started() {
      final game = _newGame(['a', 'b', 'c'], seed: 3);
      for (var i = 0; i < 12; i++) {
        game.step();
      }
      return game;
    }

    void expectRefused(_Game game, LudoGameState state) {
      expect(
        () => const MatchGameStateValidator().validate(
          match: game.match,
          matchPlayers: game.matchPlayers,
          state: state,
        ),
        throwsA(anything),
      );
    }

    test('the current player withdrawn', () {
      final game = started();
      final current = game.state.currentPlayer.playerId;
      expectRefused(game, game.state.copyWith(withdrawnPlayerIds: [current]));
    });

    test('an unknown or repeated withdrawn player', () {
      final game = started();
      final other = game.state.players
          .firstWhere((p) => p.playerId != game.state.currentPlayer.playerId)
          .playerId;
      expectRefused(game, game.state.copyWith(withdrawnPlayerIds: ['ghost']));
      final clean = game.state.players.firstWhere((p) => p.playerId == other);
      final home = clean.copyWith(
        tokens: [
          for (final t in clean.tokens)
            t.copyWith(
              position: const Position(row: 0, column: 0),
              positionInPath: -1,
              state: LudoTokenState.initial,
            ),
        ],
      );
      final players = [
        for (final p in game.state.players) p.playerId == other ? home : p,
      ];
      expectRefused(
        game,
        game.state.copyWith(
          players: players,
          withdrawnPlayerIds: [other, other],
        ),
      );
    });

    // Classic: at the start every token is at home, so only the
    // withdrawal itself can make these states wrong (seat 1, a computer
    // player, plays first).
    _Game atStart(List<String> ids) => _newGame(ids, mode: GameMode.classic);

    void expectRefusedFor(_Game game, LudoGameState state, String reason) {
      expect(
        () => const MatchGameStateValidator().validate(
          match: game.match,
          matchPlayers: game.matchPlayers,
          state: state,
        ),
        throwsA(predicate((e) => e.toString().contains(reason))),
      );
    }

    void expectValid(_Game game, LudoGameState state) {
      const MatchGameStateValidator().validate(
        match: game.match,
        matchPlayers: game.matchPlayers,
        state: state,
      );
    }

    test('a computer player saved as withdrawn', () {
      final game = atStart(['bot-1', 'a', 'bot-2']);
      expectRefusedFor(
        game,
        game.state.copyWith(withdrawnPlayerIds: ['bot-2']),
        'لاعب الكمبيوتر',
      );
    });

    test('a running match where every person withdrew', () {
      final game = atStart(['bot-1', 'a', 'bot-2']);
      expectRefusedFor(
        game,
        game.state.copyWith(withdrawnPlayerIds: ['a']),
        'كل اللاعبين البشر انسحبوا',
      );
    });

    test('a running match where one of two people withdrew is fine', () {
      final game = atStart(['bot-1', 'a', 'b']);
      expectValid(game, game.state.copyWith(withdrawnPlayerIds: ['a']));
    });

    test('a withdrawn player with a token on the board', () {
      final game = _newGame(['a', 'b', 'c'], seed: 9);
      var guard = 0;
      String? onBoard;
      while (onBoard == null) {
        expect(++guard, lessThan(5000));
        game.step();
        for (final p in game.state.players) {
          if (p.playerId != game.state.currentPlayer.playerId &&
              p.tokens.any((t) => !t.isInitial && !t.isFinished)) {
            onBoard = p.playerId;
          }
        }
      }
      expectRefused(game, game.state.copyWith(withdrawnPlayerIds: [onBoard]));
    });
  });
}
