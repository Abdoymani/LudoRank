import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state_json_codec.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

import '../../helpers/seeded_random.dart';

/// The engine's safety net: whole games played with fixed dice and fixed
/// choices, every step written down and hashed (SHA-256), compared with
/// the hashes in `test/fixtures/engine_fingerprints.json`.
///
/// Every roll, every list of legal moves, the move played and the full
/// saved state (the same JSON the app stores) after each step go into the
/// hash, then the result. So a change anywhere in the engine that makes
/// even one game play out differently fails here, and a refactor that
/// only moves code leaves every hash as it is.
///
/// A hash may only change on purpose (a rule change). Then: regenerate
/// with
///   UPDATE_ENGINE_FINGERPRINTS=1 flutter test test/features/ludo_game/engine_fingerprint_test.dart
/// after raising [LudoGameEngine.engineVersion] (docs/08_Decisions.md,
/// "Engine version"): regenerating refuses changed games under the old
/// version, refuses a lower version, and after a version change refuses
/// a partial run (--plain-name), since every group gets the new version.
/// Under the same version, --plain-name regenerates a few groups and
/// keeps the others.
void main() {
  final fixture = File('test/fixtures/engine_fingerprints.json');
  final update = Platform.environment['UPDATE_ENGINE_FINGERPRINTS'] == '1';
  final actual = <String, String>{};

  final previous = fixture.existsSync()
      ? (jsonDecode(fixture.readAsStringSync()) as Map<String, dynamic>)
            .cast<String, String>()
      : const <String, String>{};
  final expected = update ? const <String, String>{} : previous;
  const versionKey = 'engineVersion';
  final version = '${LudoGameEngine.engineVersion}';

  test('the fingerprints are from this engine version', () {
    if (update) return;
    expect(
      previous[versionKey],
      version,
      reason:
          'LudoGameEngine.engineVersion changed: regenerate the fingerprints '
          '(see this file\'s doc comment)',
    );
  });

  void check(String key, String hash) {
    actual[key] = hash;
    if (update) return;
    expect(
      expected[key],
      isNotNull,
      reason: '$key has no fingerprint yet (see this file\'s doc comment)',
    );
    expect(
      hash,
      expected[key],
      reason:
          '$key: these games now play out differently. If that is not a '
          'rule change made on purpose, the engine changed behaviour.',
    );
  }

  final rulesSets = <String, GameRules>{
    for (final mode in GameMode.values) mode.id: mode.rules,
    // Old Hunter matches saved before the rule change still resume.
    'hunter_v1': GameRules.hunterV1,
  };

  for (final MapEntry(key: name, value: rules) in rulesSets.entries) {
    for (final count in [2, 3, 4]) {
      test('$name, $count players: 100 random games', () {
        check(
          'random/$name/$count',
          _groupHash([
            for (var seed = 0; seed < 100; seed++)
              _playGame(rules: rules, count: count, seed: seed),
          ]),
        );
      });

      test('$name, $count players: limits, play time, withdrawals', () {
        final seen = <String, int>{};
        check(
          'events/$name/$count',
          _groupHash([
            for (var seed = 0; seed < 60; seed++)
              _playGame(
                rules: rules,
                count: count,
                seed: seed,
                events: true,
                seen: seen,
              ),
          ]),
        );
        // Checked apart from the fingerprint: these games really end on a
        // limit and really have people withdrawing.
        expect(seen['limit'] ?? 0, greaterThanOrEqualTo(20), reason: '$seen');
        expect(
          seen['withdraw'] ?? 0,
          greaterThanOrEqualTo(15),
          reason: '$seen',
        );
        if (count == 2) {
          // With two players a withdrawal ends the match.
          expect(
            seen['ended by withdraw'] ?? 0,
            greaterThanOrEqualTo(15),
            reason: '$seen',
          );
        }
      });

      test('$name, $count players: computer players', () {
        check(
          'bot/$name/$count',
          _groupHash([
            for (var seed = 0; seed < 8; seed++)
              _playGame(rules: rules, count: count, seed: seed, bots: true),
          ]),
        );
      });
    }
  }

  tearDownAll(() {
    if (!update) return;
    // A game that now plays out differently needs a new engine version.
    final changed = [
      for (final MapEntry(:key, :value) in actual.entries)
        if (previous.containsKey(key) && previous[key] != value) key,
    ];
    final stored = int.tryParse(previous[versionKey] ?? '');
    if (stored != null && LudoGameEngine.engineVersion < stored) {
      throw StateError(
        'LudoGameEngine.engineVersion is $version but the fingerprints are '
        'from version $stored: the version never goes down. Nothing was '
        'written.',
      );
    }
    if (stored != null && stored != LudoGameEngine.engineVersion) {
      // A new version stamps every group, so every group must be new.
      final missing = [
        for (final key in previous.keys)
          if (key != versionKey && !actual.containsKey(key)) key,
      ];
      if (missing.isNotEmpty) {
        throw StateError(
          'engineVersion went from $stored to $version: regenerate every '
          'group (no --plain-name). Not run: ${missing.join(', ')}. '
          'Nothing was written.',
        );
      }
    }
    if (changed.isNotEmpty && previous[versionKey] == version) {
      throw StateError(
        'Fingerprints changed (${changed.join(', ')}) but '
        'LudoGameEngine.engineVersion is still $version: raise it '
        '(docs/08_Decisions.md, "Engine version"). Nothing was written.',
      );
    }
    // Merged into the old file, so regenerating a few groups
    // (--plain-name) keeps the others.
    final merged = {...previous, ...actual, versionKey: version};
    final sorted = Map.fromEntries(
      merged.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
    fixture
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(sorted)}\n',
      );
  });
}

