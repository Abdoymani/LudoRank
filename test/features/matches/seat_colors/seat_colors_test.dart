import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/matches/presentation/seat_colors.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/match_ui_colors.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/seat_order_dialog.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';

import '../../../helpers/test_app.dart';

const _green = LudoPlayerColor.green;
const _blue = LudoPlayerColor.blue;
const _yellow = LudoPlayerColor.yellow;
const _red = LudoPlayerColor.red;

void main() {
  group('SeatColors', () {
    test('defaults: green/blue for two, the old order for three and four', () {
      expect(SeatColors.defaults(2), [_green, _blue]);
      expect(SeatColors.defaults(3), [_green, _yellow, _blue]);
      expect(SeatColors.defaults(4), [_green, _yellow, _blue, _red]);
    });

    test('the default is stored as null, yellow/red by name', () {
      expect(SeatColors.encode([_green, _blue], 2), isNull);
      expect(SeatColors.encode([_yellow, _red], 2), 'yellow,red');
      expect(SeatColors.decode(null, 2), [_green, _blue]);
      expect(SeatColors.decode('yellow,red', 2), [_yellow, _red]);
    });

    test('only the two opposite-corner pairs, and only for two players', () {
      expect(SeatColors.isAllowed([_green, _yellow], 2), isFalse);
      expect(SeatColors.isAllowed([_red, _yellow], 2), isFalse);
      expect(SeatColors.isAllowed([_yellow, _red, _blue], 3), isFalse);
      expect(
        () => SeatColors.encode([_green, _yellow], 2),
        throwsArgumentError,
      );
      expect(SeatColors.decode('green,yellow', 2), isNull);
      expect(SeatColors.decode('purple,red', 2), isNull);
      expect(SeatColors.decode('yellow,red', 3), isNull);
    });

    test('three players pick the colour that sits out; the rest keep '
        'their order around the board', () {
      expect(SeatColors.choices(3), [
        [_green, _yellow, _blue],
        [_green, _yellow, _red],
        [_green, _blue, _red],
        [_yellow, _blue, _red],
      ]);
      expect(
        [for (final set in SeatColors.choices(3)) SeatColors.sittingOut(set)],
        [_red, _blue, _yellow, _green],
      );
      expect(SeatColors.sittingOut([_green, _blue]), isNull);
      expect(SeatColors.encode([_green, _yellow, _blue], 3), isNull);
      expect(SeatColors.encode([_yellow, _blue, _red], 3), 'yellow,blue,red');
      expect(SeatColors.decode('green,blue,red', 3), [_green, _blue, _red]);
      // Out of board order, or four players: not a choice.
      expect(SeatColors.decode('red,blue,green', 3), isNull);
      expect(SeatColors.decode('yellow,blue,red,green', 4), isNull);
      expect(SeatColors.choices(4), hasLength(1));
    });

    test('colorOf falls back to the defaults for an unreadable value', () {
      expect(SeatColors.colorOf(1, 2, 'yellow,red'), _yellow);
      expect(SeatColors.colorOf(2, 2, 'yellow,red'), _red);
      expect(SeatColors.colorOf(2, 2, 'nonsense'), _blue);
      expect(SeatColors.colorOf(4, 4, null), _red);
      // An old match a migration repaired to a count of 2 with seats 1
      // and 4: the extra seat gets its board-order colour, no crash.
      expect(SeatColors.colorOf(4, 2, null), _red);
      expect(SeatColors.colorOf(3, 2, 'yellow,red'), _blue);
    });
  });

  group('in the app', () {
    final app = TestApp();
    setUp(app.setUp);
    tearDown(app.tearDown);

    late String tournamentId;
    late List<String> ids;

    Future<void> seed({int players = 2}) async {
      ids = [
        for (final name in ['علي', 'منى', 'سارة'].take(players))
          await app.addPlayer(name),
      ];
      tournamentId = await app.addTournament(
        'كأس',
        status: TournamentStatus.running,
        createdAt: DateTime(2026, 5, 1),
        playerIds: ids,
      );
    }

    Match match(String? colors) {
      final now = DateTime(2026);
      return Match(
        id: 'm-colors',
        tournamentId: tournamentId,
        playersCount: 2,
        status: MatchStatus.pending,
        createdAt: now,
        updatedAt: now,
        seatColors: colors,
      );
    }

    List<MatchPlayer> seats() => [
      for (var i = 0; i < 2; i++)
        MatchPlayer(
          id: 'mp$i',
          matchId: 'm-colors',
          playerId: ids[i],
          seat: i + 1,
          rank: null,
          points: 0,
          finished: false,
        ),
    ];

    test('a yellow/red match is saved and dealt yellow, then red', () async {
      await seed();
      await sl<CreateMatch>()(match: match('yellow,red'), players: seats());

      final stored = await sl<MatchRepository>().getById('m-colors');
      expect(stored!.seatColors, 'yellow,red');

      final session = await sl<MatchGameService>().startMatch(
        matchId: 'm-colors',
        playerNames: {ids[0]: 'علي', ids[1]: 'منى'},
      );
      expect(
        [for (final p in session.state.players) (p.seat, p.color)],
        [(1, _yellow), (2, _red)],
      );
    });

    test('seat colours in lists are the board colours', () {
      for (final color in LudoPlayerColor.values) {
        expect(boardColor(color), matchUiColorFor(color), reason: '$color');
      }
    });

    test('a colour set the match may not play is refused', () async {
      await seed();
      for (final bad in ['green,yellow', 'green,blue', 'nonsense']) {
        await expectLater(
          sl<CreateMatch>()(match: match(bad), players: seats()),
          throwsArgumentError,
          reason: bad,
        );
      }
      expect(await sl<MatchRepository>().getById('m-colors'), isNull);
    });

    testWidgets('the colour chip switches the pair, which is saved and '
        'remembered', (tester) async {
      await seed();
      await app.pumpPage(
        tester,
        CreateMatchPage(tournamentId: tournamentId, random: Random(1)),
      );
      await tester.pumpAndSettle();

      // Only a 2-player match shows the chip.
      expect(find.byKey(const ValueKey('color-pair-chip')), findsNothing);
      await tester.tap(find.text('2 لاعبين'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('color-pair-chip')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('أخضر وأزرق')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('color-pair-chip')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('أصفر وأحمر')), findsOneWidget);

      await tester.ensureVisible(find.text('إنشاء المباراة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء المباراة'));
      await tester.pumpAndSettle();

      final dialog = find.byType(SeatOrderDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('أصفر')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('أحمر')),
        findsOneWidget,
      );

      await tester.tap(find.text('ابدأ المباراة'));
      await tester.pumpAndSettle();

      final made = (await sl<MatchRepository>().getTournamentMatches(
        tournamentId,
      )).single;
      expect(made.seatColors, 'yellow,red');
      expect(sl<AppSettings>().twoPlayerColorPair, 1);
    });

    testWidgets('a colour choice that fails to save still starts the match', (
      tester,
    ) async {
      await seed();
      final prefs = await SharedPreferences.getInstance();
      sl.unregister<AppSettings>();
      sl.registerSingleton<AppSettings>(_FailingColorSettings(prefs));

      await app.pumpPage(
        tester,
        CreateMatchPage(tournamentId: tournamentId, random: Random(1)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 لاعبين'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('إنشاء المباراة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء المباراة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ابدأ المباراة'));
      await tester.pumpAndSettle();

      // One match, no "create failed" message: the user won't make it again.
      final made = await sl<MatchRepository>().getTournamentMatches(
        tournamentId,
      );
      expect(made, hasLength(1));
      expect(find.textContaining('مشكلة في إنشاء المباراة'), findsNothing);
    });

    testWidgets('three players: the chip picks the colour that sits out, '
        'which is saved and remembered', (tester) async {
      await seed(players: 3);
      await app.pumpPage(
        tester,
        CreateMatchPage(tournamentId: tournamentId, random: Random(1)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('3 لاعبين'));
      await tester.pumpAndSettle();
      final chip = find.byKey(const ValueKey('color-pair-chip'));
      expect(find.bySemanticsLabel(RegExp('وأحمر برّه')), findsOneWidget);

      for (final out in ['أزرق', 'أصفر', 'أخضر', 'أحمر', 'أزرق']) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp('و$out برّه')), findsOneWidget);
      }

      // Two players keep their own choice.
      await tester.tap(find.text('2 لاعبين'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('أخضر وأزرق')), findsOneWidget);
      await tester.tap(find.text('3 لاعبين'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('وأزرق برّه')), findsOneWidget);

      await tester.ensureVisible(find.text('إنشاء المباراة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء المباراة'));
      await tester.pumpAndSettle();
      final dialog = find.byType(SeatOrderDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('أزرق')),
        findsNothing,
      );
      await tester.tap(find.text('ابدأ المباراة'));
      await tester.pumpAndSettle();

      final made = (await sl<MatchRepository>().getTournamentMatches(
        tournamentId,
      )).single;
      expect(made.seatColors, 'green,yellow,red');
      expect(sl<AppSettings>().threePlayerColorSet, 1);
      expect(sl<AppSettings>().twoPlayerColorPair, 0);
    });
  });

  group('seatTextColor', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
    }

    for (final color in LudoPlayerColor.values) {
      test('${color.name} text is readable on light and dark cards', () {
        final seat = boardColor(color);
        const light = Colors.white, dark = Color(0xFF1E1E22);
        // The selected card: the page with 16% of the seat colour on top.
        final lightCard = Color.alphaBlend(seat.withValues(alpha: 0.16), light);
        final darkCard = Color.alphaBlend(seat.withValues(alpha: 0.16), dark);

        expect(
          contrast(seatTextColor(seat, Brightness.light), lightCard),
          greaterThan(4.0),
        );
        expect(
          contrast(seatTextColor(seat, Brightness.dark), darkCard),
          greaterThan(4.0),
        );
        // The number / "بيبدأ" on a full seat-colour badge.
        final onBadge = onSeatColor(seat);
        expect(contrast(onBadge, seat), greaterThan(3.0));
        // Same hue: it still reads as the seat colour.
        expect(
          HSLColor.fromColor(seatTextColor(seat, Brightness.light)).hue,
          closeTo(HSLColor.fromColor(seat).hue, 1),
        );
      });
    }
  });
}

/// Settings whose colour-choice writes fail (a full disk, say).
class _FailingColorSettings extends AppSettings {
  _FailingColorSettings(super.prefs);

  @override
  Future<void> setTwoPlayerColorPair(int value) async =>
      throw StateError('disk full');

  @override
  Future<void> setThreePlayerColorSet(int value) async =>
      throw StateError('disk full');
}
