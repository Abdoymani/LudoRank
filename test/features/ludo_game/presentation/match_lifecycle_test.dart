import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/ludo_game_result_overlay.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/shared/widgets/theme_mode_button.dart';

import 'match_screen_harness.dart';

/// The match screen as a whole: when the match runs (clock and computer
/// turns), and what happens when a save fails. Each test mixes several
/// states (sheets, dialogs, the app going to the background, saves).
void main() {
  tearDown(sl.reset);

  const pauseLabel = 'إيقاف مؤقت والخروج (تكملها بعدين)';
  const cancelLabel = 'إلغاء المباراة نهائيًا';
  const cancelConfirmTitle = 'إلغاء المباراة نهائيًا؟';
  final retryButton = find.byKey(const ValueKey('retry-save'));

  List<LudoPlayer> people() => [
    ludoPlayer('a', 1, LudoPlayerColor.green, onLoop: {0: 5}),
    ludoPlayer('b', 2, LudoPlayerColor.red, onLoop: {0: 5}),
  ];

  /// A player one square from home (or on [step] of the way), with the home
  /// lane open.
  LudoPlayer oneFromHome(String id, {int step = 55}) {
    final player = ludoPlayer(id, 1, LudoPlayerColor.green, onLoop: {0: 5});
    return player.copyWith(
      captureCount: 1,
      tokens: [
        player.tokens.first.copyWith(
          positionInPath: step,
          position: pathFor(
            LudoPlayerColor.green,
          ).positionAt(step: step, useHomeLane: true),
        ),
        ...player.tokens.skip(1),
      ],
    );
  }

  List<LudoPlayer> computerFirst() => [
    ludoPlayer('bot-1', 1, LudoPlayerColor.green, onLoop: {0: 5}),
    ludoPlayer('a', 2, LudoPlayerColor.red, onLoop: {0: 5}),
  ];

  /// Pumps frame by frame for [time], so animations really run.
  Future<void> run(WidgetTester tester, Duration time) async {
    const frame = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < time; t += frame) {
      await tester.pump(frame);
    }
  }

  /// Opens the match screen on a pushed route (so leaving it really pops,
  /// and the leave message shows on the screen under it).
  Future<MatchScreenHarness> open(
    WidgetTester tester, {
    List<LudoPlayer>? players,
    MatchLimit limit = MatchLimit.none,
    List<int> dice = const [3, 2, 4, 1, 3, 2, 4, 1],
    Duration autoMoveDelay = Duration.zero,
    Duration diceAnimationDuration = Duration.zero,
    // Real animation speed: a move walks 210ms a square. (With "remove
    // animations" on, Flutter runs animations 20x faster.)
    bool animations = false,
    bool autoMove = true,
  }) async {
    final harness = MatchScreenHarness(
      autoMoveDelay: autoMoveDelay,
      diceAnimationDuration: diceAnimationDuration,
    )..autoMove = autoMove;
    final seated = players ?? people();
    await harness.setUp(
      players: seated,
      dice: dice,
      state: LudoGameState.initial(
        players: seated,
        limit: limit,
      ).copyWith(isStarted: true),
    );
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: !animations);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SoundController>.value(value: harness.sounds),
          ChangeNotifierProvider<ThemeController>(
            create: (_) => ThemeController(settings: harness.themeSettings),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<Object?>(
                    builder: (_) => MatchGamePage(
                      matchId: 'match-1',
                      playerNames: {for (final p in seated) p.playerId: p.name},
                      resumeExisting: true,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    harness.service.completeMatchResult =
        harness.service.resumeSession!.matchPlayers;
    await tester.tap(find.text('open'));
    // Not pumpAndSettle: the glow around a token that can move never ends.
    await run(tester, const Duration(milliseconds: 500));
    expect(find.byType(MatchGamePage), findsOneWidget);
    return harness;
  }

  Future<void> openLeaveSheet(WidgetTester tester) async {
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    expect(find.text('كمّل اللعب'), findsOneWidget);
  }

  Future<void> openCancelConfirm(WidgetTester tester) async {
    await openLeaveSheet(tester);
    await tester.tap(find.text(cancelLabel));
    await tester.pumpAndSettle();
    expect(find.text(cancelConfirmTitle), findsOneWidget);
  }

  Future<void> hideAndShowApp(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
  }

  void hideApp(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }

  void showApp(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  /// The computer has not rolled since [before].
  bool computerWaiting(MatchScreenHarness h, LudoGameState before) =>
      h.engine.state.currentPlayer.playerId == 'bot-1' &&
      h.engine.state.turnState == before.turnState;

  group('backing out of "cancel the match" keeps the match running', () {
    for (final how in ['button', 'android back', 'tap outside']) {
      testWidgets('the clock goes on ($how)', (tester) async {
        final h = await open(tester, limit: const MatchLimit(minutes: 15));
        await tester.pump(const Duration(seconds: 2));
        await openCancelConfirm(tester);
        final stoppedAt = h.provider!.playSeconds.value;
        switch (how) {
          case 'button':
            await tester.tap(find.text('رجوع').last);
          case 'android back':
            await tester.binding.handlePopRoute();
          default:
            await tester.tapAt(const Offset(5, 5));
        }
        await tester.pumpAndSettle();
        expect(find.text(cancelConfirmTitle), findsNothing);
        expect(find.byType(MatchGamePage), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        expect(h.provider!.playSeconds.value, stoppedAt + 5);
        expect(h.provider!.canRollDice, isTrue);
      });
    }

    for (final limit in const [MatchLimit.none, MatchLimit(minutes: 15)]) {
      testWidgets('the computer plays on (limit $limit)', (tester) async {
        final h = await open(tester, players: computerFirst(), limit: limit);
        // The sheet opens before the computer's think time ends.
        await openCancelConfirm(tester);
        await tester.tap(find.text('رجوع').last);
        await tester.pumpAndSettle();
        final before = h.engine.state;

        // Frame by frame, so the computer's move can walk on the board.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(computerWaiting(h, before), isFalse);
        expect(h.engine.state.players.first.tokens.first.positionInPath, 8);
      });
    }

    testWidgets('a cancel that fails keeps the match running', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      // The match is no longer playing in the database: cancel refuses.
      final match = (await h.matchRepository.getById('match-1'))!;
      h.matchRepository.seed(match.copyWith(status: MatchStatus.finished));
      await openCancelConfirm(tester);
      await tester.tap(find.text('إلغاء المباراة').last);
      await tester.pumpAndSettle();
      expect(find.byType(MatchGamePage), findsOneWidget);

      final before = h.provider!.playSeconds.value;
      await tester.pump(const Duration(seconds: 5));
      expect(h.provider!.playSeconds.value, before + 5);
    });
  });

  group('the match waits while the leave sheet is open', () {
    testWidgets('even after the app went to the background and came back', (
      tester,
    ) async {
      final h = await open(
        tester,
        players: computerFirst(),
        limit: const MatchLimit(minutes: 15),
      );
      await openLeaveSheet(tester);
      final before = h.engine.state;
      final seconds = h.provider!.playSeconds.value;

      await hideAndShowApp(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('كمّل اللعب'), findsOneWidget);
      expect(h.provider!.playSeconds.value, seconds);
      expect(computerWaiting(h, before), isTrue);

      // Closing the sheet lets the match go on.
      await tester.tap(find.text('كمّل اللعب'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(h.provider!.playSeconds.value, greaterThan(seconds));
      expect(computerWaiting(h, before), isFalse);
    });

    testWidgets('and the look sheet does not restart it when it closes', (
      tester,
    ) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await tester.tap(find.byTooltip('المظهر'));
      await tester.pumpAndSettle();
      // The app goes to the background with the sheet open, and the sheet
      // is closed (here by a tap above it) before the app comes back.
      hideApp(tester);
      await tester.pump();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      final seconds = h.provider!.playSeconds.value;
      await tester.pump(const Duration(seconds: 5));
      expect(h.provider!.playSeconds.value, seconds);

      showApp(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(h.provider!.playSeconds.value, seconds + 5);
    });
  });

  group('a failed save', () {
    testWidgets('keeps a retry button on screen until it is saved', (
      tester,
    ) async {
      final h = await open(tester);
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pumpAndSettle();
      final provider = h.provider!;
      expect(provider.isSnapshotSaveBlocked, isTrue);
      expect(retryButton, findsOneWidget);
      // The message cannot be closed while play is blocked.
      expect(find.byIcon(Icons.close), findsNothing);

      // A retry that fails again keeps the button.
      await tester.tap(retryButton);
      await tester.pumpAndSettle();
      expect(provider.hasSnapshotSaveError, isTrue);
      expect(retryButton, findsOneWidget);

      h.gameStates.throwExceptionOnSave = false;
      await tester.tap(retryButton);
      await tester.pumpAndSettle();
      expect(retryButton, findsNothing);
      expect(provider.isSnapshotSaveBlocked, isFalse);
      // 1 roll, 2 retries, and the only move (5 + 3) played once and saved.
      expect(h.engine.state.players.first.tokens.first.positionInPath, 8);
      expect(h.gameStates.saveCallCount, 4);
      expect(h.gameStates.snapshots['match-1'], h.engine.state);
    });

    testWidgets('a retry still saving is waited for when leaving', (
      tester,
    ) async {
      final h = await open(tester);
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pumpAndSettle();

      h.gameStates.throwExceptionOnSave = false;
      final gate = Completer<void>();
      h.gameStates.saveCompleter = gate;
      await tester.tap(retryButton);
      await tester.pump();
      expect(find.text('بيحفظ...'), findsOneWidget);

      var waited = false;
      unawaited(h.provider!.waitForPendingSave().then((_) => waited = true));
      await tester.pump();
      expect(waited, isFalse);
      gate.complete();
      await tester.pumpAndSettle();
      expect(waited, isTrue);
    });

    testWidgets('pause and leave says the last move was not saved', (
      tester,
    ) async {
      final h = await open(tester);
      final savedBefore = h.gameStates.snapshots['match-1'];
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pumpAndSettle();

      await openLeaveSheet(tester);
      expect(find.textContaining('آخر حركة ما اتحفظتش'), findsOneWidget);
      await tester.tap(find.text(pauseLabel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(MatchGamePage), findsNothing);
      expect(find.textContaining('المباراة اتحفظت'), findsNothing);
      expect(find.textContaining('آخر حركة ما اتحفظتش'), findsOneWidget);
      expect(h.gameStates.snapshots['match-1'], savedBefore);
    });

    testWidgets('that happens while the leave sheet is open shows in it', (
      tester,
    ) async {
      final h = await open(tester);
      final gate = Completer<void>();
      h.gameStates.saveCompleter = gate;
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pump();

      await openLeaveSheet(tester);
      expect(find.text('بيحفظ آخر حركة...'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('آخر حركة ما اتحفظتش'), findsWidgets);
    });

    testWidgets('stops the time limit until the retry works', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 1));
      await tester.pump(const Duration(seconds: 6));
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pump(const Duration(seconds: 65));
      final provider = h.provider!;
      expect(provider.playSeconds.value, 6);
      expect(provider.isLastTurn, isFalse);

      h.gameStates.throwExceptionOnSave = false;
      await tester.tap(retryButton);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(provider.playSeconds.value, 9);
      expect(provider.isGameFinished, isFalse);
    });

    testWidgets('then a working retry offers the only move again', (
      tester,
    ) async {
      final h = await open(
        tester,
        dice: const [3, 2],
        autoMoveDelay: const Duration(milliseconds: 450),
        diceAnimationDuration: const Duration(milliseconds: 600),
      );
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(h.provider!.pendingAutoMove, isNull);

      h.gameStates.throwExceptionOnSave = false;
      await tester.tap(retryButton);
      await tester.pump();
      expect(h.provider!.pendingAutoMove, isNotNull);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(h.engine.state.players.first.tokens.first.positionInPath, 8);
      expect(h.engine.state.currentPlayer.playerId, 'b');
    });

    testWidgets('a withdrawal then asks to retry the save first', (
      tester,
    ) async {
      final players = [
        ...people(),
        ludoPlayer('c', 3, LudoPlayerColor.yellow, onLoop: {0: 5}),
      ];
      final h = await open(tester, players: players);
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await tester.pumpAndSettle();

      await openLeaveSheet(tester);
      await tester.tap(find.byKey(const ValueKey('leave-withdraw')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('withdraw-c')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-withdraw')));
      await tester.pump();

      expect(find.text('استنى الحركة تخلص وجرّب تاني.'), findsNothing);
      expect(find.textContaining('دوس «إعادة المحاولة» الأول'), findsOneWidget);
      expect(h.engine.state.withdrawnPlayerIds, isEmpty);
    });
  });

  group('play time is saved', () {
    testWidgets('on pause and leave', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await h.roll(tester);
      await tester.pumpAndSettle();
      expect(h.gameStates.snapshots['match-1']!.record.playSeconds, 0);

      await tester.pump(const Duration(seconds: 40));
      await openLeaveSheet(tester);
      await tester.tap(find.text(pauseLabel));
      await tester.pumpAndSettle();

      expect(find.byType(MatchGamePage), findsNothing);
      expect(find.textContaining('المباراة اتحفظت'), findsOneWidget);
      expect(h.gameStates.snapshots['match-1']!.record.playSeconds, 40);
    });

    testWidgets('when the app goes to the background', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await tester.pump(const Duration(seconds: 25));
      hideApp(tester);
      await tester.pump();
      expect(h.gameStates.snapshots['match-1']!.record.playSeconds, 25);
      expect(h.gameStates.snapshots['match-1'], h.engine.state);
      showApp(tester);
      await tester.pump();
    });

    testWidgets('a background save that fails after a newer roll saved '
        'does not stop the match', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await tester.pump(const Duration(seconds: 10));
      final background = Completer<void>();
      h.gameStates.saveCompleter = background;
      hideApp(tester);
      await tester.pump();
      showApp(tester);
      await tester.pump();

      // A roll while the background save still runs: its save starts
      // after it, and works; the background one fails.
      final roll = Completer<void>();
      h.gameStates.saveCompleter = roll;
      await h.roll(tester);
      await tester.pump();
      h.gameStates.throwExceptionOnSave = true;
      background.complete();
      await tester.pump();
      await tester.pump();
      h.gameStates.throwExceptionOnSave = false;
      roll.complete();
      await tester.pumpAndSettle();
      expect(h.gameStates.snapshots['match-1'], h.engine.state);

      expect(h.provider!.hasSnapshotSaveError, isFalse);
      expect(retryButton, findsNothing);
      final before = h.provider!.playSeconds.value;
      await tester.pump(const Duration(seconds: 3));
      expect(h.provider!.playSeconds.value, before + 3);
    });

    testWidgets('a pause where only the play time fails to save says so', (
      tester,
    ) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await h.roll(tester);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 40));

      h.gameStates.throwExceptionOnSave = true;
      await openLeaveSheet(tester);
      await tester.tap(find.text(pauseLabel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(MatchGamePage), findsNothing);
      expect(find.textContaining('آخر حركة ما اتحفظتش'), findsNothing);
      expect(find.textContaining('وقت اللعب الأخير ما اتحفظش'), findsOneWidget);
    });

    testWidgets('hiding the app while the match is being cancelled starts '
        'no new save', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await tester.pump(const Duration(seconds: 10));
      // A background save is still running when the cancel is confirmed,
      // so the cancel waits for it.
      final background = Completer<void>();
      h.gameStates.saveCompleter = background;
      hideApp(tester);
      await tester.pump();
      showApp(tester);
      await tester.pump();
      final saves = h.gameStates.saveCallCount;

      await openCancelConfirm(tester);
      await tester.tap(find.text('إلغاء المباراة').last);
      await tester.pump();
      hideApp(tester);
      await tester.pump();
      expect(h.gameStates.saveCallCount, saves);

      background.complete();
      await tester.pump();
      showApp(tester);
      await tester.pumpAndSettle();
      expect(h.gameStates.saveCallCount, saves);
      expect(find.byType(MatchGamePage), findsNothing);
      expect(find.text('المباراة اتلغت.'), findsOneWidget);
    });
  });

  group('after the review of the merged fix', () {
    testWidgets('the look sheet cannot keep the match open while leaving', (
      tester,
    ) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await tester.pump(const Duration(seconds: 5));
      final gate = Completer<void>();
      h.gameStates.saveCompleter = gate;
      await openLeaveSheet(tester);
      await tester.tap(find.text(pauseLabel));
      await tester.pumpAndSettle();
      // The play time is still being saved: the look button is tapped.
      await tester.tap(find.byType(ThemeModeButton), warnIfMissed: false);
      await tester.pumpAndSettle();

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MatchGamePage), findsNothing);
      expect(find.textContaining('المباراة اتحفظت'), findsOneWidget);
      expect(h.gameStates.snapshots['match-1']!.record.playSeconds, 5);
    });

    testWidgets('two trips to the background save in order: the last '
        'play time stays, and leaving waits for both', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      final first = Completer<void>();
      h.gameStates.saveCompleter = first;
      hideApp(tester);
      await tester.pump();
      showApp(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));

      h.gameStates.saveCompleter = null;
      hideApp(tester);
      await tester.pump();
      var waited = false;
      unawaited(h.provider!.waitForPendingSave().then((_) => waited = true));
      await tester.pump();
      expect(waited, isFalse);

      first.complete();
      await tester.pump();
      await tester.pump();
      expect(waited, isTrue);
      expect(h.gameStates.snapshots['match-1']!.record.playSeconds, 5);
      showApp(tester);
      await tester.pump();
    });

    testWidgets('a single move offered while the leave sheet is open '
        'waits, and plays once the match is back', (tester) async {
      final h = await open(
        tester,
        players: computerFirst(),
        autoMoveDelay: const Duration(seconds: 1),
      );
      // The computer rolls (a 3: one legal move), then the sheet opens
      // before that move is offered.
      await tester.pump(const Duration(milliseconds: 800));
      expect(h.engine.state.turnState.isPlaying, isTrue);
      await openLeaveSheet(tester);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(h.engine.state.currentPlayer.playerId, 'bot-1');
      expect(h.engine.state.turnState.isPlaying, isTrue);
      expect(h.engine.state.players.first.tokens.first.positionInPath, 5);

      await tester.tap(find.text('كمّل اللعب'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(h.engine.state.players.first.tokens.first.positionInPath, 8);
      expect(h.engine.state.currentPlayer.playerId, 'a');
    });

    testWidgets('a withdrawal when only the play time failed to save says '
        'so', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await tester.pump(const Duration(seconds: 5));
      h.gameStates.throwExceptionOnSave = true;
      hideApp(tester);
      await tester.pump();
      showApp(tester);
      await tester.pumpAndSettle();
      expect(h.provider!.onlyPlayTimeUnsaved, isTrue);

      await openLeaveSheet(tester);
      await tester.tap(find.byKey(const ValueKey('leave-withdraw')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('withdraw-a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-withdraw')));
      await tester.pumpAndSettle();

      expect(find.textContaining('آخر حركة ما اتحفظتش'), findsNothing);
      expect(find.textContaining('وقت اللعب الأخير ما اتحفظش'), findsWidgets);
      expect(h.engine.state.withdrawnPlayerIds, isEmpty);
    });
  });

  // Review 2026-12-21: once the players chose to leave, nothing more is
  // played or saved, whatever was already on its way.
  group('while leaving', () {
    const second = Duration(seconds: 1);
    const tick = Duration(milliseconds: 400);

    /// Opens the leave sheet and chooses to pause.
    Future<void> pause(WidgetTester tester) async {
      await tester.tap(find.byTooltip('رجوع'));
      await run(tester, tick);
      await tester.tap(find.text(pauseLabel));
      await tester.pump();
    }

    /// Opens the leave sheet and confirms cancelling the match.
    Future<void> cancel(WidgetTester tester) async {
      await tester.tap(find.byTooltip('رجوع'));
      await run(tester, tick);
      await tester.tap(find.text(cancelLabel));
      await run(tester, tick);
      await tester.tap(find.text('إلغاء المباراة').last);
      await tester.pump();
    }

    testWidgets('a roll is refused, and the pause saves what it says', (
      tester,
    ) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await run(tester, const Duration(seconds: 5));
      final gate = Completer<void>();
      h.gameStates.saveCompleter = gate;
      await pause(tester);
      await run(tester, tick);

      // The play time is still being saved: tap the die, again and again.
      final before = h.engine.state;
      for (var i = 0; i < 5; i++) {
        await tester.tap(h.rollButton, warnIfMissed: false);
        await tester.pump();
      }
      expect(h.engine.state.turnState, before.turnState);
      expect(h.provider!.canRollDice, isFalse);

      gate.complete();
      await run(tester, second);
      expect(find.byType(MatchGamePage), findsNothing);
      expect(find.textContaining('المباراة اتحفظت'), findsOneWidget);
      expect(h.gameStates.snapshots['match-1'], h.engine.state);
    });

    testWidgets('a tap on a square of the chosen token is refused', (
      tester,
    ) async {
      final h = await open(
        tester,
        players: [
          ludoPlayer('a', 1, LudoPlayerColor.green, onLoop: {0: 5, 1: 20}),
          ludoPlayer('b', 2, LudoPlayerColor.red, onLoop: {0: 5}),
        ],
        dice: const [6, 3],
        limit: const MatchLimit(minutes: 15),
      );
      for (var i = 0; i < 2; i++) {
        await h.roll(tester);
        await run(tester, tick);
      }
      // 6 or 3: the token is chosen, its two squares are shown.
      await h.tapToken(tester, 'a-token-1');
      expect(h.provider!.selectedMoveDestinations, hasLength(2));
      final gate = Completer<void>();
      h.gameStates.saveCompleter = gate;
      await pause(tester);
      await run(tester, tick);

      await tester.tapAt(
        h.cellCenter(tester, h.provider!.selectedMoveDestinations.keys.first),
      );
      await run(tester, second);
      expect(h.engine.state.players.first.tokens[1].positionInPath, 20);

      gate.complete();
      await run(tester, second);
      expect(find.byType(MatchGamePage), findsNothing);
      expect(h.gameStates.snapshots['match-1'], h.engine.state);
    });

    testWidgets('a move still walking is not played after the cancel', (
      tester,
    ) async {
      final h = await open(tester, dice: const [5], animations: true);
      await h.roll(tester); // One legal move: 5 squares, 1050ms.
      final saves = h.gameStates.saveCallCount;
      await cancel(tester);
      await run(tester, const Duration(seconds: 2));

      expect(find.text('المباراة اتلغت.'), findsOneWidget);
      expect(h.gameStates.saveCallCount, saves);
      expect(h.gameStates.snapshots['match-1'], isNull);
      expect(h.engine.state.players.first.tokens.first.positionInPath, 5);
    });

    testWidgets('a cancel that fails plays the walking move once', (
      tester,
    ) async {
      final h = await open(tester, dice: const [5, 1], animations: true);
      final gate = Completer<void>();
      await h.roll(tester); // One legal move: 5 squares, 1050ms.
      h.matchRepository.updateCompleter = gate;
      h.matchRepository.throwOnUpdate = true;
      await cancel(tester);
      // The token lands while the cancel is running: not played yet.
      await run(tester, const Duration(seconds: 2));
      expect(h.engine.state.players.first.tokens.first.positionInPath, 5);

      gate.complete();
      await run(tester, const Duration(seconds: 3));
      expect(find.byType(MatchGamePage), findsOneWidget);
      expect(h.engine.state.players.first.tokens.first.positionInPath, 10);
      expect(h.engine.state.currentPlayer.playerId, 'b');
      expect(h.provider!.canRollDice, isTrue);
      expect(h.gameStates.snapshots['match-1'], h.engine.state);
    });

    testWidgets('a cancel that fails also plays a move picked by hand', (
      tester,
    ) async {
      final h = await open(
        tester,
        players: [
          ludoPlayer('a', 1, LudoPlayerColor.green, onLoop: {0: 5, 1: 20}),
          ludoPlayer('b', 2, LudoPlayerColor.red, onLoop: {0: 5}),
        ],
        dice: const [6, 3],
        animations: true,
      );
      for (var i = 0; i < 2; i++) {
        await h.roll(tester);
        await run(tester, tick);
      }
      await h.tapToken(tester, 'a-token-1');
      final sixAway = h.provider!.selectedMoveDestinations.entries.firstWhere(
        (entry) => h.provider!.rollValueForMove(entry.value.first) == 6,
      );
      await tester.tapAt(h.cellCenter(tester, sixAway.key));
      await tester.pump();
      expect(h.provider!.isBoardAnimating, isTrue);
      final gate = Completer<void>();
      h.matchRepository.updateCompleter = gate;
      h.matchRepository.throwOnUpdate = true;
      await cancel(tester);
      await run(tester, const Duration(seconds: 2));
      expect(h.engine.state.players.first.tokens[1].positionInPath, 20);

      gate.complete();
      // 6 squares; the 3 is then left to play.
      await run(tester, const Duration(milliseconds: 1600));
      expect(h.engine.state.players.first.tokens[1].positionInPath, 26);
      expect(h.provider!.availableRolls.rolls.single.value, 3);
    });

    testWidgets('a retry of a failed save cannot write after the cancel', (
      tester,
    ) async {
      final h = await open(tester);
      h.gameStates.throwExceptionOnSave = true;
      await h.roll(tester);
      await run(tester, tick);
      h.gameStates.throwExceptionOnSave = false;
      final saves = h.gameStates.saveCallCount;
      final gate = Completer<void>();
      h.matchRepository.updateCompleter = gate;
      await cancel(tester);
      await run(tester, tick);
      await tester.tap(retryButton, warnIfMissed: false);
      await run(tester, tick);
      expect(h.gameStates.saveCallCount, saves);

      gate.complete();
      await run(tester, second);
      expect(find.byType(MatchGamePage), findsNothing);
      expect(h.gameStates.snapshots['match-1'], isNull);
    });

    for (final how in ['pause', 'cancel']) {
      testWidgets('a winning move that lands behind the sheet shows the '
          'result instead of leaving ($how)', (tester) async {
        final h = await open(
          tester,
          players: [oneFromHome('a'), people().last],
          dice: const [1],
          animations: true,
        );
        await h.roll(tester);
        await tester.tap(find.byTooltip('رجوع'));
        await run(tester, second);
        expect(h.provider!.isGameFinished, isTrue);
        if (how == 'pause') {
          await tester.tap(find.text(pauseLabel));
        } else {
          await tester.tap(find.text(cancelLabel));
          await run(tester, tick);
          await tester.tap(find.text('إلغاء المباراة').last);
        }
        await run(tester, second);

        expect(find.byType(MatchGamePage), findsOneWidget);
        expect(find.byType(LudoGameResultOverlay), findsOneWidget);
        expect(find.textContaining('تقدر تكملها'), findsNothing);
        expect(find.text('المباراة اتلغت.'), findsNothing);
      });
    }

    testWidgets('android back while the result is being saved waits for '
        'it', (tester) async {
      final h = await open(
        tester,
        players: [oneFromHome('a'), people().last],
        dice: const [1],
      );
      final gate = Completer<void>();
      h.service.completeCompleter = gate;
      await h.roll(tester);
      await run(tester, second);
      expect(h.provider!.isGameFinished, isTrue);
      expect(h.provider!.isLoading, isTrue);
      await tester.binding.handlePopRoute();
      await run(tester, tick);
      expect(find.byType(MatchGamePage), findsOneWidget);

      gate.complete();
      await run(tester, second);
      expect(find.byType(LudoGameResultOverlay), findsOneWidget);
      await tester.binding.handlePopRoute();
      await run(tester, second);
      expect(find.byType(MatchGamePage), findsNothing);
    });

    for (final how in ['android back', 'the arrow']) {
      testWidgets('$how asks before leaving a result that is not saved', (
        tester,
      ) async {
        final h = await open(
          tester,
          players: [oneFromHome('a'), people().last],
          dice: const [1],
        );
        final result = h.service.completeMatchResult;
        h.service.completeMatchResult = null;
        await h.roll(tester);
        await run(tester, second);
        expect(h.provider!.isGameFinished, isTrue);
        expect(h.provider!.isFinished, isFalse);

        final leave = find.text('الخروج رغم ذلك');
        Future<void> back() async {
          if (how == 'android back') {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.byTooltip('رجوع'));
          }
          await run(tester, second);
        }

        // Asks, and back again only closes the question.
        await back();
        expect(leave, findsOneWidget);
        await tester.binding.handlePopRoute();
        await run(tester, second);
        expect(leave, findsNothing);
        expect(find.byType(MatchGamePage), findsOneWidget);

        // Saving again still fails: the match stays, and can be left.
        final tries = h.service.completeMatchCallCount;
        await back();
        await tester.tap(find.text('إعادة الحفظ'));
        await run(tester, second);
        expect(h.service.completeMatchCallCount, tries + 1);
        expect(find.byType(MatchGamePage), findsOneWidget);
        await back();
        await tester.tap(leave);
        await run(tester, second);
        expect(find.byType(MatchGamePage), findsNothing);

        // Opened again, saving works: one press leaves.
        await tester.tap(find.text('open'));
        await run(tester, second);
        h.service.completeMatchResult = result;
        await back();
        await tester.tap(find.text('إعادة الحفظ'));
        await run(tester, second);
        expect(h.provider!.isFinished, isTrue);
        await back();
        expect(leave, findsNothing);
        expect(find.byType(MatchGamePage), findsNothing);
      });
    }

    for (final saved in [true, false]) {
      testWidgets('reopening after a pause whose time save '
          '${saved ? 'worked' : 'failed'} goes on from the same turn', (
        tester,
      ) async {
        final h = await open(tester, limit: const MatchLimit(minutes: 15));
        await run(tester, const Duration(seconds: 5));
        final writes = h.gameStates.saveCallCount;
        h.gameStates.throwExceptionOnSave = !saved;
        final gate = Completer<void>();
        h.gameStates.saveCompleter = gate;
        await pause(tester);
        await run(tester, tick);
        await tester.tap(h.rollButton, warnIfMissed: false);
        await h.tapToken(tester, 'a-token-0');
        gate.complete();
        await run(tester, second);
        expect(find.byType(MatchGamePage), findsNothing);
        expect(h.gameStates.saveCallCount, writes + 1);
        expect(
          find.textContaining('وقت اللعب الأخير ما اتحفظش'),
          saved ? findsNothing : findsOneWidget,
        );
        if (saved) {
          final last = h.gameStates.snapshots['match-1']!;
          expect(last.record.playSeconds, 5);
          expect(last.turnState.isRolling, isTrue);
        }

        h.gameStates.throwExceptionOnSave = false;
        await tester.tap(find.text('open'));
        await run(tester, tick);
        await h.roll(tester);
        await run(tester, second);
        expect(h.engine.state.players.first.tokens.first.positionInPath, 8);
      });
    }

    testWidgets('a cancel that fails plays the walking move of the computer '
        'once', (tester) async {
      final h = await open(
        tester,
        players: computerFirst(),
        dice: const [5, 2],
        animations: true,
      );
      while (!h.provider!.isBoardAnimating) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final saves = h.gameStates.saveCallCount;
      final gate = Completer<void>();
      h.matchRepository.updateCompleter = gate;
      h.matchRepository.throwOnUpdate = true;
      await cancel(tester);
      await run(tester, const Duration(seconds: 2));
      expect(h.engine.state.players.first.tokens.first.positionInPath, 5);

      gate.complete();
      await run(tester, const Duration(seconds: 5));
      expect(find.text('المباراة اتلغت.'), findsNothing);
      expect(h.engine.state.players.first.tokens.first.positionInPath, 10);
      expect(h.gameStates.saveCallCount, saves + 1);
      expect(h.provider!.canRollDice, isTrue);
    });

    for (final works in [true, false]) {
      testWidgets('a winning move still walking when the cancel '
          '${works ? 'works is not a win' : 'fails wins once'}', (
        tester,
      ) async {
        final h = await open(
          tester,
          players: [oneFromHome('a', step: 51), people().last],
          dice: const [5],
          animations: true,
        );
        await h.roll(tester);
        final gate = Completer<void>();
        h.matchRepository.updateCompleter = gate;
        h.matchRepository.throwOnUpdate = !works;
        await cancel(tester);
        await run(tester, const Duration(seconds: 2));
        expect(h.provider!.isGameFinished, isFalse);

        gate.complete();
        await run(tester, const Duration(seconds: 3));
        expect(h.service.completeMatchCallCount, works ? 0 : 1);
        expect(
          find.text('المباراة اتلغت.'),
          works ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(LudoGameResultOverlay),
          works ? findsNothing : findsOneWidget,
        );
      });
    }

    testWidgets('a cancel that fails with the app hidden saves the play '
        'time', (tester) async {
      final h = await open(tester, limit: const MatchLimit(minutes: 15));
      await run(tester, const Duration(seconds: 5));
      final gate = Completer<void>();
      h.matchRepository.updateCompleter = gate;
      h.matchRepository.throwOnUpdate = true;
      await cancel(tester);
      hideApp(tester);
      gate.complete();
      await tester.idle();
      // The app may be closed now.
      expect(h.gameStates.snapshots['match-1']?.record.playSeconds, 5);
      showApp(tester);
      await run(tester, tick);
      expect(find.byType(MatchGamePage), findsOneWidget);
    });
  });

  testWidgets('a move picked by hand that lands after the time save failed '
      'is played by the retry', (tester) async {
    final h = await open(
      tester,
      players: [
        ludoPlayer('a', 1, LudoPlayerColor.green, onLoop: {0: 5, 1: 20}),
        ludoPlayer('b', 2, LudoPlayerColor.red, onLoop: {0: 5}),
      ],
      dice: const [6, 3],
      limit: const MatchLimit(minutes: 15),
      animations: true,
    );
    for (var i = 0; i < 2; i++) {
      await h.roll(tester);
      await run(tester, const Duration(milliseconds: 400));
    }
    await h.tapToken(tester, 'a-token-1');
    final sixAway = h.provider!.selectedMoveDestinations.entries.firstWhere(
      (entry) => h.provider!.rollValueForMove(entry.value.first) == 6,
    );
    await tester.tapAt(h.cellCenter(tester, sixAway.key));
    await tester.pump();
    expect(h.provider!.isBoardAnimating, isTrue);
    h.gameStates.throwExceptionOnSave = true;
    hideApp(tester);
    await tester.idle();
    showApp(tester);
    await run(tester, const Duration(seconds: 2));
    expect(h.provider!.hasSnapshotSaveError, isTrue);
    expect(h.engine.state.players.first.tokens[1].positionInPath, 20);

    h.gameStates.throwExceptionOnSave = false;
    await tester.tap(retryButton);
    await run(tester, const Duration(seconds: 2));
    expect(h.engine.state.players.first.tokens[1].positionInPath, 26);
    // The 3 is left to play.
    expect(h.provider!.availableRolls.rolls.single.value, 3);
  });

  testWidgets('no token walks while a failed save waits for its retry', (
    tester,
  ) async {
    final h = await open(
      tester,
      players: [
        ludoPlayer('a', 1, LudoPlayerColor.green, onLoop: {0: 5}),
        ludoPlayer('b', 2, LudoPlayerColor.red, onLoop: {0: 5}),
      ],
      dice: const [6, 3],
      limit: const MatchLimit(minutes: 15),
      animations: true,
    );
    for (var i = 0; i < 2; i++) {
      await h.roll(tester);
      await run(tester, const Duration(milliseconds: 400));
    }
    // Only the 6 takes a token out: with the 3 chosen first, the tap
    // selects the token and its only move starts walking.
    await h.provider!.handleAvailableRollTap(2);
    await h.tapToken(tester, 'a-token-1');
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.provider!.isBoardAnimating, isTrue);
    h.gameStates.throwExceptionOnSave = true;
    hideApp(tester);
    await tester.idle();
    showApp(tester);
    await run(tester, const Duration(seconds: 2));
    expect(h.provider!.hasSnapshotSaveError, isTrue);

    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(h.provider!.isBoardAnimating, isFalse);
    }

    h.gameStates.throwExceptionOnSave = false;
    await tester.tap(retryButton);
    await run(tester, const Duration(seconds: 2));
    expect(h.token('a-token-1').isInitial, isFalse);
  });

  for (final ends in [true, false]) {
    testWidgets('withdrawing a player who finished behind the dialog '
        '(match over: $ends) never says to wait', (tester) async {
      final h = await open(
        tester,
        players: [
          oneFromHome('a', step: 51),
          ludoPlayer('b', 2, LudoPlayerColor.red, onLoop: {0: 5}),
          if (!ends) ludoPlayer('c', 3, LudoPlayerColor.blue, onLoop: {0: 5}),
        ],
        dice: const [5],
        animations: true,
      );
      await h.roll(tester);
      await tester.tap(find.byTooltip('رجوع'));
      await run(tester, const Duration(milliseconds: 300));
      await tester.tap(find.textContaining('انسحاب').first);
      await run(tester, const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('withdraw-a')));
      await run(tester, const Duration(seconds: 3));
      expect(h.provider!.isGameFinished, ends);
      await tester.tap(find.byKey(const ValueKey('confirm-withdraw')));
      await run(tester, const Duration(seconds: 1));

      expect(find.textContaining('استنى الحركة'), findsNothing);
      expect(h.engine.state.withdrawnPlayerIds, isEmpty);
      expect(
        find.text('اللاعب ده خلّص خلاص، مينفعش ينسحب.'),
        ends ? findsNothing : findsOneWidget,
      );
    });
  }

  // Decision 08, 2026-12-21: a move already walking when a sheet opens is
  // finished behind it; nothing new starts until the match is back.
  testWidgets('a computer move already walking finishes once behind the '
      'leave sheet, and nothing new starts', (tester) async {
    final h = await open(
      tester,
      players: computerFirst(),
      dice: const [3, 2],
      animations: true,
    );
    // 750ms to think, then it rolls and the only move starts walking.
    while (!h.provider!.isBoardAnimating) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final saves = h.gameStates.saveCallCount;
    await tester.tap(find.byTooltip('رجوع'));
    await run(tester, const Duration(seconds: 6));
    expect(find.text('كمّل اللعب'), findsOneWidget);
    expect(h.engine.state.players.first.tokens.first.positionInPath, 8);
    expect(h.engine.state.currentPlayer.playerId, 'a');
    expect(h.engine.state.turnState.isRolling, isTrue);
    expect(h.gameStates.saveCallCount, saves + 1);
    expect(h.gameStates.snapshots['match-1'], h.engine.state);

    await tester.tap(find.text('كمّل اللعب'));
    await run(tester, const Duration(seconds: 1));
    expect(h.gameStates.saveCallCount, saves + 1);
    expect(h.provider!.canRollDice, isTrue);
  });

  testWidgets('with auto-move off the computer still plays its turn, and the '
      'player taps their only move', (tester) async {
    final h = await open(
      tester,
      players: computerFirst(),
      dice: const [3, 4, 2, 1],
      autoMove: false,
    );
    int step(String id) => h.token('$id-token-0').positionInPath;
    await run(tester, const Duration(seconds: 4));
    expect(step('bot-1'), 8);

    await h.roll(tester);
    await run(tester, const Duration(seconds: 4));
    expect(step('a'), 5);
    await h.tapToken(tester, 'a-token-0');
    await run(tester, const Duration(seconds: 1));
    expect(step('a'), 9);
  });
}