String _groupHash(List<String> games) =>
    sha256.convert(utf8.encode(games.join('\n'))).toString();

/// Plays one whole game and returns the SHA-256 of everything that
/// happened in it.
///
/// [events]: also a round or minutes limit (by seed), play time added
/// every turn, and one person withdrawing part way.
/// [bots]: every seat but the first is a computer player choosing with
/// [LudoBot] (the first chooses at random).
String _playGame({
  required GameRules rules,
  required int count,
  required int seed,
  bool events = false,
  bool bots = false,
  Map<String, int>? seen,
}) {
  void tally(String what) {
    if (seen != null) seen[what] = (seen[what] ?? 0) + 1;
  }

  final options = SeatColors.choices(count);
  final colors = options[seed % options.length];
  final players = [
    for (var i = 0; i < count; i++)
      _player(bots && i > 0 ? BotPlayers.idOf(i) : 'p$i', i + 1, colors[i]),
  ];

  final limit = !events
      ? MatchLimit.none
      : switch (seed % 3) {
          0 => MatchLimit.none,
          1 => MatchLimit(rounds: 4 + seed % 5),
          _ => MatchLimit(minutes: 2 + seed % 3),
        };

  final choice = SeededRandom(seed);
  final engine = LudoGameEngine(
    initialState: LudoGameState.initial(
      players: players,
      rules: rules,
      limit: limit,
      startingSeat: 1 + seed % count,
    ),
    random: SeededRandom(seed * 7 + 1),
  );

  final log = StringBuffer();
  void write(Object? line) => log
    ..write(line)
    ..write('\n');

  write(LudoGameStateJsonCodec.encode(engine.startGame()));

  // One person withdraws once, part way through (events only).
  final withdrawAt = events && seed.isOdd ? 20 + seed % 40 : -1;
  const bot = LudoBot();

  var actions = 0;
  while (!engine.isFinished) {
    actions++;
    if (actions > 100000) fail('seed $seed never ends');

    if (actions == withdrawAt) {
      final candidates = [
        for (final p in engine.state.players)
          if (engine.canWithdraw(p.playerId)) p.playerId,
      ];
      if (candidates.isNotEmpty) {
        final who = candidates[choice.nextInt(candidates.length)];
        write('withdraw $who');
        tally('withdraw');
        engine.withdraw(who);
        if (engine.isFinished) tally('ended by withdraw');
        write(LudoGameStateJsonCodec.encode(engine.state));
        continue;
      }
    }

    if (events && engine.state.turnState.rolls.isEmpty) {
      final seconds = 5 + choice.nextInt(20);
      write('time $seconds');
      engine.addPlayTime(seconds);
    }

    final phase = engine.state.turnState.phase;
    if (phase == TurnPhase.rolling) {
      final moves = engine.rollDice();
      write('roll ${engine.lastRolledValue} -> ${_keys(moves)}');
    } else {
      final moves = engine.getValidMoves();
      write('moves ${_keys(moves)}');
      final mover = engine.currentPlayer.playerId;
      final move = bots && BotPlayers.isBot(mover)
          ? bot.chooseMove(engine.state)
          : moves[choice.nextInt(moves.length)];
      write('play $mover ${_key(move)} -> ${engine.getMoveDestination(move)}');
      engine.executeMove(move);
    }
    write(LudoGameStateJsonCodec.encode(engine.state));
  }

  if (engine.state.endedByLimit) tally('limit');
  final result = engine.getResult();
  write('finished ${result.isFinished}');
  for (final p in result.players) {
    write(
      'result ${p.playerId} rank ${p.rank} finished ${p.finished} '
      'withdrawn ${p.withdrawn}',
    );
  }

  return sha256.convert(utf8.encode(log.toString())).toString();
}

String _keys(List<MoveOption> moves) =>
    (moves.map(_key).toList()..sort()).join(',');

String _key(MoveOption move) => switch (move) {
  MoveToken() => 'move ${move.tokenId} ${move.steps} #${move.rollSequence}',
  ExitToken() => 'exit ${move.tokenId} #${move.rollSequence}',
};

LudoPlayer _player(String id, int seat, LudoPlayerColor color) => LudoPlayer(
  id: id,
  playerId: id,
  name: id,
  color: color,
  seat: seat,
  isBot: BotPlayers.isBot(id),
  tokens: List.generate(
    4,
    (i) => LudoToken(
      id: '$id-token-$i',
      playerId: id,
      tokenIndex: i,
      position: const Position(row: 0, column: 0),
      positionInPath: -1,
      state: LudoTokenState.initial,
    ),
  ),
);
