import 'package:drift/drift.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';

/// Wins over matches in one game mode.
class ModeRecord {
  final GameMode mode;
  final int matches;
  final int wins;

  const ModeRecord({
    required this.mode,
    required this.matches,
    required this.wins,
  });

  /// Whole percent, 0 when no matches.
  int get winRate => matches == 0 ? 0 : (wins * 100 / matches).round();
}

/// How a player did against one opponent in the matches they played
/// together: who finished higher.
class HeadToHeadRecord {
  final String opponentId;
  final int matches;
  final int ahead;
  final int behind;

  const HeadToHeadRecord({
    required this.opponentId,
    required this.matches,
    required this.ahead,
    required this.behind,
  });
}

/// A tournament a player has finished matches in.
class PlayedTournament {
  final String id;
  final String name;

  const PlayedTournament({required this.id, required this.name});
}

/// A player's deeper numbers over every finished match (or one
/// tournament's, see [PlayerInsightsService.load]).
class PlayerInsights {
  final int matches;
  final int wins;

  /// Finished matches that kept counts (played after the match log was
  /// added). The counts below cover only these.
  final int matchesWithCounts;
  final int captures;
  final int timesCaptured;
  final int sixes;
  final int rolls;

  final List<ModeRecord> modes;
  final List<HeadToHeadRecord> opponents;

  /// Names of the tournaments this player won, newest first.
  final List<String> titles;

  final WinStreak streak;

  /// Every tournament the player has finished matches in (for the filter;
  /// always all of them, even when the numbers cover one).
  final List<PlayedTournament> tournaments;

  const PlayerInsights({
    required this.matches,
    required this.wins,
    required this.matchesWithCounts,
    required this.captures,
    required this.timesCaptured,
    required this.sixes,
    required this.rolls,
    required this.modes,
    required this.opponents,
    this.titles = const [],
    this.streak = const WinStreak(current: 0, best: 0),
    this.tournaments = const [],
  });

  /// The opponent who finished above this player most often: at least
  /// [nemesisMinMatches] matches together and more often above than below.
  HeadToHeadRecord? get nemesis {
    HeadToHeadRecord? worst;
    for (final rival in opponents) {
      if (BotPlayers.isBot(rival.opponentId) ||
          rival.matches < nemesisMinMatches ||
          rival.behind <= rival.ahead) {
        continue;
      }
      if (worst == null) {
        worst = rival;
        continue;
      }
      final margin = rival.behind - rival.ahead;
      final worstMargin = worst.behind - worst.ahead;
      if (margin > worstMargin ||
          (margin == worstMargin && rival.behind > worst.behind)) {
        worst = rival;
      }
    }
    return worst;
  }

  static const int nemesisMinMatches = 2;

  int get winRate => matches == 0 ? 0 : (wins * 100 / matches).round();
}

/// Reads [PlayerInsights] straight from the database (finished matches
/// only; cancelled and open matches never count).
class PlayerInsightsService {
  final AppDatabase _db;
  final HonoursService _honours;

  PlayerInsightsService(this._db, {HonoursService? honours})
    : _honours = honours ?? HonoursService(_db);

  /// All finished matches, or only [tournamentId]'s.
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
          "WHERE mp.player_id = ? AND m.status = 'finished' "
          'AND ${BotPlayers.noBotInMatchSql} '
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
          "WHERE s.player_id = ? AND m.status = 'finished' "
          'AND ${BotPlayers.noBotInMatchSql} '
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
          "WHERE mp.player_id = ? AND m.status = 'finished' "
          'AND ${BotPlayers.noBotInMatchSql} '
          '$inTournament'
          'GROUP BY op.player_id ORDER BY matches DESC',
          variables: vars(),
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();

    final played = await _db
        .customSelect(
          'SELECT t.id AS id, t.name AS name, MAX(m.updated_at) AS last '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'JOIN tournaments t ON t.id = m.tournament_id '
          "WHERE mp.player_id = ? AND m.status = 'finished' "
          'AND ${BotPlayers.noBotInMatchSql} '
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
