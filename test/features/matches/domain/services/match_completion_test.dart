import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/matches/domain/services/match_points_calculator.dart';
import 'package:ludo_rank/core/database/database.dart' as db;
import 'package:ludo_rank/core/database/drift_transaction_runner.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/available_rolls.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/dice_roll.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/game_result.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/match_players/data/repositories/match_player_repository_impl.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_game_state_repository_impl.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_record_repository_impl.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_repository_impl.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/cancel_match.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_session.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_state_validator.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_game_provider.dart';
import 'package:ludo_rank/features/players/data/repositories/player_repository_impl.dart';
import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/tournament_players/data/repositories/tournament_player_repository_impl.dart';
import 'package:ludo_rank/features/tournament_players/domain/entities/tournament_player.dart';
import 'package:ludo_rank/features/tournaments/data/repositories/tournament_repository_impl.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';

final _now = DateTime(2026, 11, 27);

/// Fails exactly when the match is marked finished, like a crash in the
/// middle of saving the result.
class _CrashOnFinish extends MatchRepositoryImpl {
  _CrashOnFinish(super.dao);

  bool crash = true;

  @override
  Future<void> update(Match match) async {
    if (crash && match.status == MatchStatus.finished) {
      throw StateError('simulated crash');
    }
    return super.update(match);
  }
}

/// Plays random legal moves until the engine reports a finished game.
void playToEnd(MatchGameSession session, {int seed = 1}) {
  final random = Random(seed);
  final engine = session.engine;
  var guard = 0;
  while (!engine.isFinished) {
    if (++guard > 100000) fail('game never finished');
    if (engine.state.turnState.phase == TurnPhase.rolling) {
      engine.rollDice();
    } else {
      final moves = engine.getValidMoves();
      engine.executeMove(moves[random.nextInt(moves.length)]);
    }
  }
}

