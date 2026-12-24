import 'package:drift/drift.dart';
import 'package:ludo_rank/core/database/tables/tournaments_table.dart';

/// The fixed pairs of a team tournament (schema 14). Who is in a pair is
/// tournament_players.team_id. Empty until team tournaments ship.
///
/// No declared index, for the reason given on MatchPlayerStats; a
/// tournament has a handful of teams.
@DataClassName('TournamentTeamData')
class TournamentTeams extends Table {
  TextColumn get id => text()();

  TextColumn get tournamentId => text().references(Tournaments, #id)();

  TextColumn get name => text()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
