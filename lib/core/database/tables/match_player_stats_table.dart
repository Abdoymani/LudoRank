import 'package:drift/drift.dart';
import 'package:ludo_rank/core/database/tables/matches_table.dart';
import 'package:ludo_rank/core/database/tables/players_table.dart';

/// What each player did in a finished match (schema 9). Written with the
/// result, in the same transaction. Matches finished before schema 9 have
/// no rows here.
///
/// No declared index: the primary key covers lookups by match, and the
/// 5 -> 6 upgrade creates every declared index before this table exists.
@DataClassName('MatchPlayerStatsData')
class MatchPlayerStats extends Table {
  TextColumn get matchId => text().references(Matches, #id)();

  TextColumn get playerId => text().references(Players, #id)();

  IntColumn get captures => integer().withDefault(const Constant(0))();

  IntColumn get timesCaptured => integer().withDefault(const Constant(0))();

  IntColumn get sixes => integer().withDefault(const Constant(0))();

  IntColumn get rolls => integer().withDefault(const Constant(0))();

  IntColumn get tokensHome => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {matchId, playerId};
}
