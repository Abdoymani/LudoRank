import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';

/// The match log and per-player counts of finished matches.
abstract interface class MatchRecordRepository {
  /// Stores [state]'s record for a match that just finished. Runs inside
  /// the result transaction.
  Future<void> saveRecord({
    required String matchId,
    required LudoGameState state,
  });

  /// The stored log of a finished match, or null for matches finished
  /// before the log existed.
  Future<MatchSummary?> getSummary(String matchId);
}
