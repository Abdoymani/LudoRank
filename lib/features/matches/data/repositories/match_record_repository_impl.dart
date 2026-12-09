import 'package:drift/drift.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_record_repository.dart';

class MatchRecordRepositoryImpl implements MatchRecordRepository {
  final AppDatabase _db;

  MatchRecordRepositoryImpl(this._db);

  @override
  Future<void> saveRecord({
    required String matchId,
    required LudoGameState state,
  }) async {
    final record = state.record;

    await (_db.update(_db.matches)..where((m) => m.id.equals(matchId))).write(
      MatchesCompanion(
        summaryJson: Value(
          MatchSummary.encode(
            record: record,
            limit: state.limit,
            endedByLimit: state.endedByLimit,
            rules: state.rules,
          ),
        ),
      ),
    );

    for (final player in state.players) {
      final tally = record.tallyOf(player.playerId);
      await _db
          .into(_db.matchPlayerStats)
          .insertOnConflictUpdate(
            MatchPlayerStatsCompanion.insert(
              matchId: matchId,
              playerId: player.playerId,
              captures: Value(tally.captures),
              timesCaptured: Value(tally.timesCaptured),
              sixes: Value(tally.sixes),
              rolls: Value(tally.rolls),
              tokensHome: Value(tally.tokensHome),
            ),
          );
    }
  }

  @override
  Future<MatchSummary?> getSummary(String matchId) async {
    final match = await (_db.select(
      _db.matches,
    )..where((m) => m.id.equals(matchId))).getSingleOrNull();
    final json = match?.summaryJson;
    if (json == null) return null;

    final rows = await (_db.select(
      _db.matchPlayerStats,
    )..where((s) => s.matchId.equals(matchId))).get();

    return MatchSummary.decode(
      json,
      tallies: {
        for (final row in rows)
          row.playerId: PlayerTally(
            captures: row.captures,
            timesCaptured: row.timesCaptured,
            sixes: row.sixes,
            rolls: row.rolls,
            tokensHome: row.tokensHome,
          ),
      },
    );
  }
}
