import 'package:drift/drift.dart';

import 'package:ludo_rank/core/database/database.dart' hide MatchPlayer;
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart'
    show TournamentStatus;

/// A finished tournament and who won it.
class TournamentTitle {
  final String tournamentId;
  final String tournamentName;

  /// Usually one player; several only when they are level on everything.
  /// The final's winner when the tournament had one.
  final List<String> championIds;

  /// Set when the champion won the tournament's final.
  final String? finalWinnerId;

  const TournamentTitle({
    required this.tournamentId,
    required this.tournamentName,
    required this.championIds,
    this.finalWinnerId,
  });
}

/// One line on the honours board.
class HonourEntry {
  final String playerId;
  final String name;

  /// The number the line is ranked by (titles, percent, captures, wins in
  /// a row).
  final int value;

  /// More context, such as "8 من 12".
  final String? detail;

  const HonourEntry({
    required this.playerId,
    required this.name,
    required this.value,
    this.detail,
  });
}

/// The best players over every tournament.
class HonoursBoard {
  final List<HonourEntry> mostTitles;
  final List<HonourEntry> bestWinRate;
  final List<HonourEntry> mostCaptures;
  final List<HonourEntry> longestStreak;

  const HonoursBoard({
    required this.mostTitles,
    required this.bestWinRate,
    required this.mostCaptures,
    required this.longestStreak,
  });

  bool get isEmpty =>
      mostTitles.isEmpty &&
      bestWinRate.isEmpty &&
      mostCaptures.isEmpty &&
      longestStreak.isEmpty;
}

/// Current and longest run of wins, from first places in time order.
class WinStreak {
  final int current;
  final int best;

  const WinStreak({required this.current, required this.best});

  static WinStreak of(Iterable<bool> wonInOrder) {
    var current = 0;
    var best = 0;
    for (final won in wonInOrder) {
      current = won ? current + 1 : 0;
      if (current > best) best = current;
    }
    return WinStreak(current: current, best: best);
  }
}

/// Reads tournament winners and the all-time honours board from the
/// database. Only finished matches count; computer players never appear.
class HonoursService {
  final AppDatabase _db;
  final TournamentStandingsCalculator calculator;

  /// Win rate needs at least this many finished matches.
  static const int minMatchesForWinRate = 5;

  /// How many lines each list of the board keeps.
  static const int boardSize = 3;

  HonoursService(
    this._db, {
    this.calculator = const TournamentStandingsCalculator(),
  });

  /// Every finished tournament with its champion(s), newest first.
  ///
  /// The champion is the winner of the tournament's final when it had
  /// one, else the top of the standings (total points, then the
  /// tie-breakers), exactly what the tournament page shows.
  Future<List<TournamentTitle>> titles() async {
    final tournaments = await _db
        .customSelect(
          'SELECT id, name FROM tournaments '
          "WHERE status = '${TournamentStatus.finished.dbValue}' "
          'ORDER BY updated_at DESC',
          readsFrom: {_db.tournaments},
        )
        .get();
    if (tournaments.isEmpty) return const [];

    final members = await _db
        .customSelect(
          'SELECT tp.tournament_id AS t, tp.player_id AS p '
          'FROM tournament_players tp '
          "JOIN tournaments t ON t.id = tp.tournament_id "
          "WHERE t.status = '${TournamentStatus.finished.dbValue}'",
          readsFrom: {_db.tournamentPlayers, _db.tournaments},
        )
        .get();
    final membersOf = <String, List<String>>{};
    for (final row in members) {
      membersOf
          .putIfAbsent(row.read<String>('t'), () => [])
          .add(row.read<String>('p'));
    }

    final results = await _db
        .customSelect(
          'SELECT mp.id AS id, mp.match_id AS match_id, '
          'mp.player_id AS player_id, mp.seat AS seat, mp.rank AS rank, '
          'mp.points AS points, m.tournament_id AS t, '
          'm.is_final AS is_final '
          'FROM match_players mp '
          'JOIN matches m ON m.id = mp.match_id '
          'JOIN tournaments t ON t.id = m.tournament_id '
          "WHERE m.status = '${MatchStatus.finished.dbValue}' "
          "AND t.status = '${TournamentStatus.finished.dbValue}'",
          readsFrom: {_db.matchPlayers, _db.matches, _db.tournaments},
        )
        .get();
    final resultsOf = <String, List<MatchPlayer>>{};
    final finalWinner = <String, String>{};
    final matchesOf = <String, Map<String, Match>>{};
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    for (final row in results) {
      final tournamentId = row.read<String>('t');
      final matchId = row.read<String>('match_id');
      resultsOf
          .putIfAbsent(tournamentId, () => [])
          .add(
            MatchPlayer(
              id: row.read<String>('id'),
              matchId: matchId,
              playerId: row.read<String>('player_id'),
              seat: row.read<int>('seat'),
              rank: row.read<int?>('rank'),
              points: row.read<int>('points'),
              finished: true,
            ),
          );
      final isFinal = row.read<bool>('is_final');
      if (isFinal && row.read<int?>('rank') == 1) {
        finalWinner[tournamentId] = row.read<String>('player_id');
      }
      matchesOf.putIfAbsent(tournamentId, () => {})[matchId] = Match(
        isFinal: isFinal,
        id: matchId,
        tournamentId: tournamentId,
        playersCount: 0,
        status: MatchStatus.finished,
        createdAt: epoch,
        updatedAt: epoch,
      );
    }

    return [
      for (final row in tournaments)
        TournamentTitle(
          tournamentId: row.read<String>('id'),
          tournamentName: row.read<String>('name'),
          finalWinnerId: finalWinner[row.read<String>('id')],
          championIds: _champions(
            finalWinnerId: finalWinner[row.read<String>('id')],
            participants: membersOf[row.read<String>('id')] ?? const [],
            matches: matchesOf[row.read<String>('id')]?.values.toList() ?? [],
            results: resultsOf[row.read<String>('id')] ?? const [],
          ),
        ),
    ];
  }

