import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_record_repository.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/tournament_players/domain/repositories/tournament_player_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_service.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/share_results.dart';

import '../helpers/test_app.dart';

/// One tournament from start to share, through the real services and
/// database: matches with each kind of limit and without, the automatic
/// move, the match log, the stats, the standings, and management.
void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  test('a whole tournament with every new feature', () async {
    final names = <String, String>{};
    for (final name in ['علي', 'منى', 'سارة']) {
      names[await app.addPlayer(name)] = name;
    }
    final ids = names.keys.toList();
    final t = await app.addTournament(
      'كأس الشتاء',
      createdAt: DateTime(2026),
      playerIds: ids,
      gameModes: {GameMode.fast, GameMode.hunter},
    );

    final service = sl<MatchGameService>();
    const limits = [
      MatchLimit(rounds: 30),
      MatchLimit(minutes: 15),
      MatchLimit.none,
      MatchLimit(rounds: 50),
    ];
    var automatic = 0;

    for (var m = 0; m < limits.length; m++) {
      final matchId = 'm$m';
      final seats = [for (var i = 0; i < 3; i++) ids[(i + m) % 3]];
      final now = DateTime(2026, 1, 2 + m);
      await sl<CreateMatch>()(
        match: Match(
          id: matchId,
          tournamentId: t,
          playersCount: 3,
          status: MatchStatus.pending,
          createdAt: now,
          updatedAt: now,
          gameModeId: (m.isEven ? GameMode.fast : GameMode.hunter).id,
          limit: limits[m],
        ),
        players: [
          for (var i = 0; i < 3; i++)
            MatchPlayer(
              id: '$matchId-$i',
              matchId: matchId,
              playerId: seats[i],
              seat: i + 1,
              points: 0,
              finished: false,
            ),
        ],
      );

      final session = await service.startMatch(
        matchId: matchId,
        playerNames: names,
        random: Random(m + 3),
      );
      expect(session.engine.state.limit, limits[m]);

      final choice = Random(m);
      var actions = 0;
      while (!session.engine.isFinished) {
        expect(++actions, lessThan(100000));
        final engine = session.engine;
        if (engine.state.turnState.phase == TurnPhase.rolling) {
          engine.rollDice();
          // A minute of play every 5 actions (the screen's clock).
          if (actions % 5 == 0) engine.addPlayTime(60);
        } else {
          final moves = engine.getValidMoves();
          final auto = engine.automaticMove();
          if (auto != null) {
            automatic++;
            // executeMove throws for a move that is not legal.
            engine.executeMove(auto);
          } else {
            engine.executeMove(moves[choice.nextInt(moves.length)]);
          }
        }
        if (actions % 25 == 0 && !engine.isFinished) {
          await service.saveSnapshot(session: session);
        }
      }
      await service.completeMatch(session);

      final saved = (await sl<MatchRepository>().getById(matchId))!;
      expect(saved.status, MatchStatus.finished);
      final summary = await sl<MatchRecordRepository>().getSummary(matchId);
      expect(summary, isNotNull);
      expect(summary!.tallies.keys.toSet(), ids.toSet());
      expect(summary.endedByLimit, limits[m].isNone ? isFalse : anything);
      if (limits[m].minutes == 15) {
        // 15 minutes of play end that match well before anyone finishes.
        expect(summary.endedByLimit, isTrue);
      }
    }
    expect(automatic, greaterThan(0));

    // Standings: points first, every player ranked.
    final standings = await sl<TournamentStandingsService>().load(
      tournamentId: t,
      participants: await sl<TournamentPlayerRepository>().getTournamentPlayers(
        t,
      ),
      playerNames: names,
    );
    expect(standings.completedMatches, 4);
    expect(standings.standings, hasLength(3));
    final points = standings.standings.map((s) => s.points).toList();
    expect(points, [...points]..sort((a, b) => b.compareTo(a)));
    expect(points.reduce((a, b) => a + b), 4 * (3 + 2 + 1));

    // Every player's stats add up over the four matches.
    var wins = 0;
    for (final id in ids) {
      final insights = await sl<PlayerInsightsService>().load(id);
      expect(insights.matches, 4);
      expect(insights.matchesWithCounts, 4);
      expect(insights.modes.map((m) => m.matches).reduce((a, b) => a + b), 4);
      expect(insights.opponents, hasLength(2));
      wins += insights.wins;
    }
    expect(wins, 4);

    // Share text lists everyone in standing order.
    final text = standingsShareText(
      tournamentName: 'كأس الشتاء',
      finished: false,
      completedMatches: standings.completedMatches,
      standings: standings.standings,
      nameOf: (id) => names[id]!,
    );
    for (final name in names.values) {
      expect(text, contains(name));
    }

    // Management: rename, modes locked, cancel keeps the results.
    final management = sl<TournamentManagementService>();
    await management.rename(t, 'كأس الشتاء 2026');
    final perms = await management.permissions(t);
    expect(perms.canEditModes, isFalse);
    expect(perms.canDelete, isFalse);
    await management.cancel(t);
    final tournament = await sl<TournamentRepository>().getTournamentById(t);
    expect(tournament!.status, TournamentStatus.cancelled);
    expect(tournament.name, 'كأس الشتاء 2026');
    for (var m = 0; m < limits.length; m++) {
      expect(
        (await sl<MatchRepository>().getById('m$m'))!.status,
        MatchStatus.finished,
      );
    }
  });
}
