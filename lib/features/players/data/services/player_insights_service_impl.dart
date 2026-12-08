import 'package:drift/drift.dart';
import 'package:ludo_rank/features/players/data/data_sources/local/bot_player_sql.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';

import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';

/// Reads [PlayerInsights] straight from the database (finished matches
/// only; cancelled and open matches never count).
class PlayerInsightsServiceImpl implements PlayerInsightsService {
  final AppDatabase _db;
  final HonoursService _honours;

  PlayerInsightsServiceImpl(this._db, {required HonoursService honours})
    : _honours = honours;

  /// All finished matches, or only [tournamentId]'s.
  @override
  Future<PlayerInsights> load(String playerId, {String? tournamentId}) async {
    final id = Variable<String>(playerId);
    final inTournament = tournamentId == null ? '' : 'AND m.tournament_id = ? ';
    List<Variable<Object>> vars() => [
      id,
      if (tournamentId != null) Variable<String>(tournamentId),
    ];

    final modeRows = await _db
        .customSelect(
          'SELECT m.game_mode AS mode, COUNT(*) AS matches, '
          'SUM(CASE WHEN mp.rank = 1 THEN 1 ELSE 0 END) AS wins '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'WHERE mp.player_id = ? AND ${BotPlayerSql.recordMatch} '
          '$inTournament'
          'GROUP BY m.game_mode',
          variables: vars(),
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();

    final modes = <ModeRecord>[];
    var matches = 0;
    var wins = 0;
    for (final row in modeRows) {
      final count = row.read<int>('matches');
      final won = row.read<int>('wins');
      matches += count;
      wins += won;
      final mode = GameMode.fromId(row.read<String>('mode'));
      if (mode != null) {
        modes.add(ModeRecord(mode: mode, matches: count, wins: won));
      }
    }
    modes.sort((a, b) => a.mode.index.compareTo(b.mode.index));

    final counts = await _db
        .customSelect(
          'SELECT COUNT(*) AS n, COALESCE(SUM(s.captures), 0) AS captures, '
          'COALESCE(SUM(s.times_captured), 0) AS captured, '
          'COALESCE(SUM(s.sixes), 0) AS sixes, '
          'COALESCE(SUM(s.rolls), 0) AS rolls '
          'FROM match_player_stats s JOIN matches m ON m.id = s.match_id '
          'WHERE s.player_id = ? AND ${BotPlayerSql.recordMatch} '
          '$inTournament',
          variables: vars(),
          readsFrom: {_db.matchPlayerStats, _db.matches, _db.matchPlayers},
        )
        .getSingle();

    final rivalRows = await _db
        .customSelect(
          'SELECT op.player_id AS opponent, COUNT(*) AS matches, '
          'SUM(CASE WHEN mp.rank < op.rank THEN 1 ELSE 0 END) AS ahead, '
          'SUM(CASE WHEN mp.rank > op.rank THEN 1 ELSE 0 END) AS behind '
          'FROM match_players mp '
          'JOIN match_players op ON op.match_id = mp.match_id '
          'AND op.player_id != mp.player_id '
          'JOIN matches m ON m.id = mp.match_id '
          'WHERE mp.player_id = ? AND ${BotPlayerSql.recordMatch} '
          '$inTournament'
          'GROUP BY op.player_id ORDER BY matches DESC',
          variables: vars(),
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();

    final places = await _db
        .customSelect(
          'SELECT '
          'COALESCE(SUM(CASE WHEN mp.rank = 1 THEN 1 ELSE 0 END), 0) AS p1, '
          'COALESCE(SUM(CASE WHEN mp.rank = 2 THEN 1 ELSE 0 END), 0) AS p2, '
          'COALESCE(SUM(CASE WHEN mp.rank = 3 THEN 1 ELSE 0 END), 0) AS p3, '
          'COALESCE(SUM(CASE WHEN mp.rank = 4 THEN 1 ELSE 0 END), 0) AS p4, '
          'COALESCE(SUM(CASE WHEN mp.rank = m.players_count '
          'THEN 1 ELSE 0 END), 0) AS lasts, '
          'COALESCE(SUM(CASE WHEN mp.rank = 1 THEN 0 ELSE 1 END), 0) '
          'AS losses, '
          'COALESCE(SUM(CASE WHEN mp.withdrawn = 1 THEN 1 ELSE 0 END), 0) '
          'AS withdrawals, '
          'AVG(mp.rank) AS average_rank '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'WHERE mp.player_id = ? AND ${BotPlayerSql.recordMatch} '
          '$inTournament',
          variables: vars(),
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .getSingle();

    final last = await _db
        .customSelect(
          'SELECT t.name AS tournament, mp.rank AS rank, '
          'm.players_count AS players, mp.points AS points '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'JOIN tournaments t ON t.id = m.tournament_id '
          'WHERE mp.player_id = ? AND ${BotPlayerSql.recordMatch} '
          '$inTournament'
          'ORDER BY m.updated_at DESC, m.match_number DESC LIMIT 1',
          variables: vars(),
          readsFrom: {_db.matchPlayers, _db.matches, _db.tournaments},
        )
        .getSingleOrNull();

    // Like the standings: computer matches count, the final does not.
    final points = await _db
        .customSelect(
          'SELECT COALESCE(SUM(mp.points), 0) AS total '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          "WHERE mp.player_id = ? AND m.status = '${MatchStatus.finished.dbValue}' "
          'AND m.is_final = 0 '
          '$inTournament',
          variables: vars(),
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .getSingle();

    final played = await _db
        .customSelect(
          'SELECT t.id AS id, t.name AS name, MAX(m.updated_at) AS last '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'JOIN tournaments t ON t.id = m.tournament_id '
          // Any finished match, computer ones too: total points counts
          // them, so their tournament must be in the filter.
          "WHERE mp.player_id = ? AND m.status = '${MatchStatus.finished.dbValue}' "
          'GROUP BY t.id ORDER BY last DESC',
          variables: [id],
          readsFrom: {_db.matchPlayers, _db.matches, _db.tournaments},
        )
        .get();

    final titles = [
      for (final title in await _honours.titles())
        if (title.championIds.contains(playerId) &&
            (tournamentId == null || title.tournamentId == tournamentId))
          title.tournamentName,
    ];

    return PlayerInsights(
      titles: titles,
      streak: await _honours.streakOf(playerId, tournamentId: tournamentId),
      tournaments: [
        for (final row in played)
          PlayedTournament(
            id: row.read<String>('id'),
            name: row.read<String>('name'),
          ),
      ],
      matches: matches,
      wins: wins,
      matchesWithCounts: counts.read<int>('n'),
      captures: counts.read<int>('captures'),
      timesCaptured: counts.read<int>('captured'),
      sixes: counts.read<int>('sixes'),
      rolls: counts.read<int>('rolls'),
      modes: modes,
      placements: {
        for (final place in const [1, 2, 3, 4])
          if (places.read<int>('p$place') > 0)
            place: places.read<int>('p$place'),
      },
      lastPlaces: places.read<int>('lasts'),
      losses: places.read<int>('losses'),
      withdrawals: places.read<int>('withdrawals'),
      averageRank: places.read<double?>('average_rank'),
      totalPoints: points.read<int>('total'),
      lastMatch: last == null
          ? null
          : LastMatchSummary(
              tournamentName: last.read<String>('tournament'),
              rank: last.read<int?>('rank'),
              playersCount: last.read<int>('players'),
              points: last.read<int>('points'),
            ),
      opponents: [
        for (final row in rivalRows)
          HeadToHeadRecord(
            opponentId: row.read<String>('opponent'),
            matches: row.read<int>('matches'),
            ahead: row.read<int>('ahead'),
            behind: row.read<int>('behind'),
          ),
      ],
    );
  }
}
