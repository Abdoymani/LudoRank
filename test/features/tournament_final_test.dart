import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/Use-cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/players/data/bot_player_store.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';
import 'package:ludo_rank/features/tournaments/presentation/pages/tournament_details_page.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/share_results.dart';

import '../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  late String ali, mona, sara, karim, t;

  /// علي leads (two wins), then منى, سارة, كريم.
  Future<void> seed({
    TournamentStatus status = TournamentStatus.running,
  }) async {
    ali = await app.addPlayer('علي');
    mona = await app.addPlayer('منى');
    sara = await app.addPlayer('سارة');
    karim = await app.addPlayer('كريم');
    t = await app.addTournament(
      'كأس الشتاء',
      status: status,
      createdAt: DateTime(2026),
      playerIds: [ali, mona, sara, karim],
    );
    await app.addMatch(
      t,
      playerIds: [ali, mona, sara, karim],
      status: MatchStatus.finished,
    );
    await app.addMatch(
      t,
      playerIds: [ali, mona, sara, karim],
      status: MatchStatus.finished,
    );
  }

  Future<void> createMatch({
    required List<String> players,
    bool isFinal = false,
  }) {
    final now = DateTime(2026, 2);
    final id = 'new-${players.join()}-$isFinal-${now.microsecond}';
    return sl<CreateMatch>()(
      match: Match(
        id: id,
        tournamentId: t,
        playersCount: players.length,
        status: MatchStatus.pending,
        createdAt: now,
        updatedAt: now,
        isFinal: isFinal,
      ),
      players: [
        for (var i = 0; i < players.length; i++)
          MatchPlayer(
            id: '$id-$i',
            matchId: id,
            playerId: players[i],
            seat: i + 1,
            points: 0,
            finished: false,
          ),
      ],
    );
  }

  test('the final winner is the champion; its points do not count', () async {
    await seed(status: TournamentStatus.finished);
    // منى wins the final against علي.
    await app.addMatch(
      t,
      playerIds: [mona, ali],
      status: MatchStatus.finished,
      isFinal: true,
    );

    final titles = await sl<HonoursService>().titles();
    expect(titles.single.championIds, [mona]);
    expect(titles.single.finalWinnerId, mona);
  });

  test('the standings leave the final out', () {
    final now = DateTime(2026);
    Match match(String id, {bool isFinal = false}) => Match(
      id: id,
      tournamentId: 't',
      playersCount: 2,
      status: MatchStatus.finished,
      createdAt: now,
      updatedAt: now,
      isFinal: isFinal,
    );
    MatchPlayer result(String match, String player, int rank, int points) =>
        MatchPlayer(
          id: '$match-$player',
          matchId: match,
          playerId: player,
          seat: rank,
          rank: rank,
          points: points,
          finished: true,
        );
    final standings = const TournamentStandingsCalculator().calculate(
      participantIds: ['a', 'b'],
      matches: [match('m1'), match('f', isFinal: true)],
      matchPlayers: [
        result('m1', 'a', 1, 2),
        result('m1', 'b', 2, 1),
        result('f', 'b', 1, 10),
        result('f', 'a', 2, 1),
      ],
    );
    expect(standings.map((s) => (s.playerId, s.points, s.matchesPlayed)), [
      ('a', 2, 1),
      ('b', 1, 1),
    ]);
  });

  test('one final per tournament, and no computer in it', () async {
    await seed();
    await sl<BotPlayerStore>().ensure(1);

    await expectLater(
      createMatch(players: [ali, 'bot-1'], isFinal: true),
      throwsA(isA<UserFacingError>()),
    );

    await createMatch(players: [ali, mona], isFinal: true);
    await expectLater(
      createMatch(players: [sara, karim], isFinal: true),
      throwsA(
        isA<UserFacingError>().having(
          (e) => e.message,
          'message',
          'البطولة دي ليها نهائي خلاص.',
        ),
      ),
    );
    // Ordinary matches can still be made.
    await createMatch(players: [sara, karim]);
  });

  testWidgets('the details page makes a final among the top 2', (tester) async {
    await seed();
    await app.pumpPage(tester, TournamentDetailsPage(tournamentId: t));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('create-final')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-final')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('final-top-4')), findsOneWidget);
    expect(find.text('علي، منى'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('final-top-2')));
    await tester.pumpAndSettle();

    expect(find.byType(CreateMatchPage), findsOneWidget);
    expect(find.byKey(const ValueKey('final-banner')), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
    expect(find.byKey(const ValueKey('bot-count')), findsNothing);
  });

  testWidgets('a finished final shows the champion and goes in the share', (
    tester,
  ) async {
    await seed();
    await app.addMatch(
      t,
      playerIds: [mona, ali],
      status: MatchStatus.finished,
      isFinal: true,
    );
    await app.pumpPage(tester, TournamentDetailsPage(tournamentId: t));
    await tester.pumpAndSettle();

    expect(find.text('بطل البطولة: منى'), findsOneWidget);
    expect(find.byKey(const ValueKey('create-final')), findsNothing);

    // The standings still put علي first: the final adds no points.
    final text = standingsShareText(
      tournamentName: 'كأس الشتاء',
      finished: false,
      completedMatches: 3,
      standings: const [],
      nameOf: (id) => id == mona ? 'منى' : id,
      finalWinnerId: mona,
    );
    expect(text, contains('البطل: منى (كسب النهائي)'));
  });
}
