import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/tournament_players/domain/repositories/tournament_player_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_service.dart';

import '../../helpers/test_app.dart';

void main() {
  final app = TestApp();
  setUp(app.setUp);
  tearDown(app.tearDown);

  test('a match against the computer gives tournament points only', () async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    final t = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026, 12, 1),
      playerIds: [ali, mona],
    );
    await sl<BotPlayerRepository>().ensure(1);
    // علي beats منى, then beats the computer three times.
    await app.addMatch(t, playerIds: [ali, mona], status: MatchStatus.finished);
    for (var i = 0; i < 3; i++) {
      await app.addMatch(
        t,
        playerIds: ['bot-1', ali],
        status: MatchStatus.finished,
      );
    }

    final stats = await sl<PlayerRepository>().getPlayerStats();
    expect(stats[ali]!.matches, 1);
    expect(stats[ali]!.wins, 1);
    expect(stats.containsKey('bot-1'), isFalse);

    final insights = await sl<PlayerInsightsService>().load(ali);
    expect(insights.matches, 1);
    expect(insights.wins, 1);
    expect(insights.opponents.map((o) => o.opponentId), [mona]);

    final standings = await sl<TournamentStandingsService>().load(
      tournamentId: t,
      participants: await sl<TournamentPlayerRepository>().getTournamentPlayers(
        t,
      ),
    );
    final row = standings.standings.firstWhere((s) => s.playerId == ali);
    // 2 points for beating منى plus 1 point for each second place.
    expect(row.points, 2 + 3);
    // The players list shows the same total points as the standings.
    expect(stats[ali]!.points, row.points);
    expect(stats[ali]!.played, 4);
  });
}
