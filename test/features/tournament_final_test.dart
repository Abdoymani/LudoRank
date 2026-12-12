import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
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
    Set<GameMode> gameModes = const {GameMode.fast},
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
      gameModes: gameModes,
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

  /// Opens the tournament page and taps "create final", leaving the
  /// top-2 / top-4 choice open.
  Future<void> openFinalChoice(WidgetTester tester) async {
    await app.pumpPage(tester, TournamentDetailsPage(tournamentId: t));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('create-final')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-final')));
    await tester.pumpAndSettle();
  }

  /// Opens the final's match setup for the top 2.
  Future<void> openTop2Final(WidgetTester tester) async {
    await openFinalChoice(tester);
    await tester.tap(find.byKey(const ValueKey('final-top-2')));
    await tester.pumpAndSettle();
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
    await sl<BotPlayerRepository>().ensure(1);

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
    // The final closes regular play.
    await expectLater(
      createMatch(players: [sara, karim]),
      throwsA(isA<UserFacingError>()),
    );
  });

  // Decision 2026-12-10: a final with 3 players is allowed.
  test('a final can have 3 players', () async {
    await seed();
    await createMatch(players: [ali, mona, sara], isFinal: true);

    final finals = [
      for (final match in await sl<MatchRepository>().getTournamentMatches(t))
        if (match.isFinal) match,
    ];
    expect(finals.single.playersCount, 3);
    final players = await sl<MatchPlayerRepository>().getMatchPlayers(
      finals.single.id,
    );
    expect(players.map((p) => p.playerId).toSet(), {ali, mona, sara});
  });

  test('a final needs a running tournament with settled standings', () async {
    ali = await app.addPlayer('علي');
    mona = await app.addPlayer('منى');
    t = await app.addTournament(
      'مسودة',
      createdAt: DateTime(2026),
      playerIds: [ali, mona],
    );
    // A draft tournament (no match played) cannot open with a final.
    await expectLater(
      createMatch(players: [ali, mona], isFinal: true),
      throwsA(isA<UserFacingError>()),
    );

    await createMatch(players: [ali, mona]);
    // The regular match is still open.
    await expectLater(
      createMatch(players: [ali, mona], isFinal: true),
      throwsA(
        isA<UserFacingError>().having(
          (e) => e.message,
          'message',
          contains('لسه ما خلصتش'),
        ),
      ),
    );
  });

  test('the tournament ends when its final is finished', () async {
    await seed();
    final now = DateTime(2026, 2);
    await sl<CreateMatch>()(
      match: Match(
        id: 'final',
        tournamentId: t,
        playersCount: 2,
        status: MatchStatus.pending,
        createdAt: now,
        updatedAt: now,
        isFinal: true,
      ),
      players: [
        MatchPlayer(
          id: 'f-1',
          matchId: 'final',
          playerId: ali,
          seat: 1,
          points: 0,
          finished: false,
        ),
        MatchPlayer(
          id: 'f-2',
          matchId: 'final',
          playerId: mona,
          seat: 2,
          points: 0,
          finished: false,
        ),
      ],
    );
    final service = sl<MatchGameService>();
    final session = await service.startMatch(
      matchId: 'final',
      playerNames: {ali: 'علي', mona: 'منى'},
      random: Random(3),
    );
    final pick = Random(4);
    while (!session.isFinished) {
      final engine = session.engine;
      if (engine.state.turnState.phase == TurnPhase.rolling) {
        engine.rollDice();
      } else {
        final moves = engine.getValidMoves();
        engine.executeMove(moves[pick.nextInt(moves.length)]);
      }
    }
    expect(
      (await sl<TournamentRepository>().getTournamentById(t))!.status,
      TournamentStatus.running,
    );
    await service.completeMatch(session);
    expect(
      (await sl<TournamentRepository>().getTournamentById(t))!.status,
      TournamentStatus.finished,
    );
  });

  testWidgets('the details page makes a final among the top 2', (tester) async {
    await seed();
    await openFinalChoice(tester);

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

  // Decision 2026-12-10: in a tournament with several modes the final
  // starts on the tournament's first mode in the app's display order (not
  // the order the organiser picked them), and the organiser can change it.
  testWidgets('the final starts on the first mode in the app\'s display order '
      '(not the order the organiser picked), and the mode can change', (
    tester,
  ) async {
    await seed(gameModes: {GameMode.hunter, GameMode.classic});
    await openTop2Final(tester);
    expect(find.byType(CreateMatchPage), findsOneWidget);

    bool isChosen(GameMode mode) => find
        .descendant(
          of: find.byKey(ValueKey('match-mode-${mode.id}')),
          matching: find.byIcon(Icons.radio_button_checked_rounded),
        )
        .evaluate()
        .isNotEmpty;

    // Hunter was picked first, but classic comes first in the app's order.
    expect(isChosen(GameMode.classic), isTrue);
    expect(isChosen(GameMode.hunter), isFalse);

    await tester.ensureVisible(find.byKey(const ValueKey('match-mode-hunter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-mode-hunter')));
    await tester.pumpAndSettle();
    expect(isChosen(GameMode.hunter), isTrue);
    expect(isChosen(GameMode.classic), isFalse);

    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ المباراة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MatchGamePage), findsOneWidget);

    final saved = [
      for (final match in await sl<MatchRepository>().getTournamentMatches(t))
        if (match.isFinal) match,
    ].single;
    expect(saved.gameModeId, GameMode.hunter.id);
  });
}
