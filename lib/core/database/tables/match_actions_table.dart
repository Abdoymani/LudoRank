import 'package:drift/drift.dart';
import 'package:ludo_rank/core/database/tables/matches_table.dart';
import 'package:ludo_rank/core/database/tables/recorded_int.dart';

/// Everything that happened in a match, in order, so it can be replayed
/// from matches.initial_state_json (schema 14): see MatchRecording. Matches
/// that started before recording never have rows here.
///
/// Rows are only ever added, one per action, so saving a roll never
/// rewrites the whole log. WITHOUT ROWID: the key is the storage order.
@DataClassName('MatchActionData')
class MatchActions extends Table {
  TextColumn get matchId => text().references(Matches, #id)();

  /// 1, 2, 3, ... within the match.
  IntColumn get seq => customType(const RecordedInt())();

  /// A RecordedActionKind.dbValue: roll, move, withdraw or limit_end.
  TextColumn get kind => text()();

  /// The seat that acted, not the player id. Null for limit_end: nobody
  /// did it.
  IntColumn get seat => customType(const RecordedInt()).nullable()();

  /// What the die showed (roll only).
  IntColumn get dice => customType(const RecordedInt()).nullable()();

  /// Which token moved and with which roll, as compact JSON (move only):
  /// see RecordedMove.encode.
  TextColumn get move => text().nullable()();

  /// Done by the computer or by auto-move, not by the player's tap.
  BoolColumn get automatic => boolean().withDefault(const Constant(false))();

  /// Seconds of play counted since the action before this one and before
  /// this one happened, for matches with a time limit.
  IntColumn get playSeconds =>
      customType(const RecordedInt()).withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {matchId, seq};

  @override
  bool get withoutRowId => true;
}