void main() {
  late db.AppDatabase database;
  late MatchPlayerRepositoryImpl matchPlayers;
  late _CrashOnFinish matches;
  late MatchGameStateRepositoryImpl gameStates;
  late MatchGameService service;

  const names = {'p1': 'Ahmed', 'p2': 'Omar', 'p3': 'Ali'};

  setUp(() async {
    database = db.AppDatabase.forTesting(NativeDatabase.memory());
    matchPlayers = MatchPlayerRepositoryImpl(database.matchPlayerDao);
    matches = _CrashOnFinish(database.matchDao);
    gameStates = MatchGameStateRepositoryImpl(database.matchDao);
    service = MatchGameService(
      matchRepository: matches,
      matchPlayerRepository: matchPlayers,
      gameStateRepository: gameStates,
      transactionRunner: DriftTransactionRunner(database),
      recordRepository: MatchRecordRepositoryImpl(database),
    );

    final players = PlayerRepositoryImpl(database.playerDao);
    for (final entry in names.entries) {
      await players.addPlayer(
        Player(
          id: entry.key,
          name: entry.value,
          createdAt: _now,
          updatedAt: _now,
        ),
      );
    }
    await TournamentRepositoryImpl(database.tournamentDao).addTournament(
      Tournament(
        id: 't1',
        name: 't1',
        status: TournamentStatus.draft,
        createdAt: _now,
        updatedAt: _now,
      ),
    );
    final tPlayers = TournamentPlayerRepositoryImpl(
      database.tournamentPlayerDao,
    );
    for (final id in names.keys) {
      await tPlayers.addPlayer(
        TournamentPlayer(
          id: 't1-$id',
          tournamentId: 't1',
          playerId: id,
          joinedAt: _now,
        ),
      );
    }
    await CreateMatch(
      matchRepository: matches,
      matchPlayerRepository: matchPlayers,
    )(
      match: Match(
        id: 'm1',
        tournamentId: 't1',
        playersCount: 3,
        status: MatchStatus.pending,
        createdAt: _now,
        updatedAt: _now,
      ),
      players: [
        for (final (i, id) in names.keys.indexed)
          MatchPlayer(
            id: 'm1-$id',
            matchId: 'm1',
            playerId: id,
            seat: i + 1,
            points: 0,
            finished: false,
          ),
      ],
    );
  });

  tearDown(() => database.close());

  Future<MatchGameSession> finishedSession() async {
    final session = await service.startMatch(
      matchId: 'm1',
      playerNames: names,
      random: Random(7),
    );
    playToEnd(session);
    return session;
  }

  test('a chosen starting seat is saved, plays first, survives a resume and '
      'the match still completes', () async {
    await CreateMatch(
      matchRepository: matches,
      matchPlayerRepository: matchPlayers,
    )(
      match: Match(
        id: 'm2',
        tournamentId: 't1',
        playersCount: 3,
        status: MatchStatus.pending,
        createdAt: _now,
        updatedAt: _now,
        startingSeat: 3,
      ),
      players: [
        for (final (i, id) in names.keys.indexed)
          MatchPlayer(
            id: 'm2-$id',
            matchId: 'm2',
            playerId: id,
            seat: i + 1,
            points: 0,
            finished: false,
          ),
      ],
    );
    expect((await matches.getById('m2'))!.startingSeat, 3);

    final session = await service.startMatch(
      matchId: 'm2',
      playerNames: names,
      random: Random(3),
    );
    expect(session.engine.currentPlayer.seat, 3);
    expect(session.engine.currentPlayer.playerId, 'p3');

    // A few turns, saved, then resumed as after closing the app.
    for (var i = 0; i < 5; i++) {
      final engine = session.engine;
      if (engine.state.turnState.phase == TurnPhase.rolling) {
        engine.rollDice();
      } else {
        engine.executeMove(engine.getValidMoves().first);
      }
    }
    await service.saveSnapshot(session: session);

    final resumed = await service.resumeMatch(matchId: 'm2');
    expect(resumed.match.startingSeat, 3);
    expect(resumed.engine.state.startingPlayer.seat, 3);
    expect(resumed.engine.state, session.engine.state);

    playToEnd(resumed, seed: 4);
    matches.crash = false;
    await service.completeMatch(resumed);
    expect((await matches.getById('m2'))!.status, MatchStatus.finished);
  });

  test('a crash while saving the result leaves no partial change', () async {
    final session = await finishedSession();

    await expectLater(service.completeMatch(session), throwsStateError);

    // No points on a playing match (the old non-atomic bug).
    final rows = await matchPlayers.getMatchPlayers('m1');
    expect(rows.every((row) => row.points == 0 && row.rank == null), isTrue);
    expect((await matches.getById('m1'))!.status, MatchStatus.playing);

    // The final board was saved before the transaction.
    final saved = await gameStates.loadGameState('m1');
    expect(saved, isNotNull);
    expect(saved!.isFinished, isTrue);
  });

  test('resume after that crash restores the finished game and completes '
      'it without replaying the last move', () async {
    final session = await finishedSession();
    final expected = session.result;
    await expectLater(service.completeMatch(session), throwsStateError);

    matches.crash = false;

    final provider = MatchGameProvider(service: service);
    await provider.resumeMatch(matchId: 'm1');

    expect(provider.error, isNull);
    expect(provider.isGameFinished, isTrue);
    expect(provider.isFinished, isTrue);
    expect(provider.matchStatus, MatchStatus.finished);
    expect(provider.completedPlayers, hasLength(3));

    final rows = await matchPlayers.getMatchPlayers('m1');
    for (final row in rows) {
      final result = expected.getPlayerResult(row.playerId)!;
      expect(row.rank, result.rank);
      expect(row.points, 3 - result.rank + 1);
    }
    expect((await matches.getById('m1'))!.status, MatchStatus.finished);
    expect(await database.matchDao.getGameStateJson('m1'), isNull);
    provider.dispose();
  });

  test('successful completion saves points, status and clears the snapshot '
      'together', () async {
    matches.crash = false;
    final session = await finishedSession();

    final updated = await service.completeMatch(session);

    expect(updated, hasLength(3));
    expect((await matches.getById('m1'))!.status, MatchStatus.finished);
    expect(await database.matchDao.getGameStateJson('m1'), isNull);
    final points = (await matchPlayers.getMatchPlayers(
      'm1',
    )).map((p) => p.points).toList()..sort();
    expect(points, [1, 2, 3]);
  });

  // The two transactions can start in either order, at any point of each
  // other: one wins, and the match is never half of each.
  for (var delay = 0; delay <= 12; delay++) {
    test('a cancel $delay steps after a result starts saving: exactly one '
        'of them happens', () async {
      matches.crash = false;
      final session = await finishedSession();
      final cancelMatch = CancelMatch(
        matchRepository: matches,
        gameStateRepository: gameStates,
        transactionRunner: DriftTransactionRunner(database),
      );

      Future<bool> worked(Future<Object?> work) =>
          work.then((_) => true, onError: (_) => false);
      final completing = worked(service.completeMatch(session));
      for (var i = 0; i < delay; i++) {
        await Future<void>.value();
      }
      final cancelling = worked(cancelMatch('m1'));
      final completed = await completing;
      final cancelled = await cancelling;

      expect(completed, isNot(cancelled));
      expect(
        (await matches.getById('m1'))!.status,
        completed ? MatchStatus.finished : MatchStatus.cancelled,
      );
      final rows = await matchPlayers.getMatchPlayers('m1');
      expect(rows.every((row) => (row.points > 0) == completed), isTrue);
      expect(await database.matchDao.getGameStateJson('m1'), isNull);
    });
  }

  for (final cancelFirst in [false, true]) {
    test('a final cancelled while its result is saved (cancel first: '
        '$cancelFirst): the match, its points and the tournament always '
        'agree', () async {
      matches.crash = false;
      final tournaments = TournamentRepositoryImpl(database.tournamentDao);
      await database.customStatement("UPDATE matches SET is_final = 1");
      final finalService = MatchGameService(
        matchRepository: matches,
        matchPlayerRepository: matchPlayers,
        gameStateRepository: gameStates,
        transactionRunner: DriftTransactionRunner(database),
        recordRepository: MatchRecordRepositoryImpl(database),
        tournamentLifecycle: TournamentLifecycleService(
          tournamentRepository: tournaments,
          matchRepository: matches,
        ),
      );
      final cancelMatch = CancelMatch(
        matchRepository: matches,
        gameStateRepository: gameStates,
        transactionRunner: DriftTransactionRunner(database),
      );
      Future<bool> worked(Future<Object?> work) =>
          work.then((_) => true, onError: (_) => false);

      for (var delay = 0; delay <= 12; delay++) {
        for (final sql in [
          "UPDATE tournaments SET status = 'running'",
          "UPDATE matches SET status = 'pending', game_state_json = NULL",
          'UPDATE match_players SET points = 0, "rank" = NULL, finished = 0',
          'DELETE FROM match_player_stats',
        ]) {
          await database.customStatement(sql);
        }
        final session = await finishedSession();
        final steps = [
          () => worked(finalService.completeMatch(session)),
          () => worked(cancelMatch('m1')),
        ];
        final first = steps[cancelFirst ? 1 : 0]();
        for (var i = 0; i < delay; i++) {
          await Future<void>.value();
        }
        final second = steps[cancelFirst ? 0 : 1]();
        final results = [await first, await second];
        final completed = results[cancelFirst ? 1 : 0];
        final cancelled = results[cancelFirst ? 0 : 1];

        expect(completed, isNot(cancelled), reason: 'delay $delay');
        expect(
          (await matches.getById('m1'))!.status,
          completed ? MatchStatus.finished : MatchStatus.cancelled,
        );
        expect(
          (await tournaments.getTournamentById('t1'))!.status,
          completed ? TournamentStatus.finished : TournamentStatus.running,
        );
        final rows = await matchPlayers.getMatchPlayers('m1');
        expect(rows.every((row) => (row.points > 0) == completed), isTrue);
        expect(await database.matchDao.getGameStateJson('m1'), isNull);
      }
    });
  }

  for (var delay = 0; delay <= 12; delay++) {
    test('a cancel $delay steps after a match starts loading never leaves '
        'it playing', () async {
      final starting = service
          .startMatch(matchId: 'm1', playerNames: names, random: Random(7))
          .then((_) => true, onError: (_) => false);
      for (var i = 0; i < delay; i++) {
        await Future<void>.value();
      }
      await CancelMatch(
        matchRepository: matches,
        gameStateRepository: gameStates,
        transactionRunner: DriftTransactionRunner(database),
      )('m1');
      await starting;

      expect((await matches.getById('m1'))!.status, MatchStatus.cancelled);
      expect(await database.matchDao.getGameStateJson('m1'), isNull);
    });
  }

  test('a board saved late never lands on a cancelled match', () async {
    final session = await service.startMatch(
      matchId: 'm1',
      playerNames: names,
      random: Random(7),
    );
    await CancelMatch(
      matchRepository: matches,
      gameStateRepository: gameStates,
      transactionRunner: DriftTransactionRunner(database),
    )('m1');

    await expectLater(service.saveSnapshot(session: session), throwsStateError);
    expect(await database.matchDao.getGameStateJson('m1'), isNull);
    expect((await matches.getById('m1'))!.status, MatchStatus.cancelled);
  });

  test('completion stores the match log and the counts per player', () async {
    matches.crash = false;
    final session = await finishedSession();
    final record = session.engine.state.record;

    await service.completeMatch(session);

    final summary = await MatchRecordRepositoryImpl(database).getSummary('m1');
    expect(summary, isNotNull);
    expect(summary!.rounds, record.rounds);
    expect(summary.events, record.events);
    expect(summary.endedByLimit, isFalse);
    expect(summary.tallies.keys.toSet(), names.keys.toSet());
    for (final id in names.keys) {
      expect(summary.tallies[id], record.tallyOf(id));
    }
  });

  test('a crash while saving the result stores no log either', () async {
    final session = await finishedSession();
    await expectLater(service.completeMatch(session), throwsStateError);
    expect(await MatchRecordRepositoryImpl(database).getSummary('m1'), isNull);
    final stats = await database.select(database.matchPlayerStats).get();
    expect(stats, isEmpty);
  });

  test('a match with a rounds limit ends by it and saves every rank', () async {
    matches.crash = false;
    await database.customStatement(
      "UPDATE matches SET limit_rounds = 4 WHERE id = 'm1'",
    );
    final session = await service.startMatch(
      matchId: 'm1',
      playerNames: names,
      random: Random(3),
    );
    expect(session.engine.state.limit.rounds, 4);
    playToEnd(session);
    expect(session.engine.state.endedByLimit, isTrue);

    await service.completeMatch(session);

    expect((await matches.getById('m1'))!.status, MatchStatus.finished);
    final ranks = (await matchPlayers.getMatchPlayers(
      'm1',
    )).map((p) => p.rank).toList()..sort();
    expect(ranks, [1, 2, 3]);
    final summary = await MatchRecordRepositoryImpl(database).getSummary('m1');
    expect(summary!.endedByLimit, isTrue);
    expect(summary.limit.rounds, 4);
  });

  test('completeMatchFromResult rolls back points when the status write '
      'fails (audit probe P1)', () async {
    final session = await service.startMatch(matchId: 'm1', playerNames: names);
    await expectLater(
      service.completeMatchFromResult(
        session: session,
        result: const GameResult(
          isFinished: true,
          players: [
            GamePlayerResult(playerId: 'p1', rank: 1, finished: true),
            GamePlayerResult(playerId: 'p2', rank: 2, finished: true),
            GamePlayerResult(playerId: 'p3', rank: 3, finished: false),
          ],
        ),
      ),
      throwsStateError,
    );
    final rows = await matchPlayers.getMatchPlayers('m1');
    expect(rows.map((e) => e.points), [0, 0, 0]);
    expect(await database.matchDao.getGameStateJson('m1'), isNotNull);
  });

  group('resume of an older snapshot', () {
    test('derived fields are repaired instead of locking the match', () async {
      final session = await service.startMatch(
        matchId: 'm1',
        playerNames: names,
      );
      final first = session.state.players.first;
      final tokens = [...first.tokens];
      tokens[0] = tokens[0].copyWith(
        id: 'old-id',
        state: LudoTokenState.normal,
        homeEntryPending: true,
      );
      final old = session.state.copyWith(
        players: [
          first.copyWith(tokens: tokens),
          ...session.state.players.skip(1),
        ],
      );
      await gameStates.saveGameState(matchId: 'm1', state: old);

      final resumed = await service.resumeMatch(matchId: 'm1');
      final token = resumed.state.players.first.tokens.first;
      expect(token.state, LudoTokenState.safe);
      expect(token.id, '${first.playerId}-token-0');
      expect(token.homeEntryPending, isFalse);
    });

    test('a real contradiction is still refused', () async {
      final session = await service.startMatch(
        matchId: 'm1',
        playerNames: names,
      );
      final broken = session.state.copyWith(
        turnState: TurnState(
          playerId: session.state.turnState.playerId,
          rolls: const [DiceRoll(value: 6, sequence: 1)],
          availableRolls: const AvailableRolls(
            rolls: [DiceRoll(value: 6, sequence: 1)],
          ),
          sixRollCount: 1,
          phase: TurnPhase.playing,
        ),
      );
      await gameStates.saveGameState(matchId: 'm1', state: broken);

      await expectLater(service.resumeMatch(matchId: 'm1'), throwsStateError);
    });
  });

  group('validateFinished', () {
    test(
      'accepts a real finished game and validate() still rejects it',
      () async {
        final session = await finishedSession();
        const validator = MatchGameStateValidator();

        validator.validateFinished(
          match: session.match,
          matchPlayers: session.matchPlayers,
          state: session.state,
        );
        expect(
          () => validator.validate(
            match: session.match,
            matchPlayers: session.matchPlayers,
            state: session.state,
          ),
          throwsStateError,
        );
      },
    );

    test('rejects an active game and a finished game with too few '
        'finishers', () async {
      final session = await service.startMatch(
        matchId: 'm1',
        playerNames: names,
      );
      const validator = MatchGameStateValidator();

      expect(
        () => validator.validateFinished(
          match: session.match,
          matchPlayers: session.matchPlayers,
          state: session.state,
        ),
        throwsStateError,
      );
      expect(
        () => validator.validateFinished(
          match: session.match,
          matchPlayers: session.matchPlayers,
          state: session.state.copyWith(
            isFinished: true,
            turnState: session.state.turnState.copyWith(
              phase: TurnPhase.completed,
            ),
          ),
        ),
        throwsStateError,
      );
    });

    test('saveFinalSnapshot refuses an unfinished game', () async {
      final session = await service.startMatch(
        matchId: 'm1',
        playerNames: names,
      );
      expect(
        () => service.saveFinalSnapshot(session: session),
        throwsStateError,
      );
    });
  });

  test('a withdrawal survives a resume and is saved with last-place '
      'points', () async {
    final session = await service.startMatch(
      matchId: 'm1',
      playerNames: names,
      random: Random(5),
    );
    matches.crash = false;
    session.engine.withdraw('p2');
    await service.saveSnapshot(session: session);

    final resumed = await service.resumeMatch(matchId: 'm1');
    expect(resumed.state.isWithdrawn('p2'), isTrue);
    playToEnd(resumed);
    await service.completeMatch(resumed);

    final rows = {
      for (final r in await matchPlayers.getMatchPlayers('m1')) r.playerId: r,
    };
    expect(rows['p2']!.withdrawn, isTrue);
    expect(rows['p2']!.rank, 3);
    expect(rows['p2']!.finished, isFalse);
    expect(
      rows['p2']!.points,
      const MatchPointsCalculator().calculate(playersCount: 3, rank: 3),
    );
    expect(rows['p1']!.withdrawn || rows['p3']!.withdrawn, isFalse);
    expect({rows['p1']!.rank, rows['p3']!.rank}, {1, 2});
  });

  test(
    'a result with a withdrawn player above the others is refused',
    () async {
      matches.crash = false;
      final session = await service.startMatch(
        matchId: 'm1',
        playerNames: names,
        random: Random(5),
      );
      session.engine.withdraw('p2');
      playToEnd(session);
      final good = session.result;
      final bad = GameResult(
        isFinished: true,
        players: [
          for (final r in good.players)
            r.playerId == 'p2'
                ? GamePlayerResult(
                    playerId: 'p2',
                    rank: 1,
                    finished: false,
                    withdrawn: true,
                  )
                : GamePlayerResult(
                    playerId: r.playerId,
                    rank: r.rank + 1,
                    finished: r.finished,
                  ),
        ],
      );
      await expectLater(
        service.completeMatchFromResult(session: session, result: bad),
        throwsStateError,
      );
    },
  );
}
