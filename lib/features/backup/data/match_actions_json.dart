import 'package:ludo_rank/core/database/database.dart';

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
  /// it is not shaped as [encode] writes it.
  ///
  /// Whether an action makes sense is checked when the recording is read
  /// (MatchActionsRepository.load), as for a .db backup: one bad recording
  /// must not stop all the other data from coming back.
  static Iterable<MatchActionData> decode(Map<String, dynamic> match) sync* {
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
