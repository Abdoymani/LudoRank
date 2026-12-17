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

  List<LudoPlayer> computerFirst() => [
    ludoPlayer('bot-1', 1, LudoPlayerColor.green, onLoop: {0: 5}),
    ludoPlayer('a', 2, LudoPlayerColor.red, onLoop: {0: 5}),
  ];

  /// Opens the match screen on a pushed route (so leaving it really pops,
  /// and the leave message shows on the screen under it).
  Future<MatchScreenHarness> open(
    WidgetTester tester, {
    List<LudoPlayer>? players,
    MatchLimit limit = MatchLimit.none,
    List<int> dice = const [3, 2, 4, 1, 3, 2, 4, 1],
    Duration autoMoveDelay = Duration.zero,
    Duration diceAnimationDuration = Duration.zero,
  }) async {
    final harness = MatchScreenHarness(
      autoMoveDelay: autoMoveDelay,
      diceAnimationDuration: diceAnimationDuration,
    );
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
        const FakeAccessibilityFeatures(disableAnimations: true);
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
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
}
