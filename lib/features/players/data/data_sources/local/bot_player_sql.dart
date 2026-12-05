import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

/// SQL conditions about computer players, for queries where `m` is the
/// matches table. Matches against the computer count only for tournament
/// points, never for a player's own record (matches, wins, win rate,
/// head-to-head, streaks, honours).
class BotPlayerSql {
  const BotPlayerSql._();

  /// The match has no computer player.
  static const String noBotInMatch =
      'NOT EXISTS (SELECT 1 FROM match_players bp '
      "WHERE bp.match_id = m.id AND bp.player_id LIKE '${BotPlayers.idPrefix}%')";

  /// A match that counts for a player's own record: finished, with no
  /// computer player.
  static final String recordMatch =
      "m.status = '${MatchStatus.finished.dbValue}' AND $noBotInMatch";
}
