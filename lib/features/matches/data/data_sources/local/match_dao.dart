import 'package:drift/drift.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/core/database/database.dart' as db;
import 'package:ludo_rank/core/database/tables/matches_table.dart';
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';

part 'match_dao.g.dart';

@DriftAccessor(tables: [Matches])
class MatchDao extends DatabaseAccessor<AppDatabase> with _$MatchDaoMixin {
  MatchDao(super.db);

  Future<MatchData?> getMatchById(String id) {
    return (select(
      matches,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  /// يضيف المباراة. إذا لم يُحدد رقم للمباراة (أو كان 0)،
  /// يتم إعطاؤها الرقم التالى داخل البطولة.
  Future<void> insertMatch(MatchesCompanion match) {
    return transaction(() async {
      var companion = match;

      final number = match.matchNumber;
      if (!number.present || number.value <= 0) {
        companion = match.copyWith(
          matchNumber: Value(await nextMatchNumber(match.tournamentId.value)),
        );
      }

      await into(matches).insert(companion);
    });
  }

  /// الرقم التالى للمباراة داخل البطولة (يبدأ من 1).
  Future<int> nextMatchNumber(String tournamentId) async {
    final maxNumber = matches.matchNumber.max();
    final query = selectOnly(matches)
      ..addColumns([maxNumber])
      ..where(matches.tournamentId.equals(tournamentId));

    final row = await query.getSingle();
    return (row.read(maxNumber) ?? 0) + 1;
  }

  Future<bool> updateMatch(MatchesCompanion match) async {
    if (!match.id.present) {
      throw ArgumentError('Match ID is required to update a match.');
    }

    final updatedRows = await (update(
      matches,
    )..where((tbl) => tbl.id.equals(match.id.value))).write(match);

    return updatedRows > 0;
  }

  Future<List<db.MatchData>> getTournamentMatches(String tournamentId) {
    return (select(matches)
          ..where((tbl) => tbl.tournamentId.equals(tournamentId))
          ..orderBy([(tbl) => OrderingTerm.asc(tbl.matchNumber)]))
        .get();
  }

  /// For each cancelled match of [tournamentId]: its player count, how
  /// many players it still has, and its highest seat. Matches stored before
  /// 2026-12-06 had their count lowered when a player was deleted; the
  /// highest seat still shows how many there were (seats are 1..N), unless
  /// the deleted player sat last.
  Future<List<({String id, int original, int present})>> cancelledRosters(
    String tournamentId,
  ) async {
    final rows = await customSelect(
      'SELECT m.id AS id, m.players_count AS n, '
      'COUNT(mp.id) AS present, COALESCE(MAX(mp.seat), 0) AS max_seat '
      'FROM matches m LEFT JOIN match_players mp ON mp.match_id = m.id '
      'WHERE m.tournament_id = ? AND m.status = ? '
      'GROUP BY m.id',
      variables: [
        Variable.withString(tournamentId),
        Variable.withString(MatchStatus.cancelled.dbValue),
      ],
      readsFrom: {matches, attachedDatabase.matchPlayers},
    ).get();
    return [
      for (final row in rows)
        (
          id: row.read<String>('id'),
          original: row.read<int>('n') > row.read<int>('max_seat')
              ? row.read<int>('n')
              : row.read<int>('max_seat'),
          present: row.read<int>('present'),
        ),
    ];
  }

  Future<List<db.MatchData>> getAllMatches() {
    return select(matches).get();
  }

  /// حفظ JSON الخاص بحالة اللعبة دون تعديل بيانات المباراة الأخرى
  /// (غير `updated_at`: آخر لعب في المباراة).
  ///
  /// Only while the match is open (pending or playing): a save that arrives
  /// late never puts a board back on a cancelled or finished match.
  ///
  /// يرجع عدد الصفوف التي تم تحديثها:
  /// 1 إذا كانت المباراة مفتوحة، و0 إذا لم تكن موجودة أو انتهت أو اتلغت.
  Future<int> saveGameStateJson({
    required String matchId,
    required String gameStateJson,
  }) {
    return (update(matches)..where(
          (tbl) =>
              tbl.id.equals(matchId) &
              tbl.status.isIn([
                MatchStatus.pending.dbValue,
                MatchStatus.playing.dbValue,
              ]),
        ))
        .write(
          MatchesCompanion(
            gameStateJson: Value(gameStateJson),
            updatedAt: Value(DateTime.now()),
          ),
        );
  }

  /// قراءة JSON الخاص بحالة اللعبة.
  ///
  /// يرجع null إذا لم توجد حالة محفوظة أو لم توجد المباراة.
  Future<String?> getGameStateJson(String matchId) async {
    final match = await getMatchById(matchId);
    return match?.gameStateJson;
  }

  /// مسح الحالة المحفوظة فقط (و`updated_at`)، مع الاحتفاظ بسجل المباراة.
  ///
  /// يرجع عدد الصفوف التي تم تحديثها.
  Future<int> clearGameStateJson(String matchId) {
    return (update(matches)..where((tbl) => tbl.id.equals(matchId))).write(
      MatchesCompanion(
        gameStateJson: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}
