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

  /// يحذف المباراة ولاعبيها معًا (المفاتيح الأجنبية مفعلة).
  ///
  /// A finished match is part of the standings and is never deleted on
  /// its own (deleting the whole tournament still removes it). This also
  /// keeps match numbers unique: max + 1 can only reuse the number of a
  /// deleted match that never counted.
  Future<int> deleteMatch(String id) {
    return transaction(() async {
      final match = await getMatchById(id);
      if (match != null && match.status == MatchStatus.finished.dbValue) {
        throw StateError('لا يمكن حذف مباراة منتهية.');
      }

      await customStatement(
        'DELETE FROM match_player_stats WHERE match_id = ?',
        [id],
      );
      await customStatement('DELETE FROM match_players WHERE match_id = ?', [
        id,
      ]);
      return (delete(matches)..where((tbl) => tbl.id.equals(id))).go();
    });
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

  /// حفظ JSON الخاص بحالة اللعبة دون تعديل بيانات المباراة الأخرى.
  ///
  /// يرجع عدد الصفوف التي تم تحديثها:
  /// 1 إذا كانت المباراة موجودة، و0 إذا لم تكن موجودة.
  Future<int> saveGameStateJson({
    required String matchId,
    required String gameStateJson,
  }) {
    return (update(matches)..where((tbl) => tbl.id.equals(matchId))).write(
      MatchesCompanion(gameStateJson: Value(gameStateJson)),
    );
  }

  /// قراءة JSON الخاص بحالة اللعبة.
  ///
  /// يرجع null إذا لم توجد حالة محفوظة أو لم توجد المباراة.
  Future<String?> getGameStateJson(String matchId) async {
    final match = await getMatchById(matchId);
    return match?.gameStateJson;
  }

  /// مسح الحالة المحفوظة فقط، مع الاحتفاظ بسجل المباراة.
  ///
  /// يرجع عدد الصفوف التي تم تحديثها.
  Future<int> clearGameStateJson(String matchId) {
    return (update(matches)..where((tbl) => tbl.id.equals(matchId))).write(
      const MatchesCompanion(gameStateJson: Value(null)),
    );
  }
}
