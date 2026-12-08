import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';
import 'package:ludo_rank/features/players/presentation/pages/players_page.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/players/presentation/widgets/player_stats_sheet.dart';
import 'package:ludo_rank/features/tournament_players/domain/repositories/tournament_player_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_service.dart';

import '../../helpers/test_app.dart';

/// "إجمالي النقط" (decision 08, 2026-12-06): counted like the standings,
/// so computer matches count, the final does not, and cancelled
/// tournaments count with "all tournaments".
void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  Future<int> standingPoints(String tournamentId, String playerId) async {
    final snapshot = await sl<TournamentStandingsService>().load(
      tournamentId: tournamentId,
      participants: await sl<TournamentPlayerRepository>().getTournamentPlayers(
        tournamentId,
      ),
    );
    return snapshot.standings.firstWhere((s) => s.playerId == playerId).points;
  }

  test('total points follow the standings: computer matches in, the final '
      'and unfinished matches out, cancelled tournaments in', () async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    await sl<BotPlayerRepository>().ensure(1);
    final cup = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, mona],
    );
    final old = await app.addTournament(
      'قديمة',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, mona],
    );
    // (points = players - place + 1)
    // cup: ali 1st of 3 (3), ali 2nd of 3 against the computer (2),
    // a final ali wins (left out), and a cancelled and a pending match.
    await app.addMatch(
      cup,
      playerIds: [ali, mona, 'bot-1'],
      status: MatchStatus.finished,
    );
    await app.addMatch(
      cup,
      playerIds: ['bot-1', ali, mona],
      status: MatchStatus.finished,
    );
    await app.addMatch(
      cup,
      playerIds: [ali, mona],
      status: MatchStatus.finished,
      isFinal: true,
    );
    await app.addMatch(
      cup,
      playerIds: [ali, mona],
      status: MatchStatus.cancelled,
    );
    await app.addMatch(cup, playerIds: [ali, mona]);
    // old: ali 2nd of 2 (1), then the tournament is cancelled.
    await app.addMatch(
      old,
      playerIds: [mona, ali],
      status: MatchStatus.finished,
    );
    await app.database.customStatement(
      "UPDATE tournaments SET status = 'cancelled' WHERE id = '$old'",
    );

    final inCup = await sl<PlayerInsightsService>().load(
      ali,
      tournamentId: cup,
    );
    expect(inCup.totalPoints, 3 + 2);
    expect(inCup.totalPoints, await standingPoints(cup, ali));

    final all = await sl<PlayerInsightsService>().load(ali);
    expect(all.totalPoints, 3 + 2 + 1);
    // The players list shows the same number (decision 2026-12-08).
    final card = (await sl<PlayerRepository>().getPlayerStats())[ali]!;
    expect(card.points, all.totalPoints);
  });

  test('a player who only met the computer still has their points and '
      'their tournament in the filter', () async {
    final ali = await app.addPlayer('علي');
    await sl<BotPlayerRepository>().ensure(1);
    final cup = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali],
    );
    await app.addMatch(
      cup,
      playerIds: [ali, 'bot-1'],
      status: MatchStatus.finished,
    );

    final all = await sl<PlayerInsightsService>().load(ali);
    expect(all.matches, 0);
    expect(all.totalPoints, 2);
    expect(all.tournaments.map((t) => t.id), [cup]);
    final card = (await sl<PlayerRepository>().getPlayerStats())[ali]!;
    expect([card.matches, card.points, card.played], [0, 2, 1]);
  });

  testWidgets('the players list shows a computer-only player their points '
      'and the stats button', (tester) async {
    final ali = await app.addPlayer('علي');
    await app.addPlayer('منى');
    await sl<BotPlayerRepository>().ensure(1);
    final cup = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali],
    );
    await app.addMatch(
      cup,
      playerIds: [ali, 'bot-1'],
      status: MatchStatus.finished,
    );

    await app.pumpPage(tester, const PlayersPage());
    await tester.pumpAndSettle();

    expect(find.text('2 نقطة'), findsOneWidget);
    expect(find.byKey(ValueKey('player-stats-$ali')), findsOneWidget);
    // منى never played: no numbers, no stats button.
    expect(find.text('لسه ملعبش مباريات'), findsOneWidget);
  });

  testWidgets('the sheet shows the total for a computer-only player', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerStatsSheet(
            player: Player(
              id: 'p',
              name: 'علي',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
            nameOf: (id) => id,
            load: (_) async => const PlayerInsights(
              matches: 0,
              wins: 0,
              matchesWithCounts: 0,
              captures: 0,
              timesCaptured: 0,
              sixes: 0,
              rolls: 0,
              modes: [],
              opponents: [],
              totalPoints: 5,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('player-total-points')),
        matching: find.text('5'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the stats sheet shows the total', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerStatsSheet(
            player: Player(
              id: 'p',
              name: 'علي',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
            nameOf: (id) => id,
            load: (_) async => const PlayerInsights(
              matches: 3,
              wins: 1,
              matchesWithCounts: 0,
              captures: 0,
              timesCaptured: 0,
              sixes: 0,
              rolls: 0,
              modes: [],
              opponents: [],
              totalPoints: 17,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('player-total-points')),
        matching: find.text('17'),
      ),
      findsOneWidget,
    );
    expect(find.text('إجمالي النقط'), findsOneWidget);
  });
}
