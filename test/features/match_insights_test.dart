import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/database/database.dart'
    show MatchPlayerStatsCompanion;
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:drift/drift.dart' show Value, Variable;
import 'package:ludo_rank/features/ludo_game/domain/models/game_result.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/ludo_game_result_overlay.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/matches/presentation/pages/tournament_matches_page.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/players/presentation/pages/players_page.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';
import 'package:ludo_rank/features/tournaments/presentation/pages/tournament_details_page.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/share_results.dart';

import '../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  /// Ali, Mona, Sara. Two finished Fast matches (Ali 1st in both), one
  /// finished Hunter match (Mona 1st), one cancelled match (ignored).
  Future<(String, String, String, String, List<String>)> seed() async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    final sara = await app.addPlayer('سارة');
    final t = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, mona, sara],
      gameModes: {GameMode.fast, GameMode.hunter},
    );
    final m1 = await app.addMatch(
      t,
      playerIds: [ali, mona, sara],
      status: MatchStatus.finished,
    );
    final m2 = await app.addMatch(
      t,
      playerIds: [ali, sara],
      status: MatchStatus.finished,
    );
    final m3 = await app.addMatch(
      t,
      playerIds: [mona, ali],
      status: MatchStatus.finished,
      gameMode: GameMode.hunter,
    );
    await app.addMatch(
      t,
      playerIds: [sara, ali],
      status: MatchStatus.cancelled,
    );
    return (ali, mona, sara, t, [m1, m2, m3]);
  }

  Future<void> addStats(
    String matchId,
    String playerId, {
    int captures = 0,
    int captured = 0,
    int sixes = 0,
    int rolls = 0,
  }) {
    return app.database
        .into(app.database.matchPlayerStats)
        .insert(
          MatchPlayerStatsCompanion.insert(
            matchId: matchId,
            playerId: playerId,
            captures: Value(captures),
            timesCaptured: Value(captured),
            sixes: Value(sixes),
            rolls: Value(rolls),
          ),
        );
  }

  group('player insights', () {
    test('win rate per mode, head-to-head and counts', () async {
      final (ali, mona, sara, _, matches) = await seed();
      await addStats(
        matches[0],
        ali,
        captures: 3,
        captured: 1,
        sixes: 4,
        rolls: 20,
      );
      await addStats(
        matches[1],
        ali,
        captures: 1,
        captured: 2,
        sixes: 2,
        rolls: 15,
      );

      final insights = await sl<PlayerInsightsService>().load(ali);

      expect(insights.matches, 3);
      expect(insights.wins, 2);
      expect(insights.winRate, 67);
      expect(insights.matchesWithCounts, 2);
      expect(
        [
          insights.captures,
          insights.timesCaptured,
          insights.sixes,
          insights.rolls,
        ],
        [4, 3, 6, 35],
      );

      final fast = insights.modes.firstWhere((m) => m.mode == GameMode.fast);
      final hunter = insights.modes.firstWhere(
        (m) => m.mode == GameMode.hunter,
      );
      expect([fast.matches, fast.wins, fast.winRate], [2, 2, 100]);
      expect([hunter.matches, hunter.wins, hunter.winRate], [1, 0, 0]);

      final vsMona = insights.opponents.firstWhere((o) => o.opponentId == mona);
      final vsSara = insights.opponents.firstWhere((o) => o.opponentId == sara);
      expect([vsMona.matches, vsMona.ahead, vsMona.behind], [2, 1, 1]);
      // The cancelled match does not count.
      expect([vsSara.matches, vsSara.ahead, vsSara.behind], [2, 2, 0]);
    });

    testWidgets('the players page opens the stats sheet', (tester) async {
      final (ali, mona, _, _, _) = await seed();
      await app.pumpPage(tester, const PlayersPage());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ValueKey('player-stats-$ali')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('player-stats-sheet')), findsOneWidget);
      expect(find.text('3 مباريات · 2 فوز · نسبة الفوز 67%'), findsOneWidget);
      // The sheet is long now (places, last match): scroll to the rivals.
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('h2h-$mona')),
        100,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('player-stats-sheet')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(ValueKey('h2h-$mona')), findsOneWidget);
      expect(find.text('1 - 1'), findsOneWidget);
    });
  });

  testWidgets('a finished match shows its counts and log', (tester) async {
    final (ali, mona, sara, t, matches) = await seed();
    final record = const MatchRecord(rounds: 12, turns: 37, playSeconds: 754)
        .addEvent(
          MatchEvent(
            type: MatchEventType.capture,
            turn: 5,
            playerId: ali,
            otherPlayerId: mona,
          ),
        )
        .addEvent(
          MatchEvent(
            type: MatchEventType.playerFinished,
            turn: 37,
            playerId: ali,
          ),
        );
    await app.database
        .customStatement('UPDATE matches SET summary_json = ? WHERE id = ?', [
          MatchSummary.encode(
            record: record,
            limit: MatchLimit.none,
            endedByLimit: false,
          ),
          matches[0],
        ]);
    // Seat 2 played first in this match.
    await app.database.customStatement(
      'UPDATE matches SET starting_seat = 2 WHERE id = ?',
      [matches[0]],
    );
    final starter = await app.database
        .customSelect(
          'SELECT player_id FROM match_players WHERE match_id = ? AND seat = 2',
          variables: [Variable<String>(matches[0])],
        )
        .getSingle();
    final starterName = {
      ali: 'علي',
      mona: 'منى',
      sara: 'سارة',
    }[starter.read<String>('player_id')];
    await addStats(matches[0], ali, captures: 1, rolls: 18);
    await addStats(matches[0], mona, captured: 1, rolls: 17);
    await addStats(matches[0], sara, rolls: 16);

    await app.pumpPage(tester, TournamentMatchesPage(tournamentId: t));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مباراة رقم 1'));
    await tester.pumpAndSettle();

    expect(find.text('إحصائيات المباراة'), findsOneWidget);
    expect(find.text('بدأ $starterName'), findsOneWidget);
    expect(
      find.text('المدة: 12 دورة · 37 دور · وقت اللعب 12:34'),
      findsOneWidget,
    );
    // Out from under the "new match" button.
    await tester.scrollUntilVisible(
      find.text('سجل المباراة (2)'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.drag(
      find.text('سجل المباراة (2)'),
      const Offset(0, -200),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('سجل المباراة (2)'));
    await tester.pumpAndSettle();
    expect(find.text('علي أكل قطعة لـمنى'), findsOneWidget);
    expect(find.text('علي خلّص'), findsOneWidget);
  });

  group('share results', () {
    TournamentStanding standing(
      String id,
      int position,
      int points,
      int wins,
    ) => TournamentStanding(
      playerId: id,
      points: points,
      matchesPlayed: 3,
      wins: wins,
      bestRank: 1,
      position: position,
    );

    test('the text names the champion only when the tournament ended', () {
      final standings = [
        standing('a', 1, 9, 2),
        standing('b', 2, 7, 1),
        standing('c', 3, 4, 0),
        standing('d', 4, 2, 0),
      ];
      String name(String id) =>
          {'a': 'علي', 'b': 'منى', 'c': 'سارة', 'd': 'عمر'}[id]!;

      final finished = standingsShareText(
        tournamentName: 'كأس الشتاء',
        finished: true,
        completedMatches: 5,
        standings: standings,
        nameOf: name,
      );
      expect(finished, startsWith('🏆 كأس الشتاء\nالبطل: علي'));
      expect(finished, contains('🥇 علي'));
      expect(finished, contains('مباريات'));
      expect(finished, contains('4. عمر'));
      expect(finished, contains('الترتيب النهائي'));

      final running = standingsShareText(
        tournamentName: 'كأس الشتاء',
        finished: false,
        completedMatches: 5,
        standings: standings,
        nameOf: name,
      );
      expect(running, isNot(contains('البطل')));
      expect(running, contains('الترتيب بعد'));
    });

    test('the text and the picture name the same champions', () {
      String name(String id) => id;
      // Two players share first place: both are champions, everywhere.
      final tied = [
        standing('a', 1, 9, 2),
        standing('b', 1, 9, 2),
        standing('c', 3, 4, 0),
      ];
      expect(tournamentChampionIds(finished: true, standings: tied), [
        'a',
        'b',
      ]);
      final line = championLine(finished: true, standings: tied, nameOf: name);
      expect(line, startsWith('الأبطال: a وb'));
      expect(
        standingsShareText(
          tournamentName: 'كأس',
          finished: true,
          completedMatches: 3,
          standings: tied,
          nameOf: name,
        ),
        contains(line),
      );

      // The final's winner beats the standings; no champion while running.
      expect(
        championLine(
          finished: false,
          standings: tied,
          nameOf: name,
          finalWinnerId: 'c',
        ),
        'البطل: c (كسب النهائي)',
      );
      expect(
        championLine(finished: false, standings: tied, nameOf: name),
        isNull,
      );

      // Nobody played: no champion even in a finished tournament.
      final empty = [
        const TournamentStanding(
          playerId: 'a',
          points: 0,
          matchesPlayed: 0,
          wins: 0,
          bestRank: null,
          position: 1,
        ),
      ];
      expect(tournamentChampionIds(finished: true, standings: empty), isEmpty);
    });

    testWidgets('the share card names every tied champion', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ResultsShareCard(
              tournamentName: 'كأس',
              finished: true,
              completedMatches: 3,
              standings: [standing('a', 1, 9, 2), standing('b', 1, 9, 2)],
              nameOf: (id) => id,
            ),
          ),
        ),
      );
      expect(find.textContaining('الأبطال: a وb'), findsOneWidget);
    });

    testWidgets('the tournament page shares the standings as text', (
      tester,
    ) async {
      final (_, _, _, t, _) = await seed();
      final sent = <(String, File?)>[];
      shareResultsImpl = ({required text, image}) async =>
          sent.add((text, image));
      addTearDown(() => shareResultsImpl = null);

      await app.pumpPage(tester, TournamentDetailsPage(tournamentId: t));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('share-results')));
      await tester.pumpAndSettle();
      expect(find.byType(ResultsShareCard), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('share-results-text')));
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(sent.single.$1, startsWith('🏆 كأس'));
      expect(sent.single.$2, isNull);
      expect(find.byType(ResultsShareCard), findsNothing);
    });

    testWidgets('the share card renders to a picture', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: ResultsShareCard(
                tournamentName: 'كأس',
                finished: true,
                completedMatches: 3,
                standings: [standing('a', 1, 9, 2), standing('b', 2, 5, 1)],
                nameOf: (id) => id,
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('البطل: a'), findsOneWidget);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.lengthInBytes;
      });
      expect(bytes, greaterThan(1000));
    });
  });

  group('match limit', () {
    testWidgets('the picker is off by default and offers rounds or time', (
      tester,
    ) async {
      var limit = MatchLimit.none;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => MatchLimitPicker(
                value: limit,
                onChanged: (value) => setState(() => limit = value),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ChoiceChip), findsNothing);

      await tester.tap(find.text('دورات'));
      await tester.pumpAndSettle();
      expect(limit, const MatchLimit(rounds: 50));
      await tester.tap(find.byKey(const ValueKey('match-limit-80')));
      await tester.pumpAndSettle();
      expect(limit, const MatchLimit(rounds: 80));

      await tester.tap(find.text('وقت'));
      await tester.pumpAndSettle();
      expect(limit, const MatchLimit(minutes: 20));

      await tester.tap(find.text('بدون حد'));
      await tester.pumpAndSettle();
      expect(limit.isNone, isTrue);
    });

    test('the chip text', () {
      String text(
        MatchLimit limit, {
        int rounds = 0,
        int seconds = 0,
        bool last = false,
      }) => MatchLimitChip.text(
        limit: limit,
        roundsPlayed: rounds,
        playSeconds: seconds,
        lastTurn: last,
      );
      expect(text(const MatchLimit(rounds: 50), rounds: 11), 'الدورة 12 من 50');
      expect(text(const MatchLimit(minutes: 15), seconds: 28), 'باقي 14:32');
      expect(text(const MatchLimit(minutes: 1), seconds: 90), 'باقي 00:00');
      expect(
        text(const MatchLimit(rounds: 30), last: true),
        'آخر دور: الحد خلص',
      );
    });

    testWidgets('the result explains a finish by limit', (tester) async {
      Future<void> pump(bool byLimit) => tester.pumpWidget(
        MaterialApp(
          home: LudoGameResultOverlay(
            players: const <MatchPlayer>[],
            isSaved: true,
            isLoading: false,
            onRetry: () {},
            onClose: () {},
            playerNames: const {'a': 'A', 'b': 'B'},
            endedByLimit: byLimit,
            gameResult: const GameResult(
              players: [
                GamePlayerResult(playerId: 'a', rank: 1, finished: false),
                GamePlayerResult(playerId: 'b', rank: 2, finished: false),
              ],
              isFinished: true,
            ),
          ),
        ),
      );
      await pump(true);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('result-ended-by-limit')),
        findsOneWidget,
      );
      await pump(false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('result-ended-by-limit')), findsNothing);
    });
  });
}
