import 'package:drift/drift.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/players/data/data_sources/local/bot_player_sql.dart';
import 'package:ludo_rank/core/database/tables/players_table.dart';
import 'package:ludo_rank/features/players/data/data_sources/local/bot_filters.dart';
import 'package:ludo_rank/features/players/domain/services/player_name_normalizer.dart';

part 'player_dao.g.dart';

@DriftAccessor(tables: [Players])
class PlayerDao extends DatabaseAccessor<AppDatabase> with _$PlayerDaoMixin {
  PlayerDao(super.db);

  /// Every person (the computer players are left out).
  Future<List<Player>> getAllPlayers() {
    return (select(players)..where((p) => p.id.isNotBot)).get();
  }

  /// Per person, over finished matches: their record (matches and wins,
  /// without matches against the computer), their total points (like the
  /// standings: computer matches count, the final does not; the same
  /// number as the stats sheet's total) and how many finished matches
  /// they played at all.
  Future<Map<String, ({int matches, int wins, int points, int played})>>
  getPlayerStats() async {
    final rows = await customSelect(
      'SELECT mp.player_id AS player_id, '
      'SUM(CASE WHEN ${BotPlayerSql.noBotInMatch} THEN 1 ELSE 0 END) '
      'AS matches, '
      'SUM(CASE WHEN ${BotPlayerSql.noBotInMatch} AND mp.rank = 1 '
      'THEN 1 ELSE 0 END) AS wins, '
      'SUM(CASE WHEN m.is_final = 0 THEN mp.points ELSE 0 END) AS points, '
      'COUNT(*) AS played '
      'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
      'WHERE m.status = ? '
      "AND mp.player_id NOT LIKE '${BotPlayers.idPrefix}%' "
      'GROUP BY mp.player_id',
      variables: [Variable.withString(MatchStatus.finished.dbValue)],
      readsFrom: {db.matchPlayers, db.matches},
    ).get();
    return {
      for (final row in rows)
        row.read<String>('player_id'): (
          matches: row.read<int>('matches'),
          wins: row.read<int>('wins'),
          points: row.read<int>('points'),
          played: row.read<int>('played'),
        ),
    };
  }

  Future<Player?> getPlayerById(String id) {
    return (select(
      players,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<void> insertPlayer(PlayersCompanion player) {
    return into(players).insert(player);
  }

  /// Whether another player already has this name once both are
  /// normalised (case, hamza, tashkeel, spacing). [exceptId] skips the
  /// player being renamed.
  Future<bool> playerNameExists(String name, {String? exceptId}) async {
    final normalized = normalizePlayerName(name);
    final query = select(players)
      ..where((tbl) {
        final sameName =
            tbl.normalizedName.equals(normalized) |
            tbl.name.equals(name.trim());
        return exceptId == null
            ? sameName
            : sameName & tbl.id.isNotValue(exceptId);
      })
      ..limit(1);

    return await query.getSingleOrNull() != null;
  }

  Future<bool> updatePlayer(PlayersCompanion player) {
    return update(players).replace(player);
  }

  //
  Future<int> getPlayersCount() async {
    final query = selectOnly(players)
      ..addColumns([players.id.count()])
      ..where(players.id.isNotBot);

    final result = await query.getSingle();

    return result.read(players.id.count()) ?? 0;
  }
}
