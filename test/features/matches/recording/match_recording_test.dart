import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart' show AppDatabase;
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/matches/data/data_sources/local/match_dao.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_actions_repository_impl.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_game_state_repository_impl.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_recording.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_actions_repository.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_game_state_repository.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/cancel_match.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_game_provider.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';

import '../../../helpers/seeded_random.dart';
import '../../../helpers/test_app.dart';
import 'recorded_match_driver.dart';

/// Matches are recorded together with their boards, whatever happens to
/// them, on the app's real database.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final app = TestApp();
  late RecordedMatchDriver driver;

  setUp(() async {
    await app.setUp();
    driver = RecordedMatchDriver(app);
  });
  tearDown(app.tearDown);

  Future<LudoGameState?> savedBoard() =>
      sl<MatchGameStateRepository>().loadGameState(driver.matchId);

  /// What is stored of the recording leads exactly to the stored board.
  Future<void> expectInStep({String? reason}) async {
    final recording = (await driver.recording())!;
    expect(recording.endsOn((await savedBoard())!), isTrue, reason: reason);
  }

  Future<({String? board, String? start, int? version})> stored(
    String id,
  ) async {
    final match = await (app.database.select(
      app.database.matches,
    )..where((m) => m.id.equals(id))).getSingle();
    return (
      board: match.gameStateJson,
      start: match.initialStateJson,
      version: match.engineVersion,
    );
  }

  Future<int> countActions(String id) async => (await (app.database.select(
    app.database.matchActions,
  )..where((a) => a.matchId.equals(id))).get()).length;

  group('a whole match replays exactly', () {
    for (final mode in GameMode.values) {
      for (final (people, computers, limit) in [
        (2, 0, MatchLimit.none),
        (1, 3, const MatchLimit(rounds: 8)),
        (3, 0, const MatchLimit(minutes: 2)),
      ]) {
        test(
          '${mode.id}: $people people, $computers computers, '
          '${limit.minutes ?? '-'} min, ${limit.rounds ?? '-'} rounds',
          () async {
            final id = await driver.addMatch(
              people: people,
              computers: computers,
              mode: mode,
              limit: limit,
              startingSeat: people,
            );
            await driver.start(id, seed: mode.index * 10 + people);
            final session = driver.controller.session!;
            final boards = <LudoGameState>[];
            for (var step = 1; !session.isFinished; step++) {
              if (limit.minutes != null) session.engine.addPlayTime(step % 3);
              driver.act();
              boards.add(session.state);
              if (session.isFinished) break;
              await driver.save();
              if (step % 25 == 1) await expectInStep(reason: 'step $step');
              if (step % 40 == 0) await driver.resume();
              if (step % 40 == 0) break;
            }
            // Resumed once: the rest is played on the restored session.
            final rest = driver.controller.session!;
            while (!rest.isFinished) {
              if (limit.minutes != null) rest.engine.addPlayTime(2);
              driver.act();
              boards.add(rest.state);
              await driver.save();
            }

            final recording = (await driver.recording())!;
            expect(recording.replay(), boards);
            expect(recording.endsOn(rest.state), isTrue);
            expect(
              recording.actions.where(
                (a) => a.kind == RecordedActionKind.limitEnd,
              ),
              hasLength(rest.state.endedByLimit ? 1 : 0),
            );
            expect(await savedBoard(), isNull, reason: 'the match is finished');
          },
        );
      }
    }
  });

  test('a withdrawal is recorded, also when it ends the match', () async {
    await driver.start(await driver.addMatch(people: 3), seed: 4);
    final session = driver.controller.session!;
    for (var i = 0; i < 9; i++) {
      driver.act();
      await driver.save();
    }
    driver.controller.withdraw(session, session.matchPlayers[1].playerId);
    await driver.save();
    await expectInStep();
    expect((await driver.rows()).last.kind, 'withdraw');
    expect((await driver.rows()).last.seat, 2);

    driver.controller.withdraw(session, session.matchPlayers[0].playerId);
    expect(session.isFinished, isTrue);
    await driver.save();
    final recording = (await driver.recording())!;
    expect(recording.actions, hasLength(11));
    expect(recording.replay().last, session.state);
  });

  test('play time saved on its own is in the next action', () async {
    await driver.start(
      await driver.addMatch(limit: const MatchLimit(minutes: 5)),
      seed: 1,
    );
    driver.controller.session!.engine.addPlayTime(7);
    driver.act();
    await driver.save();
    driver.controller.session!.engine.addPlayTime(20);
    await driver.save();
    await expectInStep();
    expect(await driver.rows(), hasLength(1));

    await driver.resume();
    driver.controller.session!.engine.addPlayTime(3);
    driver.act();
    await driver.save();
    await expectInStep();
    expect((await driver.rows()).map((r) => r.playSeconds), [7, 23]);
  });

  group('a failed save', () {
    Future<void> failActions() => app.database.customStatement(
      'CREATE TRIGGER no_actions BEFORE INSERT ON match_actions '
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    Future<void> allowActions() =>
        app.database.customStatement('DROP TRIGGER no_actions');

    test('saves neither the board nor the action; the retry saves '
        'both', () async {
      final provider = MatchGameProvider(service: driver.service);
      addTearDown(provider.dispose);
      final id = await driver.addMatch();
      driver.matchId = id;
      final players = await app.database.select(app.database.players).get();
      await provider.startMatch(
        matchId: id,
        playerNames: {for (final p in players) p.id: p.name},
        random: SeededRandom(7),
      );
      await provider.rollDice();
      final boardBefore = (await stored(id)).board;
      final rowsBefore = await driver.rows();
      expect(rowsBefore, hasLength(1));

      await failActions();
      if (provider.canRollDice) {
        await provider.rollDice();
      } else {
        await provider.executeMove(provider.availableMoves.first);
      }
      expect(provider.hasSnapshotSaveError, isTrue);
      expect((await stored(id)).board, boardBefore);
      expect(await driver.rows(), rowsBefore);
      await provider.retrySnapshotSave();
      expect(provider.hasSnapshotSaveError, isTrue, reason: 'still failing');

      await allowActions();
      await provider.retrySnapshotSave();
      expect(provider.hasSnapshotSaveError, isFalse);
      expect(await driver.rows(), hasLength(2));
      expect(await savedBoard(), provider.state);
      await expectInStep();
    });

    test('of the last board: the result saves its action', () async {
      await driver.start(await driver.addMatch(), seed: 2);
      final session = driver.controller.session!;
      while (true) {
        driver.act();
        if (session.isFinished) break;
        await driver.save();
      }
      final before = (await driver.rows()).length;

      // The final board fails (it only guards against a crash), then the
      // result itself, then everything works.
      await app.database.customStatement(
        'CREATE TRIGGER no_board BEFORE UPDATE OF game_state_json ON matches '
        'WHEN NEW.game_state_json IS NOT NULL '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );
      await failActions();
      await expectLater(driver.save(), throwsA(anything));
      expect(await driver.rows(), hasLength(before));

      await allowActions();
      await driver.save();
      expect(await driver.rows(), hasLength(before + 1));
      expect((await driver.recording())!.replay().last, session.state);
      expect((await stored(driver.matchId)).board, isNull);
    });

    test('that was written anyway is not recorded twice', () async {
      await driver.start(await driver.addMatch(), seed: 3);
      driver.act();
      final session = driver.controller.session!;
      final unsaved = session.recorder!.unsaved;
      await sl<MatchActionsRepository>().append(driver.matchId, unsaved);
      await driver.save();
      expect(await driver.rows(), hasLength(1));
      await expectInStep();
    });
  });

  group('the result cannot be saved and the app closes', () {
    for (final boardFails in [false, true]) {
      for (final recorded in [true, false]) {
        test(
          'the points come once${boardFails ? ', the last move is played '
                    'again' : ''} (${recorded ? 'recorded' : 'not recorded'})',
          () async {
            final dir = await Directory.systemTemp.createTemp('result');
            addTearDown(() => dir.delete(recursive: true));
            Future<void> openApp() => app.setUp(
              on: NativeDatabase(
                File('${dir.path}/app.db'),
                setup: AppDatabase.setUpConnection,
              ),
            );
            await app.tearDown();
            await openApp();
            await driver.start(await driver.addMatch(), seed: 2);
            final id = driver.matchId;
            if (!recorded) {
              await sl<MatchActionsRepository>().clear(id);
              await driver.resume();
              expect(driver.controller.session!.recorder, isNull);
            }
            late LudoGameState beforeLastMove;
            while (true) {
              beforeLastMove = driver.controller.session!.state;
              driver.act();
              if (driver.controller.session!.isFinished) break;
              await driver.save();
            }
            final finalBoard = driver.controller.session!.state;

            Future<List<(int?, int)>> places() async => [
              for (final p in await (app.database.select(
                app.database.matchPlayers,
              )..where((p) => p.matchId.equals(id))).get())
                (p.rank, p.points),
            ];
            await app.database.customStatement(
              'CREATE TRIGGER no_result BEFORE UPDATE ON match_players '
              "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
            );
            if (boardFails) {
              await app.database.customStatement(
                'CREATE TRIGGER no_board BEFORE UPDATE OF game_state_json '
                'ON matches WHEN NEW.game_state_json IS NOT NULL '
                "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
              );
            }
            await expectLater(driver.save(), throwsA(anything));

            await app.tearDown();
            await openApp();
            await app.database.customStatement('DROP TRIGGER no_result');
            await app.database.customStatement(
              'DROP TRIGGER IF EXISTS no_board',
            );
            expect(await places(), everyElement((null, 0)));
            await driver.resume();
            final session = driver.controller.session!;
            expect(session.state, boardFails ? beforeLastMove : finalBoard);
            expect(session.recorder, recorded ? isNotNull : isNull);

            while (!session.isFinished) {
              driver.act();
              if (!session.isFinished) await driver.save();
            }
            await driver.save();
            expect(await places(), unorderedEquals([(1, 2), (2, 1)]));
            await expectLater(driver.save(), throwsStateError);
            expect(await places(), unorderedEquals([(1, 2), (2, 1)]));
            if (recorded) {
              expect((await driver.recording())!.replay().last, session.state);
            } else {
              expect(await countActions(id), 0);
            }
          },
        );
      }
    }
  });

  group('cancelling removes the recording', () {
    Future<List<String>> twoMatches() async {
      final ids = <String>[];
      for (var i = 0; i < 2; i++) {
        await driver.start(await driver.addMatch(), seed: i);
        driver.act();
        await driver.save();
        ids.add(driver.matchId);
      }
      return ids;
    }

    Future<void> expectGone(String id) async {
      expect(await stored(id), (board: null, start: null, version: null));
      expect(await countActions(id), 0);
    }

    test('of the match', () async {
      final [cancelled, other] = await twoMatches();
      await sl<CancelMatch>()(cancelled);
      await expectGone(cancelled);
      expect(await countActions(other), 1);
      expect((await stored(other)).start, isNotNull);
    });

    test('of the open matches of a cancelled tournament', () async {
      final [cancelled, other] = await twoMatches();
      final match = await (app.database.select(
        app.database.matches,
      )..where((m) => m.id.equals(cancelled))).getSingle();
      await sl<TournamentManagementService>().cancel(match.tournamentId);
      await expectGone(cancelled);
      expect(await countActions(other), 1);
      expect((await stored(other)).start, isNotNull);
    });

    test('but a finished match of that tournament keeps its own', () async {
      await driver.start(await driver.addMatch(), seed: 5);
      while (!driver.controller.session!.isFinished) {
        driver.act();
        await driver.save();
      }
      final match = await (app.database.select(
        app.database.matches,
      )..where((m) => m.id.equals(driver.matchId))).getSingle();
      await sl<TournamentManagementService>().cancel(match.tournamentId);
      expect(
        (await driver.recording())!.endsOn(driver.controller.session!.state),
        isTrue,
      );
    });
  });

  group('the recording switch', () {
    Future<void> setSwitch(bool on) => sl<AppSettings>().setRecordMatches(on);

    Future<void> play({int? actions}) async {
      for (var i = 0; i != actions; i++) {
        if (driver.controller.session!.isFinished) return;
        driver.act();
        await driver.save();
      }
    }

    test('is off on a new phone', () {
      expect(sl<AppSettings>().recordMatches, isFalse);
    });

    test('off: a new match is played, resumed and finished without a '
        'recording', () async {
      final id = await driver.addMatch();
      await setSwitch(false);
      await driver.start(id, seed: 6);
      await play(actions: 10);
      // Turned on in the middle: this match goes on as it began.
      await setSwitch(true);
      final board = await savedBoard();
      await driver.resume();
      expect(driver.controller.session!.state, board);
      expect(driver.controller.session!.recorder, isNull);
      await play();
      expect(await countActions(id), 0);
      expect(await stored(id), (board: null, start: null, version: null));
      final places = await (app.database.select(
        app.database.matchPlayers,
      )..where((p) => p.matchId.equals(id))).get();
      expect(places.map((p) => p.points), unorderedEquals([2, 1]));
    });

    test('turned off after the start: the match is recorded to its '
        'end', () async {
      await driver.start(await driver.addMatch(), seed: 6);
      await play(actions: 10);
      await setSwitch(false);
      await driver.resume();
      await play();
      expect(
        (await driver.recording())!.replay().last,
        driver.controller.session!.state,
      );
    });
  });

  group('a match that cannot go on being recorded is still played', () {
    /// Plays 10 actions, breaks the recording with [sql], resumes and
    /// plays to the end.
    Future<void> playAfter(List<String> sql) async {
      await driver.start(await driver.addMatch(), seed: 6);
      for (var i = 0; i < 10; i++) {
        driver.act();
        await driver.save();
      }
      final board = await savedBoard();
      for (final statement in sql) {
        await app.database.customStatement(statement);
      }
      await driver.resume();
      final session = driver.controller.session!;
      expect(session.recorder, isNull);
      expect(session.state, board);
      // The next action happens once, is saved, and is there after opening
      // the match again.
      driver.act();
      await driver.save();
      final next = session.state;
      expect(next, isNot(board));
      await driver.resume();
      expect(driver.controller.session!.state, next);
      while (!driver.controller.session!.isFinished) {
        driver.act();
        await driver.save();
      }
      expect(await countActions(driver.matchId), 0);
      expect((await stored(driver.matchId)).start, isNull);
      expect(await driver.recording(), isNull);
    }

    test('it started before matches were recorded', () {
      return playAfter([
        'DELETE FROM match_actions',
        'UPDATE matches SET initial_state_json = NULL, engine_version = NULL',
      ]);
    });
    test('an action is missing', () {
      return playAfter(['DELETE FROM match_actions WHERE seq = 4']);
    });
    test('the last action is missing', () {
      return playAfter(['DELETE FROM match_actions WHERE seq = 10']);
    });
    test('an action was changed', () {
      return playAfter([
        "UPDATE match_actions SET dice = 1 + dice % 6 WHERE kind = 'roll' "
            'AND seq < 9',
      ]);
    });
    test('an action makes no sense', () {
      return playAfter(["UPDATE match_actions SET kind = 'x' WHERE seq = 2"]);
    });
    test('its first board cannot be read', () {
      return playAfter(["UPDATE matches SET initial_state_json = '{'"]);
    });
    test('its first board makes no sense', () {
      return playAfter([
        "UPDATE matches SET initial_state_json = replace(initial_state_json, "
            "'\"currentPlayerIndex\":0', '\"currentPlayerIndex\":9')",
      ]);
    });
    test('its first board already has play time', () {
      return playAfter([
        "UPDATE matches SET initial_state_json = replace(initial_state_json, "
            "'\"playSeconds\":0', '\"playSeconds\":30')",
      ]);
    });
    test('another engine version recorded it', () {
      return playAfter(['UPDATE matches SET engine_version = 2']);
    });
    for (final value in ["'bad'", "x'00'", '1.5', "''", '99']) {
      test('its engine version is $value', () {
        return playAfter(['UPDATE matches SET engine_version = $value']);
      });
    }
    for (final column in ['seq', 'seat', 'dice', 'play_seconds']) {
      test('the $column of an action is text', () {
        return playAfter([
          "UPDATE match_actions SET $column = 'bad' WHERE seq = 3",
        ]);
      });
    }
    test('its seconds add up to more than a number can hold', () {
      return playAfter([
        'UPDATE match_actions SET play_seconds = 9223372036854775807 '
            'WHERE seq = 1',
        'UPDATE match_actions SET play_seconds = 1 WHERE seq = 2',
      ]);
    });
    test('its seconds add up to one more than the match has', () {
      return playAfter([
        'UPDATE match_actions SET play_seconds = 1 WHERE seq = 3',
      ]);
    });
    for (final seat in [2, 4]) {
      test('a roll is from seat $seat, whose turn it was not', () {
        return playAfter([
          "UPDATE match_actions SET seat = $seat WHERE kind = 'roll'",
        ]);
      });
    }
    test('one roll is from the other player', () {
      return playAfter([
        'UPDATE match_actions SET seat = CASE seat WHEN 1 THEN 3 ELSE 1 END '
            "WHERE seq = (SELECT max(seq) FROM match_actions WHERE kind = 'roll')",
      ]);
    });
    test('it says that the limit ended the match', () {
      return playAfter([
        'INSERT INTO match_actions (match_id, seq, kind) '
            "SELECT id, 11, 'limit_end' FROM matches",
      ]);
    });
    test('it says so twice', () {
      return playAfter([
        for (final seq in [11, 12])
          'INSERT INTO match_actions (match_id, seq, kind) '
              "SELECT id, $seq, 'limit_end' FROM matches",
      ]);
    });
    test('it says so in the middle', () {
      return playAfter([
        'UPDATE match_actions SET seq = -seq - 1 WHERE seq > 5',
        'UPDATE match_actions SET seq = -seq WHERE seq < 0',
        'INSERT INTO match_actions (match_id, seq, kind) '
            "SELECT id, 6, 'limit_end' FROM matches",
      ]);
    });
  });

  group('a match that its limit ended', () {
    Future<MatchRecording> play() async {
      await driver.start(
        await driver.addMatch(limit: const MatchLimit(minutes: 1)),
        seed: 6,
      );
      final session = driver.controller.session!;
      while (!session.isFinished) {
        session.engine.addPlayTime(7);
        driver.act();
        await driver.save();
      }
      expect(session.state.endedByLimit, isTrue);
      return (await driver.recording())!;
    }

    bool endsWith(MatchRecording recording, List<RecordedAction> actions) =>
        MatchRecording(
          initialState: recording.initialState,
          engineVersion: recording.engineVersion,
          actions: actions,
        ).endsOn(driver.controller.session!.state);

    test('says so once, at its end', () async {
      final recording = await play();
      final actions = recording.actions;
      final mark = actions.last;
      expect(mark.kind, RecordedActionKind.limitEnd);
      expect(endsWith(recording, actions), isTrue);

      final played = actions.sublist(0, actions.length - 1);
      expect(() => endsWith(recording, played), throwsStateError);
      expect(() => endsWith(recording, [...actions, mark]), throwsStateError);
      expect(
        () => endsWith(recording, [...played.take(3), mark, ...played.skip(3)]),
        throwsStateError,
      );
    });

    test('has exactly the seconds of its actions', () async {
      final recording = await play();
      final state = driver.controller.session!.state;
      final seconds = state.record.playSeconds;
      LudoGameState after(int seconds) =>
          state.copyWith(record: state.record.copyWith(playSeconds: seconds));
      expect(recording.endsOn(after(seconds + 1)), isTrue);
      expect(recording.endsOn(after(seconds - 1)), isFalse);
    });
  });

  group('a recording that does not begin with a new match', () {
    for (final (name, limit) in [
      ('ended by its limit', const MatchLimit(rounds: 8)),
      ('ended by a winner', MatchLimit.none),
    ]) {
      test('but on its last board ($name) is dropped', () async {
        await driver.start(await driver.addMatch(limit: limit), seed: 6);
        final first = driver.controller.session!.state;
        while (true) {
          driver.act();
          if (driver.controller.session!.isFinished) break;
          await driver.save();
        }
        // The result was not saved: the match opens again on its last board.
        await driver.service.saveFinalSnapshot(
          session: driver.controller.session!,
        );
        final last = driver.controller.session!.state;
        expect(last.endedByLimit, !limit.isNone);
        expect(last.record.playSeconds, 0);
        expect((await driver.recording())!.endsOn(last), isTrue);

        MatchRecording from(
          LudoGameState board,
          List<RecordedAction> actions,
        ) => MatchRecording(
          initialState: board,
          engineVersion: LudoGameEngine.engineVersion,
          actions: actions,
        );
        final mark = RecordedAction(kind: RecordedActionKind.limitEnd);
        for (final actions in [
          <RecordedAction>[],
          [mark],
        ]) {
          expect(() => from(last, actions).endsOn(last), throwsStateError);
        }
        expect(() => from(first, [mark]).endsOn(first), throwsStateError);
        final emptied = last.copyWith(record: MatchRecord.empty);
        expect(() => from(emptied, const []).endsOn(emptied), throwsStateError);
        // Before the first roll nothing has happened: that is healthy.
        expect(from(first, const []).endsOn(first), isTrue);

        await app.database.customStatement('DELETE FROM match_actions');
        await app.database.customStatement(
          'UPDATE matches SET initial_state_json = game_state_json',
        );
        await driver.resume();
        expect(driver.controller.session!.state, last);
        expect(driver.controller.session!.recorder, isNull);
        await driver.save();
        expect((await stored(driver.matchId)).start, isNull);
      });
    }

    test('but in its middle is dropped, and the match goes on', () async {
      await driver.start(await driver.addMatch(), seed: 6);
      for (var i = 0; i < 10; i++) {
        driver.act();
        await driver.save();
      }
      await app.database.customStatement('DELETE FROM match_actions');
      await app.database.customStatement(
        'UPDATE matches SET initial_state_json = game_state_json',
      );
      await driver.resume();
      expect(driver.controller.session!.recorder, isNull);
      driver.act();
      await driver.save();
      expect(await savedBoard(), driver.controller.session!.state);
    });

    test('is not one opened again before its first roll', () async {
      await driver.start(await driver.addMatch(), seed: 6);
      await driver.resume();
      expect(driver.controller.session!.recorder, isNotNull);
      driver.act();
      await driver.save();
      await expectInStep();
    });
  });

  group('a recording is not read when', () {
    Future<void> expectUnreadable(String change) async {
      await driver.start(await driver.addMatch(), seed: 6);
      for (var i = 0; i < 4; i++) {
        driver.act();
        await driver.save();
      }
      expect((await driver.rows()).map((r) => r.kind).toSet(), {
        'roll',
        'move',
      });
      await app.database.customStatement('UPDATE match_actions SET $change');
      await expectLater(driver.recording(), throwsFormatException);
    }

    for (final change in [
      "kind = 'jump'",
      "dice = 7 WHERE kind = 'roll'",
      "dice = NULL WHERE kind = 'roll'",
      "dice = 3 WHERE kind = 'move'",
      'seat = 5',
      'seat = NULL',
      'play_seconds = -1',
      "move = NULL WHERE kind = 'move'",
      "move = '[4,1]' WHERE kind = 'move'",
      "move = '[0,1,7]' WHERE kind = 'move'",
      "move = 'nonsense' WHERE kind = 'move'",
      "kind = 'limit_end' WHERE kind = 'roll'",
      'seq = 9 WHERE seq = 4',
    ]) {
      test(change, () => expectUnreadable(change));
    }
  });

  for (final kind in ['.db', 'JSON']) {
    test('one broken recording never stops a $kind backup from coming back, '
        'nor its match, nor the recording of another', () async {
      final boards = <String, LudoGameState?>{};
      Future<String> play() async {
        await driver.start(await driver.addMatch(), seed: 6);
        for (var i = 0; i < 6; i++) {
          driver.act();
          await driver.save();
        }
        boards[driver.matchId] = await savedBoard();
        return driver.matchId;
      }

      final healthy = await play();
      final wrongDice = await play();
      final lateStart = await play();
      for (final sql in [
        "UPDATE match_actions SET dice = 9 WHERE kind = 'roll' "
            "AND match_id = '$wrongDice'",
        "DELETE FROM match_actions WHERE match_id = '$lateStart'",
        'UPDATE matches SET initial_state_json = game_state_json '
            "WHERE id = '$lateStart'",
      ]) {
        await app.database.customStatement(sql);
      }
      final dir = await Directory.systemTemp.createTemp('recording');
      addTearDown(() => dir.delete(recursive: true));
      final files = await DataExportService(
        database: app.database,
        waitForPendingSaves: () async {},
        outputDirectory: () async => dir,
        now: () => DateTime(2026),
      ).export();
      final restore = BackupRestoreService(
        database: app.database,
        waitForPendingSaves: () async {},
        stagingDirectory: () async => dir,
        safetyDirectory: () async => dir,
      );
      await app.database.customStatement('DELETE FROM match_actions');
      await app.database.customStatement(
        'UPDATE matches SET game_state_json = NULL, initial_state_json = NULL',
      );
      await restore.apply(
        await restore.inspect(
          kind == 'JSON' ? files.jsonFile : files.databaseFile,
        ),
      );
      for (final MapEntry(key: id, value: board) in boards.entries) {
        driver.matchId = id;
        await driver.resume();
        final session = driver.controller.session!;
        expect(session.state, board);
        expect(session.recorder, id == healthy ? isNotNull : isNull);
        driver.act();
        await driver.save();
        expect(await savedBoard(), session.state);
      }
    });
  }

  test('who moved: a tap, auto-move or the computer', () async {
    final provider = MatchGameProvider(service: driver.service);
    addTearDown(provider.dispose);
    final id = await driver.addMatch(mode: GameMode.classic);
    driver.matchId = id;
    final players = await app.database.select(app.database.players).get();
    await provider.startMatch(
      matchId: id,
      playerNames: {for (final p in players) p.id: p.name},
      random: SeededRandom(11),
    );
    final expected = <bool>[];
    while (expected.where((a) => a).length < 3 ||
        expected.where((a) => !a).length < 3) {
      if (provider.canRollDice) {
        await provider.rollDice();
        continue;
      }
      final offered = provider.pendingAutoMove;
      if (offered != null) {
        expected.add(true);
        await provider.executePendingAutoMove();
      } else {
        // A person taps a token, and a die if asked to.
        final token = provider.currentPlayer!.tokens.firstWhere(
          (t) => provider.availableMoves.any((m) => _moves(m, t.id)),
        );
        await provider.handleTokenTap(token);
        if (provider.pendingAutoMove == null) {
          await provider.handleAvailableRollTap(
            provider.selectableRolls.rolls.first.sequence,
          );
        }
        expected.add(false);
        await provider.executePendingAutoMove();
      }
    }
    final rows = await driver.rows();
    expect(rows.where((r) => r.kind == 'move').map((r) => r.automatic), [
      ...expected,
    ]);
    expect(rows.where((r) => r.kind == 'roll' && r.automatic), isEmpty);
    await expectInStep();
  });

  test('the auto-move switch turned between actions, and while a roll is '
      'saved, loses no turn and repeats none', () async {
    var on = true;
    final provider = MatchGameProvider(
      service: driver.service,
      isAutoMoveOn: () => on,
    );
    addTearDown(provider.dispose);
    final id = driver.matchId = await driver.addMatch();
    final players = await app.database.select(app.database.players).get();
    await provider.startMatch(
      matchId: id,
      playerNames: {for (final p in players) p.id: p.name},
      random: SeededRandom(11),
    );
    final byItself = <bool>[];
    var done = 0;
    while (!provider.isGameFinished) {
      final before = provider.state!;
      on = !on; // Between two actions.
      if (provider.canRollDice) {
        final roll = provider.rollDice();
        on = !on; // While the roll is being saved.
        await roll;
      } else if (provider.pendingAutoMove != null) {
        byItself.add(true);
        await provider.executePendingAutoMove();
      } else {
        byItself.add(false);
        await provider.executeMove(provider.availableMoves.first);
      }
      done++;
      expect(provider.state, isNot(before));
      expect(await countActions(id), done);
    }
    expect(byItself.toSet(), {true, false});
    expect((await driver.recording())!.replay().last, provider.state);
  });

  test('the computer: its rolls and moves are automatic', () async {
    await driver.start(await driver.addMatch(people: 1, computers: 1), seed: 9);
    for (var i = 0; i < 40; i++) {
      driver.act();
      await driver.save();
    }
    final rows = await driver.rows();
    expect(rows.map((r) => r.seat).toSet(), {1, 2});
    for (final row in rows) {
      expect(row.automatic, row.seat == 2, reason: 'action ${row.seq}');
    }
  });

  test('the phone dies at any moment: the recording and the board always '
      'agree', () async {
    final dir = await Directory.systemTemp.createTemp('recording');
    addTearDown(() => dir.delete(recursive: true));
    final live = File('${dir.path}/live.db');
    await app.tearDown();
    await app.setUp(
      on: NativeDatabase(live, setup: AppDatabase.setUpConnection),
    );
    await app.database.customStatement('PRAGMA wal_autocheckpoint = 0');

    final id = await driver.addMatch(limit: const MatchLimit(minutes: 3));
    await app.database.checkpointWal();
    await driver.start(id, seed: 12);
    for (var i = 0; i < 14; i++) {
      driver.controller.session!.engine.addPlayTime(2);
      driver.act();
      await driver.save();
    }

    // Every prefix of the write-ahead log is what a power cut could leave.
    final main = live.readAsBytesSync();
    final wal = File('${live.path}-wal').readAsBytesSync();
    const header = 32, frame = 24 + 4096;
    final frames = (wal.length - header) ~/ frame;
    expect(frames, greaterThan(28));
    final seen = <int>{};
    for (var kept = 0; kept <= frames; kept++) {
      final file = File('${dir.path}/cut$kept.db')..writeAsBytesSync(main);
      File(
        '${file.path}-wal',
      ).writeAsBytesSync(wal.sublist(0, header + kept * frame));
      final database = AppDatabase.forTesting(
        NativeDatabase(file, setup: AppDatabase.setUpConnection),
      );
      final match = await (database.select(
        database.matches,
      )..where((m) => m.id.equals(id))).getSingle();
      final recording = await MatchActionsRepositoryImpl(database).load(id);
      if (match.status == 'pending') {
        expect(recording, isNull, reason: 'cut after frame $kept');
      } else {
        final board = await _boardOf(database, id);
        expect(
          recording!.endsOn(board),
          isTrue,
          reason: 'cut after frame $kept',
        );
        seen.add(recording.actions.length);
      }
      await database.close();
    }
    expect(seen, {for (var i = 0; i <= 14; i++) i});
  });
}

bool _moves(MoveOption move, String tokenId) => switch (move) {
  MoveToken(tokenId: final id) || ExitToken(tokenId: final id) => id == tokenId,
};

Future<LudoGameState> _boardOf(AppDatabase database, String matchId) async =>
    (await MatchGameStateRepositoryImpl(
      MatchDao(database),
    ).loadGameState(matchId))!;
