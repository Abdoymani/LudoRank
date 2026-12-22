import 'package:drift/drift.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state_json_codec.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_recording.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_actions_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_recorder.dart';

class MatchActionsRepositoryImpl implements MatchActionsRepository {
  final AppDatabase _db;

  MatchActionsRepositoryImpl(this._db);

  @override
  Future<void> start(String matchId, LudoGameState initialState) {
    return _writeStart(
      matchId,
      MatchesCompanion(
        initialStateJson: Value(LudoGameStateJsonCodec.encode(initialState)),
        engineVersion: const Value(LudoGameEngine.engineVersion),
      ),
    );
  }

  Future<void> _writeStart(String matchId, MatchesCompanion values) {
    return (_db.update(
      _db.matches,
    )..where((m) => m.id.equals(matchId))).write(values);
  }

  @override
  Future<void> append(String matchId, UnsavedActions actions) {
    var seq = actions.firstSeq;
    return _db.batch((batch) {
      // Replace, not insert: a save can be reported as failed after it was
      // written, and its retry holds the same actions.
      batch.insertAll(_db.matchActions, [
        for (final action in actions.actions)
          MatchActionsCompanion.insert(
            matchId: matchId,
            seq: seq++,
            kind: action.kind.dbValue,
            seat: Value(action.seat),
            dice: Value(action.dice),
            move: Value(action.move?.encode()),
            automatic: Value(action.automatic),
            playSeconds: Value(action.playSeconds),
          ),
      ], mode: InsertMode.insertOrReplace);
    });
  }

  @override
  Future<MatchRecording?> load(String matchId) async {
    final match = await (_db.select(
      _db.matches,
    )..where((m) => m.id.equals(matchId))).getSingleOrNull();
    final initialStateJson = match?.initialStateJson;
    final engineVersion = match?.engineVersion;
    if (initialStateJson == null || engineVersion == null) return null;

    final rows =
        await (_db.select(_db.matchActions)
              ..where((a) => a.matchId.equals(matchId))
              ..orderBy([(a) => OrderingTerm.asc(a.seq)]))
            .get();
    return MatchRecording(
      initialState: LudoGameStateJsonCodec.decode(initialStateJson),
      engineVersion: engineVersion,
      actions: actionsOf(rows),
    );
  }

  /// The actions of one match from its [rows], ordered by seq. Throws
  /// [FormatException] when a row is missing or makes no sense.
  static List<RecordedAction> actionsOf(List<MatchActionData> rows) {
    return [
      for (final (index, row) in rows.indexed)
        if (row.seq == index + 1)
          RecordedAction(
            kind: RecordedActionKind.fromDb(row.kind),
            seat: row.seat,
            dice: row.dice,
            move: switch (row.move) {
              final move? => RecordedMove.decode(move),
              null => null,
            },
            automatic: row.automatic,
            playSeconds: row.playSeconds,
          )
        else
          throw FormatException('action ${index + 1} is missing', row),
    ];
  }

  @override
  Future<void> clear(String matchId) async {
    await _writeStart(
      matchId,
      const MatchesCompanion(
        initialStateJson: Value(null),
        engineVersion: Value(null),
      ),
    );
    await (_db.delete(
      _db.matchActions,
    )..where((a) => a.matchId.equals(matchId))).go();
  }
}
