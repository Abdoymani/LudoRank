import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_actions_repository_impl.dart';

/// How match_actions rows are written in an export: one item per match,
/// each action a short list. As ordinary rows (every column name and the
/// match id repeated) they would be most of the file.
///
/// `{"matchId": "m1", "actions": [[1, "roll", 1, 6, null, false, 0], ...]}`
/// in the order seq, kind, seat, dice, move, automatic, playSeconds.
abstract final class MatchActionsJson {
  /// [rows] must be ordered by match.
  static List<Map<String, Object?>> encode(List<MatchActionData> rows) {
    final matches = <Map<String, Object?>>[];
    String? matchId;
    var actions = <List<Object?>>[];
    for (final row in rows) {
      if (row.matchId != matchId) {
        matchId = row.matchId;
        actions = [];
        matches.add({'matchId': matchId, 'actions': actions});
      }
      actions.add([
        row.seq,
        row.kind,
        row.seat,
        row.dice,
        row.move,
        row.automatic,
        row.playSeconds,
      ]);
    }
    return matches;
  }

  /// How many actions [matches] hold together (what the export counts).
  static int count(List<Object?> matches) {
    var total = 0;
    for (final match in matches) {
      if (match case {'actions': final List<Object?> actions}) {
        total += actions.length;
      }
    }
    return total;
  }

  /// The rows of one item. Throws [FormatException] or [TypeError] when
  /// it is not shaped as [encode] writes it, an action is missing, or one
  /// makes no sense (an unknown kind, a die of 7...). Whether the actions
  /// can be played on the board is not checked: only a replay needs that,
  /// and it must never stop someone's data from coming back.
  static List<MatchActionData> decode(Map<String, dynamic> match) {
    final rows = _rowsOf(match).toList(growable: false);
    MatchActionsRepositoryImpl.actionsOf(rows);
    return rows;
  }

  static Iterable<MatchActionData> _rowsOf(Map<String, dynamic> match) sync* {
    final matchId = match['matchId'] as String;
    final actions = match['actions'] as List;
    for (final action in actions) {
      if (action case [
        final int seq,
        final String kind,
        final int? seat,
        final int? dice,
        final String? move,
        final bool automatic,
        final int playSeconds,
      ]) {
        yield MatchActionData(
          matchId: matchId,
          seq: seq,
          kind: kind,
          seat: seat,
          dice: dice,
          move: move,
          automatic: automatic,
          playSeconds: playSeconds,
        );
      } else {
        throw FormatException('matchActions of $matchId', action);
      }
    }
  }
}
