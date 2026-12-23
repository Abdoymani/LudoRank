import 'package:drift/drift.dart';
import 'package:ludo_rank/core/database/tables/recorded_int.dart';

import 'tournaments_table.dart';

@DataClassName('MatchData')
@TableIndex(name: 'idx_matches_tournament', columns: {#tournamentId})
@TableIndex(
  name: 'ux_matches_tournament_number',
  columns: {#tournamentId, #matchNumber},
  unique: true,
)
class Matches extends Table {
  /// Match ID (UUID)
  TextColumn get id => text()();

  /// Tournament ID
  TextColumn get tournamentId => text().references(Tournaments, #id)();

  /// رقم المباراة داخل البطولة (1, 2, 3, ...).
  /// يتم تعيينه تلقائيًا عند الإنشاء.
  IntColumn get matchNumber => integer()();

  /// pending
  /// playing
  /// finished
  /// cancelled
  TextColumn get status => text()();

  /// Created At
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Updated At
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  /// Number of players
  IntColumn get playersCount => integer().withDefault(const Constant(0))();

  /// Serialized LudoGameState JSON.
  ///
  /// Null for matches that do not have a saved game state yet.
  TextColumn get gameStateJson => text().nullable()();

  /// GameMode id this match is played in. Added in schema 7; older
  /// matches are Fast. Declared last (ALTER TABLE ADD COLUMN appends).
  TextColumn get gameMode => text().withDefault(const Constant('fast'))();

  /// Optional length limit (schema 9): full rounds, or minutes of play.
  /// Null = no limit.
  IntColumn get limitRounds => integer().nullable()();

  IntColumn get limitMinutes => integer().nullable()();

  /// The match log, written when the match finishes (schema 9): rounds,
  /// turns, play time, whether the limit ended it, and its notable
  /// moments. Null for matches finished before.
  TextColumn get summaryJson => text().nullable()();

  /// The seat that plays first (schema 10). Older matches all started
  /// with seat 1, which is the default.
  IntColumn get startingSeat => integer().withDefault(const Constant(1))();

  /// The tournament's final, played by its top players at the end. Its
  /// points do not count in the standings; its winner is the champion.
  BoolColumn get isFinal => boolean().withDefault(const Constant(false))();

  /// The board colour of each seat in seat order, by LudoPlayerColor name
  /// ("yellow,red"), schema 13. Null = the default colours (2 players:
  /// green and blue; 3 or 4: green, yellow, blue, red). See SeatColors.
  TextColumn get seatColors => text().nullable()();

  /// The board before the first roll, as LudoGameState JSON, and the
  /// LudoGameEngine.engineVersion it was played with (schema 14). With
  /// match_actions they replay the match. Null = it was not recorded.
  TextColumn get initialStateJson => text().nullable()();

  IntColumn get engineVersion => customType(const RecordedInt()).nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
