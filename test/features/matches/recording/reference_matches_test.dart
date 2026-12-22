import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/backup/data/match_actions_json.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state_json_codec.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_actions_repository_impl.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_recording.dart';

import '../../../helpers/test_app.dart';
import 'recorded_match_driver.dart';

/// Matches recorded once and kept as they were stored
/// (`test/fixtures/recorded_matches/`). Whatever changes later in the engine
/// or in how a recording is read, they must replay to the same final board:
/// people's recorded matches depend on it.
///
/// A file that exists is never written again. If one fails, the change broke
/// old recordings: fix the change. Only a new LudoGameEngine.engineVersion
/// (a rule changed on purpose) replaces them: delete the files, then
///   UPDATE_RECORDED_MATCHES=1 flutter test test/features/matches/recording/reference_matches_test.dart
/// (the same command adds the file of a new game mode).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const matches = <String, _Setup>{
    'fast_two_people': (mode: GameMode.fast, people: 2, computers: 0),
    'classic_computers': (mode: GameMode.classic, people: 1, computers: 2),
    'two_tokens_withdrawal': (
      mode: GameMode.twoTokens,
      people: 4,
      computers: 0,
    ),
    'hunter_time_limit': (mode: GameMode.hunter, people: 3, computers: 0),
  };

  test('every game mode has one', () {
    expect({for (final m in matches.values) m.mode}, GameMode.values.toSet());
  });

  for (final MapEntry(key: name, value: setup) in matches.entries) {
    test(name, () async {
      final file = File('test/fixtures/recorded_matches/$name.json');
      if (!file.existsSync() &&
          Platform.environment['UPDATE_RECORDED_MATCHES'] == '1') {
        file
          ..createSync(recursive: true)
          ..writeAsStringSync(await _record(name, setup));
      }
      expect(file.existsSync(), isTrue, reason: 'see this file\'s doc comment');

      final stored =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(stored['engineVersion'], LudoGameEngine.engineVersion);
      final recording = MatchRecording(
        initialState: LudoGameStateJsonCodec.decode(
          stored['initialState'] as String,
        ),
        engineVersion: stored['engineVersion'] as int,
        actions: MatchActionsRepositoryImpl.actionsOf(
          MatchActionsJson.decode(stored['recording'] as Map<String, dynamic>),
        ),
      );
      final last = LudoGameStateJsonCodec.decode(
        stored['finalState'] as String,
      );
      expect(last.isFinished, isTrue);
      expect(recording.replay().last, last);
      expect(
        recording.actions.any((a) => a.kind == RecordedActionKind.withdraw),
        name.contains('withdrawal'),
      );
      expect(last.endedByLimit, name.contains('limit'));
    });
  }
}

typedef _Setup = ({GameMode mode, int people, int computers});

Future<String> _record(String name, _Setup setup) async {
  final app = TestApp();
  await app.setUp();
  final driver = RecordedMatchDriver(app);
  await driver.start(
    await driver.addMatch(
      people: setup.people,
      computers: setup.computers,
      mode: setup.mode,
      limit: name.contains('limit')
          ? const MatchLimit(minutes: 5)
          : MatchLimit.none,
      startingSeat: 2,
    ),
    seed: 2026,
  );
  final session = driver.controller.session!;
  for (var step = 1; !session.isFinished; step++) {
    if (step == 30 && name.contains('withdrawal')) {
      driver.controller.withdraw(session, session.matchPlayers[2].playerId);
    } else {
      if (name.contains('limit')) session.engine.addPlayTime(1 + step % 4);
      driver.act();
    }
    await driver.save();
  }
  final match = await app.database.matchDao.getMatchById(driver.matchId);
  final [recording] = MatchActionsJson.encode(await driver.rows());
  await app.tearDown();
  return '${const JsonEncoder.withIndent(' ').convert({'engineVersion': match!.engineVersion, 'initialState': match.initialStateJson, 'finalState': LudoGameStateJsonCodec.encode(session.state)}).replaceFirst(RegExp(r'\n}$'), '')},\n "recording": ${jsonEncode(recording)}\n}\n';
}
