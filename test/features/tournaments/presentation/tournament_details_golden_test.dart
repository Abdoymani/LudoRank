@Tags(<String>['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/core/theme/app_theme.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';

import '../../../helpers/test_app.dart';

/// The whole tournament page in three states: any change to its layout or
/// colours shows up as a diff. Regenerate on Linux with
/// `flutter test --update-goldens --tags golden`.
void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  Future<void> expectPage(
    WidgetTester tester,
    String tournamentId,
    String golden, {
    required ThemeData theme,
  }) async {
    await app.pump(
      tester,
      location: '${AppRoutes.tournaments}/$tournamentId',
      theme: theme,
    );
    // Tall enough for the whole page, with the players open.
    tester.view.physicalSize = const Size(400, 1500);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$golden.png'),
    );
  }

  testWidgets('a tournament with no matches yet', (tester) async {
    final id = await app.addTournament(
      'كأس الشتاء',
      createdAt: DateTime(2026, 5, 1),
    );
    await expectPage(tester, id, 'tournament_new', theme: AppTheme.light);
  }, skip: !Platform.isLinux);

  testWidgets('a running tournament with standings', (tester) async {
    final players = [
      for (final name in ['علي', 'منى', 'سارة', 'Omar'])
        await app.addPlayer(name),
    ];
    final [ali, mona, sara, _] = players;
    final id = await app.addTournament(
      'كأس الشتاء',
      status: TournamentStatus.running,
      createdAt: DateTime(2026, 5, 1),
      playerIds: players,
    );
    await app.addMatch(
      id,
      playerIds: [mona, ali],
      status: MatchStatus.finished,
    );
    await app.addMatch(
      id,
      playerIds: [ali, sara],
      status: MatchStatus.finished,
    );
    await app.addMatch(id, playerIds: [ali, sara], status: MatchStatus.playing);
    await expectPage(tester, id, 'tournament_running', theme: AppTheme.light);
  }, skip: !Platform.isLinux);

  testWidgets('a finished tournament with its champion', (tester) async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    final id = await app.addTournament(
      'كأس الشتاء',
      status: TournamentStatus.finished,
      createdAt: DateTime(2026, 5, 1),
      playerIds: [ali, mona],
    );
    await app.addMatch(
      id,
      playerIds: [ali, mona],
      status: MatchStatus.finished,
    );
    await app.addMatch(
      id,
      playerIds: [mona, ali],
      status: MatchStatus.finished,
      isFinal: true,
    );
    await expectPage(tester, id, 'tournament_finished', theme: AppTheme.dark);
  }, skip: !Platform.isLinux);
}