  List<String> _champions({
    required String? finalWinnerId,
    required List<String> participants,
    required List<Match> matches,
    required List<MatchPlayer> results,
  }) {
    if (finalWinnerId == null && matches.isEmpty) return const [];
    return tournamentChampionIds(
      finished: true,
      finalWinnerId: finalWinnerId,
      standings: finalWinnerId != null
          ? const []
          : calculator.calculate(
              participantIds: participants,
              matches: matches,
              matchPlayers: results,
            ),
    );
  }

  /// Each player's results in time order: true for a first place.
  Future<Map<String, List<bool>>> _winsInOrder({String? tournamentId}) async {
    final rows = await _db
        .customSelect(
          'SELECT mp.player_id AS p, mp.rank AS rank '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'WHERE ${BotPlayers.recordMatchSql}'
          '${tournamentId == null ? '' : ' AND m.tournament_id = ?'} '
          'ORDER BY m.updated_at, m.created_at, m.match_number',
          variables: [if (tournamentId != null) Variable(tournamentId)],
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();
    final byPlayer = <String, List<bool>>{};
    for (final row in rows) {
      byPlayer
          .putIfAbsent(row.read<String>('p'), () => [])
          .add(row.read<int?>('rank') == 1);
    }
    return byPlayer;
  }

  /// [playerId]'s run of wins (all tournaments, or one).
  Future<WinStreak> streakOf(String playerId, {String? tournamentId}) async {
    final all = await _winsInOrder(tournamentId: tournamentId);
    return WinStreak.of(all[playerId] ?? const []);
  }

  Future<HonoursBoard> board() async {
    final names = <String, String>{
      for (final row
          in await _db
              .customSelect(
                'SELECT id, name FROM players',
                readsFrom: {_db.players},
              )
              .get())
        row.read<String>('id'): row.read<String>('name'),
    };
    bool counts(String id) => !BotPlayers.isBot(id) && names.containsKey(id);

    List<HonourEntry> top(
      Map<String, int> values, {
      String? Function(String id)? detail,
      Map<String, int>? tieBreak,
    }) {
      final ids =
          values.keys.where((id) => counts(id) && values[id]! > 0).toList()
            ..sort((a, b) {
              final byValue = values[b]!.compareTo(values[a]!);
              if (byValue != 0) return byValue;
              final byTie = (tieBreak?[b] ?? 0).compareTo(tieBreak?[a] ?? 0);
              if (byTie != 0) return byTie;
              return names[a]!.compareTo(names[b]!);
            });
      return [
        for (final id in ids.take(boardSize))
          HonourEntry(
            playerId: id,
            name: names[id]!,
            value: values[id]!,
            detail: detail?.call(id),
          ),
      ];
    }

    // Titles.
    final titleCount = <String, int>{};
    for (final title in await titles()) {
      for (final id in title.championIds) {
        titleCount[id] = (titleCount[id] ?? 0) + 1;
      }
    }

    // Win rate.
    final record = await _db
        .customSelect(
          'SELECT mp.player_id AS p, COUNT(*) AS n, '
          'SUM(CASE WHEN mp.rank = 1 THEN 1 ELSE 0 END) AS w '
          'FROM match_players mp JOIN matches m ON m.id = mp.match_id '
          'WHERE ${BotPlayers.recordMatchSql} '
          'GROUP BY mp.player_id',
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();
    final played = <String, int>{};
    final won = <String, int>{};
    for (final row in record) {
      played[row.read<String>('p')] = row.read<int>('n');
      won[row.read<String>('p')] = row.read<int>('w');
    }
    final rate = <String, int>{
      for (final id in played.keys)
        if (played[id]! >= minMatchesForWinRate)
          id: (won[id]! * 100 / played[id]!).round(),
    };

    // Captures (matches that kept counts).
    final captureRows = await _db
        .customSelect(
          'SELECT s.player_id AS p, SUM(s.captures) AS c '
          'FROM match_player_stats s JOIN matches m ON m.id = s.match_id '
          'WHERE ${BotPlayers.recordMatchSql} '
          'GROUP BY s.player_id',
          readsFrom: {_db.matchPlayerStats, _db.matches, _db.matchPlayers},
        )
        .get();
    final captures = <String, int>{
      for (final row in captureRows)
        row.read<String>('p'): row.read<int?>('c') ?? 0,
    };

    // Longest run of wins.
    final streaks = <String, int>{
      for (final entry in (await _winsInOrder()).entries)
        entry.key: WinStreak.of(entry.value).best,
    };

    return HonoursBoard(
      mostTitles: top(titleCount),
      bestWinRate: top(
        rate,
        detail: (id) => '${won[id]} من ${played[id]}',
        tieBreak: played,
      ),
      mostCaptures: top(captures),
      longestStreak: top(streaks),
    );
  }
}
