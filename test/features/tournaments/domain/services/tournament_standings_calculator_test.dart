import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';

void main() {
  const calculator = TournamentStandingsCalculator();

  final now = DateTime(2026, 1, 1);

  Match makeMatch(String id, MatchStatus status) {
    return Match(
      id: id,
      tournamentId: 'tournament-1',
      playersCount: 2,
      status: status,
      createdAt: now,
      updatedAt: now,
    );
  }

  MatchPlayer makeResult({
    required String id,
    required String matchId,
    required String playerId,
    required int points,
    int? rank,
  }) {
    return MatchPlayer(
      id: id,
      matchId: matchId,
      playerId: playerId,
      seat: 1,
      points: points,
      rank: rank,
      finished: true,
    );
  }

  group('TournamentStandingsCalculator', () {
    test('keeps participants who have not played with zero points', () {
      final standings = calculator.calculate(
        participantIds: ['p1', 'p2', 'p3'],
        matches: [makeMatch('m1', MatchStatus.finished)],
        matchPlayers: [
          makeResult(
            id: 'r1',
            matchId: 'm1',
            playerId: 'p1',
            points: 2,
            rank: 1,
          ),
          makeResult(
            id: 'r2',
            matchId: 'm1',
            playerId: 'p2',
            points: 1,
            rank: 2,
          ),
        ],
      );

      expect(standings.map((s) => s.playerId).toList(), ['p1', 'p2', 'p3']);
      expect(standings[2].points, 0);
      expect(standings[2].matchesPlayed, 0);
      expect(standings[2].wins, 0);
      expect(standings[2].bestRank, isNull);
    });

    test('ignores results from unfinished matches', () {
      final standings = calculator.calculate(
        participantIds: ['p1', 'p2'],
        matches: [
          makeMatch('m1', MatchStatus.finished),
          makeMatch('m2', MatchStatus.playing),
        ],
        matchPlayers: [
          makeResult(
            id: 'r1',
            matchId: 'm1',
            playerId: 'p1',
            points: 2,
            rank: 1,
          ),
          makeResult(
            id: 'r2',
            matchId: 'm2',
            playerId: 'p1',
            points: 100,
            rank: 2,
          ),
        ],
      );

      expect(standings.firstWhere((s) => s.playerId == 'p1').points, 2);
      expect(standings.firstWhere((s) => s.playerId == 'p1').matchesPlayed, 1);
    });

    test('calculates wins, matches played, and best rank', () {
      final standings = calculator.calculate(
        participantIds: ['p1', 'p2'],
        matches: [
          makeMatch('m1', MatchStatus.finished),
          makeMatch('m2', MatchStatus.finished),
        ],
        matchPlayers: [
          makeResult(
            id: 'r1',
            matchId: 'm1',
            playerId: 'p1',
            points: 2,
            rank: 1,
          ),
          makeResult(
            id: 'r2',
            matchId: 'm1',
            playerId: 'p2',
            points: 1,
            rank: 2,
          ),
          makeResult(
            id: 'r3',
            matchId: 'm2',
            playerId: 'p1',
            points: 1,
            rank: 2,
          ),
          makeResult(
            id: 'r4',
            matchId: 'm2',
            playerId: 'p2',
            points: 2,
            rank: 1,
          ),
        ],
      );

      final p1 = standings.firstWhere((s) => s.playerId == 'p1');
      final p2 = standings.firstWhere((s) => s.playerId == 'p2');

      expect(p1.points, 3);
      expect(p1.matchesPlayed, 2);
      expect(p1.wins, 1);
      expect(p1.bestRank, 1);

      expect(p2.points, 3);
      expect(p2.matchesPlayed, 2);
      expect(p2.wins, 1);
      expect(p2.bestRank, 1);

      expect(p1.position, 1);
      expect(p2.position, 1);
    });

    test('equal points are separated by wins', () {
      final standings = calculator.calculate(
        participantIds: ['p1', 'p2', 'p3'],
        matches: [makeMatch('m1', MatchStatus.finished)],
        matchPlayers: [
          makeResult(
            id: 'r1',
            matchId: 'm1',
            playerId: 'p1',
            points: 3,
            rank: 1,
          ),
          makeResult(
            id: 'r2',
            matchId: 'm1',
            playerId: 'p2',
            points: 3,
            rank: 2,
          ),
          makeResult(
            id: 'r3',
            matchId: 'm1',
            playerId: 'p3',
            points: 1,
            rank: 3,
          ),
        ],
      );

      final positions = {
        for (final standing in standings) standing.playerId: standing.position,
      };

      expect(positions['p1'], 1);
      expect(positions['p2'], 2);
      expect(positions['p3'], 3);
      expect(standings.first.aheadBy, TieBreaker.wins);
      expect(standings[1].aheadBy, isNull);
    });

    test('equal points: wins, then best rank; level players share the '
        'position and are listed by name', () {
      // Every player ends on 4 points.
      final standings = calculator.calculate(
        participantIds: ['id-z', 'id-y', 'id-x', 'id-w', 'id-v'],
        playerNames: const {
          'id-z': 'Zeina',
          'id-y': 'yasser',
          'id-x': 'Adel',
          'id-w': 'Bassem',
          'id-v': 'Camilia',
        },
        matches: [
          for (var i = 1; i <= 6; i++) makeMatch('m$i', MatchStatus.finished),
        ],
        matchPlayers: [
          // Zeina: one win (4 = 4 points, rank 1).
          makeResult(
            id: 'a',
            matchId: 'm1',
            playerId: 'id-z',
            points: 4,
            rank: 1,
          ),
          // yasser: two wins (2 + 2).
          makeResult(
            id: 'b',
            matchId: 'm2',
            playerId: 'id-y',
            points: 2,
            rank: 1,
          ),
          makeResult(
            id: 'c',
            matchId: 'm3',
            playerId: 'id-y',
            points: 2,
            rank: 1,
          ),
          // Adel, Bassem: no win, best rank 2.
          makeResult(
            id: 'd',
            matchId: 'm4',
            playerId: 'id-x',
            points: 4,
            rank: 2,
          ),
          makeResult(
            id: 'e',
            matchId: 'm5',
            playerId: 'id-w',
            points: 4,
            rank: 2,
          ),
          // Camilia: no win, best rank 3.
          makeResult(
            id: 'f',
            matchId: 'm6',
            playerId: 'id-v',
            points: 4,
            rank: 3,
          ),
        ],
      );

      expect(standings.map((s) => s.playerId), [
        'id-y', // 2 wins
        'id-z', // 1 win
        'id-x', // best rank 2, "Adel"
        'id-w', // best rank 2, "Bassem"
        'id-v', // best rank 3
      ]);
      expect(standings.map((s) => s.position), [1, 2, 3, 3, 5]);
      expect(standings.map((s) => s.aheadBy), [
        TieBreaker.wins,
        TieBreaker.wins,
        null,
        TieBreaker.bestRank,
        null,
      ]);
      expect(standings.map((s) => s.tiedWithNext), [
        false,
        false,
        true,
        false,
        false,
      ]);
    });

    test('head-to-head separates players level on points, wins and best '
        'rank', () {
      // a and b: one win each and 3 points each. In m3, which both
      // played, b placed above a.
      final standings = calculator.calculate(
        participantIds: ['a', 'b', 'c'],
        playerNames: const {'a': 'Aaa', 'b': 'Bbb', 'c': 'Ccc'},
        matches: [
          for (var i = 1; i <= 3; i++) makeMatch('m$i', MatchStatus.finished),
        ],
        matchPlayers: [
          makeResult(id: '1', matchId: 'm1', playerId: 'a', points: 2, rank: 1),
          makeResult(id: '2', matchId: 'm1', playerId: 'c', points: 0, rank: 2),
          makeResult(id: '3', matchId: 'm2', playerId: 'b', points: 2, rank: 1),
          makeResult(id: '4', matchId: 'm2', playerId: 'c', points: 0, rank: 2),
          makeResult(id: '5', matchId: 'm3', playerId: 'c', points: 2, rank: 1),
          makeResult(id: '6', matchId: 'm3', playerId: 'b', points: 1, rank: 2),
          makeResult(id: '7', matchId: 'm3', playerId: 'a', points: 1, rank: 3),
        ],
      );

      expect(standings.map((s) => s.playerId), ['b', 'a', 'c']);
      expect(standings.map((s) => s.position), [1, 2, 3]);
      expect(standings.first.aheadBy, TieBreaker.headToHead);
    });

    // Decision 2026-12-10: with 3 or more level, head-to-head adds up how
    // often each one placed above the others in the group.
    test('3 level players are ordered by the group sum, not pair by pair', () {
      // d wins every match. Among a, b, c (0 points, 0 wins, best 2nd):
      // a beat b once and c once, so pair by pair a is above both.
      // b beat c five times, so in the group sum b (5) is above a (2).
      Match match3(String id) => Match(
        id: id,
        tournamentId: 'tournament-1',
        playersCount: 3,
        status: MatchStatus.finished,
        createdAt: now,
        updatedAt: now,
      );
      final results = <MatchPlayer>[];
      var n = 0;
      void play(String matchId, List<String> order) {
        for (var i = 0; i < order.length; i++) {
          results.add(
            makeResult(
              id: '${n++}',
              matchId: matchId,
              playerId: order[i],
              points: order[i] == 'd' ? 3 : 0,
              rank: i + 1,
            ),
          );
        }
      }

      play('m1', ['d', 'a', 'b']);
      play('m2', ['d', 'a', 'c']);
      for (var i = 3; i <= 7; i++) {
        play('m$i', ['d', 'b', 'c']);
      }
      play('m8', ['d', 'c']);

      final standings = calculator.calculate(
        participantIds: ['a', 'b', 'c', 'd'],
        playerNames: const {'a': 'Aaa', 'b': 'Bbb', 'c': 'Ccc', 'd': 'Ddd'},
        matches: [for (var i = 1; i <= 8; i++) match3('m$i')],
        matchPlayers: results,
      );

      expect(standings.map((s) => s.playerId), ['d', 'b', 'a', 'c']);
      expect(standings.map((s) => s.position), [1, 2, 3, 4]);
      expect(standings.skip(1).map((s) => (s.points, s.wins, s.bestRank)), [
        (0, 0, 2),
        (0, 0, 2),
        (0, 0, 2),
      ]);
      expect(standings[1].aheadBy, TieBreaker.headToHead);
      expect(standings[2].aheadBy, TieBreaker.headToHead);
    });

    test('players who never met stay level after head-to-head', () {
      final standings = calculator.calculate(
        participantIds: ['a', 'b'],
        playerNames: const {'a': 'Aaa', 'b': 'Bbb'},
        matches: [
          makeMatch('m1', MatchStatus.finished),
          makeMatch('m2', MatchStatus.finished),
        ],
        matchPlayers: [
          makeResult(id: '1', matchId: 'm1', playerId: 'b', points: 2, rank: 1),
          makeResult(id: '2', matchId: 'm2', playerId: 'a', points: 2, rank: 1),
        ],
      );

      expect(standings.map((s) => s.playerId), ['a', 'b']);
      expect(standings.map((s) => s.position), [1, 1]);
      expect(standings.first.tiedWithNext, isTrue);
    });

    test('a player without any rank comes after ranked players on equal '
        'points', () {
      final standings = calculator.calculate(
        participantIds: ['a', 'b'],
        playerNames: const {'a': 'Aaa', 'b': 'Bbb'},
        matches: [makeMatch('m1', MatchStatus.finished)],
        matchPlayers: [
          makeResult(id: 'r', matchId: 'm1', playerId: 'b', points: 0, rank: 2),
        ],
      );
      expect(standings.map((s) => s.playerId), ['b', 'a']);
    });

    test('does not count duplicate player entries twice', () {
      final standings = calculator.calculate(
        participantIds: ['p1'],
        matches: [makeMatch('m1', MatchStatus.finished)],
        matchPlayers: [
          makeResult(
            id: 'r1',
            matchId: 'm1',
            playerId: 'p1',
            points: 2,
            rank: 1,
          ),
          makeResult(
            id: 'r1-duplicate',
            matchId: 'm1',
            playerId: 'p1',
            points: 2,
            rank: 1,
          ),
        ],
      );

      expect(standings.single.points, 2);
      expect(standings.single.matchesPlayed, 1);
      expect(standings.single.wins, 1);
    });

    group('matches with a computer player', () {
      test('give points but no wins or best placement (probe P1)', () {
        // a: 2 points from beating the computer. b: 2 points from one
        // real match against c. Level on points; a's win does not count.
        final standings = calculator.calculate(
          participantIds: ['a', 'b', 'c'],
          playerNames: const {'a': 'Aaa', 'b': 'Bbb', 'c': 'Ccc'},
          matches: [
            makeMatch('m1', MatchStatus.finished),
            makeMatch('m2', MatchStatus.finished),
          ],
          matchPlayers: [
            makeResult(
              id: '1',
              matchId: 'm1',
              playerId: 'a',
              points: 2,
              rank: 1,
            ),
            makeResult(
              id: '2',
              matchId: 'm1',
              playerId: 'bot-1',
              points: 1,
              rank: 2,
            ),
            makeResult(
              id: '3',
              matchId: 'm2',
              playerId: 'c',
              points: 2,
              rank: 1,
            ),
            makeResult(
              id: '4',
              matchId: 'm2',
              playerId: 'b',
              points: 1,
              rank: 2,
            ),
          ],
        );

        final a = standings.firstWhere((s) => s.playerId == 'a');
        expect(a.points, 2);
        expect(a.matchesPlayed, 1);
        expect(a.wins, 0);
        expect(a.bestRank, isNull);
        // c (2 points, a real win) is above a (2 points, no counted win).
        expect(standings.map((s) => s.playerId), ['c', 'a', 'b']);
        expect(standings.first.aheadBy, TieBreaker.wins);
      });

      test('a player whose only matches are against the computer still '
          'ranks first on points', () {
        final standings = calculator.calculate(
          participantIds: ['a', 'b'],
          matches: [makeMatch('m1', MatchStatus.finished)],
          matchPlayers: [
            makeResult(
              id: '1',
              matchId: 'm1',
              playerId: 'a',
              points: 2,
              rank: 1,
            ),
            makeResult(
              id: '2',
              matchId: 'm1',
              playerId: 'bot-1',
              points: 1,
              rank: 2,
            ),
          ],
        );

        expect(standings.first.playerId, 'a');
        expect(standings.first.position, 1);
        expect(standings.first.matchesPlayed, 1);
        expect(standings.first.bestRank, isNull);
      });

      test('are left out of head-to-head between the people in them', () {
        // a and b: 4 points, one real win and best placement 1st each.
        // They met only in m3, which had the computer, where a placed
        // above b. That must not separate them.
        final standings = calculator.calculate(
          participantIds: ['a', 'b', 'c'],
          playerNames: const {'a': 'Aaa', 'b': 'Bbb', 'c': 'Ccc'},
          matches: [
            for (var i = 1; i <= 4; i++) makeMatch('m$i', MatchStatus.finished),
          ],
          matchPlayers: [
            makeResult(
              id: '1',
              matchId: 'm1',
              playerId: 'a',
              points: 2,
              rank: 1,
            ),
            makeResult(
              id: '2',
              matchId: 'm1',
              playerId: 'c',
              points: 0,
              rank: 2,
            ),
            makeResult(
              id: '3',
              matchId: 'm2',
              playerId: 'b',
              points: 2,
              rank: 1,
            ),
            makeResult(
              id: '4',
              matchId: 'm2',
              playerId: 'c',
              points: 0,
              rank: 2,
            ),
            makeResult(
              id: '5',
              matchId: 'm3',
              playerId: 'bot-1',
              points: 3,
              rank: 1,
            ),
            makeResult(
              id: '6',
              matchId: 'm3',
              playerId: 'a',
              points: 2,
              rank: 2,
            ),
            makeResult(
              id: '7',
              matchId: 'm3',
              playerId: 'b',
              points: 1,
              rank: 3,
            ),
            makeResult(
              id: '8',
              matchId: 'm4',
              playerId: 'c',
              points: 2,
              rank: 1,
            ),
            makeResult(
              id: '9',
              matchId: 'm4',
              playerId: 'b',
              points: 1,
              rank: 2,
            ),
          ],
        );

        expect(standings.map((s) => s.playerId), ['a', 'b', 'c']);
        expect(standings.map((s) => s.points), [4, 4, 2]);
        expect(standings.map((s) => s.position), [1, 1, 3]);
        expect(standings.first.tiedWithNext, isTrue);
        expect(standings.first.aheadBy, isNull);
      });
    });

    test('returns no standings when there are no participants', () {
      final standings = calculator.calculate(
        participantIds: [],
        matches: [],
        matchPlayers: [],
      );

      expect(standings, isEmpty);
    });
  });
}
