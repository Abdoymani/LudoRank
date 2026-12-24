import 'package:drift/drift.dart';
import 'package:ludo_rank/core/database/tables/matches_table.dart';
import 'package:ludo_rank/core/database/tables/players_table.dart';
import 'package:ludo_rank/core/database/tables/tournament_teams_table.dart';

@TableIndex(name: 'idx_match_players_match', columns: {#matchId})
@TableIndex(name: 'idx_match_players_player', columns: {#playerId})
/// One player per seat and each player once per match (schema 6).
@TableIndex(
  name: 'ux_match_players_match_seat',
  columns: {#matchId, #seat},
  unique: true,
)
@TableIndex(
  name: 'ux_match_players_match_player',
  columns: {#matchId, #playerId},
  unique: true,
)
class MatchPlayers extends Table {
  TextColumn get id => text()();

  TextColumn get matchId => text().references(Matches, #id)();

  TextColumn get playerId => text().references(Players, #id)();

  /// ترتيب اللاعب داخل المباراة
  IntColumn get seat => integer()();

  /// ترتيبه بعد انتهاء المباراة
  IntColumn get rank => integer().nullable()();

  /// النقاط التى حصل عليها
  IntColumn get points => integer().withDefault(const Constant(0))();

  /// هل اللاعب أنهى المباراة؟
  BoolColumn get finished => boolean().withDefault(const Constant(false))();

  /// The player left this match before it ended (schema 12): last place
  /// with that place's normal points. Only this match; they stay in the
  /// tournament.
  BoolColumn get withdrawn => boolean().withDefault(const Constant(false))();

  /// The pair this seat played for (schema 14). Kept per match because a
  /// computer partner is not in tournament_players. Null = no teams.
  TextColumn get teamId => text().nullable().references(TournamentTeams, #id)();

  @override
  Set<Column> get primaryKey => {id};
}
