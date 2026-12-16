import 'dart:io';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state_json_codec.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_session.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_game_provider.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

import '../../../../helpers/seeded_random.dart';

import '../../domain/services/match_game_service_test.dart'
    show
        FakeMatchRepository,
        FakeMatchPlayerRepository,
        FakeMatchGameStateRepository;
import 'match_game_provider_test.dart' show FakeMatchGameService;

/// The match screen's safety net: whole matches driven through
/// [MatchGameProvider] in fake time, with everything it does written to a
/// script (each notification with what the screen would read, each sound,
/// each save, the time it happened), compared with
/// `test/fixtures/provider_scripts/<name>.txt`.
///
/// It pins the timers (dice animation, auto move, the computer's turn,
/// the clock), the save chain and the order of it all, so splitting the
/// provider must leave every script as it is.
///
/// A script may only change on purpose. Then regenerate with
///   UPDATE_PROVIDER_SCRIPTS=1 flutter test test/features/matches/presentation/providers/match_game_provider_script_test.dart
/// and read the diff.
void main() {
  scriptTest('two people play a full match', (s) {
    s.start(_session(GameMode.fast, ['a', 'b'], dice: SeededRandom(3)));
    s.play(until: (p) => p.isFinished);
    expect(s.provider.endedByLimit, isFalse, reason: 'someone won');
  });

  scriptTest('a save fails, the board waits, retry goes on', (s) {
    s.start(_session(GameMode.classic, ['a', 'b'], dice: SeededRandom(5)));
    s.play(actions: 6);
    s.log('-- saves start failing');
    s.states.throwExceptionOnSave = true;
    // The failed save blocks the next roll: nothing more happens.
    final whileFailing = s.play(actions: 2, maxSteps: 30, mayStop: true);
    expect(s.provider.hasSnapshotSaveError, isTrue, reason: 'save failed');
    expect(s.provider.isSnapshotSaveBlocked, isTrue);
    expect(s.provider.canRollDice, isFalse);
    expect(s.provider.canExecuteMove, isFalse);
    expect(whileFailing, lessThan(2), reason: 'play stopped at the failure');
    final stuckAt = s.provider.state;
    s.log('-- saves work again, retry');
    s.states.throwExceptionOnSave = false;
    s.async.run((_) => s.provider.retrySnapshotSave());
    s.settle();
    expect(s.provider.hasSnapshotSaveError, isFalse, reason: 'retry saved');
    expect(s.provider.isSnapshotSaveBlocked, isFalse);
    expect(s.provider.state, same(stuckAt), reason: 'nothing was lost');
    // play() fails unless all 10 taps happen: play goes on.
    s.play(actions: 10);
    expect(s.provider.hasSnapshotSaveError, isFalse);
  });

  scriptTest('the time runs out', (s) {
    s.start(
      _session(
        GameMode.classic,
        ['a', 'b', 'c'],
        dice: SeededRandom(8),
        limit: const MatchLimit(minutes: 1),
      ),
    );
    s.play(until: (p) => p.isFinished, stepMs: 1000);
    expect(s.provider.endedByLimit, isTrue, reason: 'the time ran out');
  });

  scriptTest('a player withdraws', (s) {
    s.start(
      _session(GameMode.twoTokens, ['a', 'b', 'c'], dice: SeededRandom(13)),
    );
    s.play(actions: 12);
    // A person can withdraw only while the dice and the board are still:
    // wait for that, as the page does, and check it really happened.
    s.waitUntilInputUnlocked();
    s.log('-- b withdraws');
    bool? withdrew;
    s.async.run((_) async => withdrew = await s.provider.withdrawPlayer('b'));
    s.settle();
    expect(withdrew, isTrue);
    expect(s.provider.state!.withdrawnPlayerIds, contains('b'));
    s.play(actions: 12);
    final after = s.lines.skipWhile((l) => !l.endsWith('-- b withdraws'));
    expect(
      after.where((l) => l.contains('turn b ')),
      isEmpty,
      reason: 'b withdrew: b has no more turns',
    );
    expect(after.where((l) => l.contains('turn ')), isNotEmpty);
  });

  scriptTest('a paused match is resumed', (s) {
    final paused = _session(
      GameMode.hunter,
      ['a', BotPlayers.idOf(1)],
      dice: SeededRandom(21),
      limit: const MatchLimit(minutes: 3),
    );
    // Played before the screen opens: what was saved when it was left
    // (partway through a turn, with play time already counted).
    final engine = paused.engine;
    final choice = SeededRandom(1);
    for (var i = 0; i < 41 && !engine.isFinished; i++) {
      if (i % 4 == 0) engine.addPlayTime(9);
      if (engine.state.turnState.phase == TurnPhase.rolling) {
        engine.rollDice();
      } else {
        final moves = engine.getValidMoves();
        engine.executeMove(moves[choice.nextInt(moves.length)]);
      }
    }
    // Read back from the saved JSON, as the app does.
    final saved = LudoGameStateJsonCodec.decode(
      LudoGameStateJsonCodec.encode(engine.state),
    );
    s.log(
      '-- resumed at turn ${saved.record.turns}, ${saved.record.playSeconds}s',
    );
    s.service.resumeSession = MatchGameSession(
      match: paused.match,
      matchPlayers: paused.matchPlayers,
      engine: LudoGameEngine(initialState: saved, random: SeededRandom(22)),
    );
    s.async.run((_) => s.provider.resumeMatch(matchId: paused.match.id));
    s.settle();
    // It goes on exactly where it was saved.
    expect(s.provider.state, saved);
    s.showScreen();
    s.play(actions: 16);
    expect(
      s.provider.state!.record.playSeconds,
      greaterThanOrEqualTo(saved.record.playSeconds),
    );
    expect(
      s.provider.state!.record.turns,
      greaterThan(saved.record.turns),
      reason: 'play went on',
    );
  });

  scriptTest('the computer plays its turns', (s) {
    s.start(
      _session(GameMode.fast, [
        'a',
        BotPlayers.idOf(1),
      ], dice: SeededRandom(34)),
    );
    // Only people may withdraw; the card knows who is the computer.
    expect(s.provider.withdrawablePlayers.map((p) => p.playerId), ['a']);
    expect(s.provider.players.map((p) => p.isBot), [false, true]);
    s.play(until: (p) => p.isFinished, maxSteps: 4000);
    expect(
      s.lines.where((l) => l.contains('plays ${BotPlayers.idOf(1)}-token')),
      isNotEmpty,
      reason: 'the computer moved its tokens',
    );
  });

  scriptTest('the match ends on a roll with no move', (s) {
    // Classic, nobody out yet, no six: every roll has no move, and the
    // round limit is reached by the second player's roll.
    s.start(
      _session(
        GameMode.classic,
        ['a', 'b'],
        dice: _NoSix(),
        limit: const MatchLimit(rounds: 1),
      ),
    );
    s.play(until: (p) => p.isFinished);
    expect(s.provider.endedByLimit, isTrue, reason: 'the round limit');
  });
}

/// One scripted match. [body] drives it; the script is compared with (or,
/// when regenerating, written to) its fixture file.
void scriptTest(String name, void Function(Script s) body) {
  test(name, () {
    final fixture = File(
      'test/fixtures/provider_scripts/'
      '${name.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}.txt',
    );
    final script = Script();
    fakeAsync((async) {
      script.async = async;
      script.init();
      body(script);
      script.finish();
    });

    final text = script.text;
    if (Platform.environment['UPDATE_PROVIDER_SCRIPTS'] == '1') {
      fixture
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      return;
    }
    expect(
      fixture.existsSync(),
      isTrue,
      reason: '${fixture.path} missing (see this file\'s doc comment)',
    );
    expect(
      text,
      fixture.readAsStringSync(),
      reason: 'the match screen now behaves differently in "$name"',
    );
  });
}

class Script {
  late FakeAsync async;
  late RecordingStates states;
  late FakeMatchGameService service;
  late MatchGameProvider provider;

  final _lines = <String>[];
  final _choice = SeededRandom(99);
  String? _last;

  String get text => '${_lines.join('\n')}\n';
  List<String> get lines => List.unmodifiable(_lines);

  void log(String line) =>
      _lines.add('${async.elapsed.inMilliseconds.toString().padLeft(7)} $line');

  void init() {
    states = RecordingStates(this);
    service = FakeMatchGameService(
      matchRepository: FakeMatchRepository(),
      matchPlayerRepository: FakeMatchPlayerRepository(),
      gameStateRepository: states,
    );
    provider = MatchGameProvider(
      service: service,
      sounds: RecordingSounds(this),
      autoMoveDelay: const Duration(milliseconds: 450),
      diceAnimationDuration: const Duration(milliseconds: 700),
    );
    provider.addListener(() {
      final now = _describe(provider);
      // Several notifications that show the same thing still count.
      log(now == _last ? 'notify (same)' : 'notify $now');
      _last = now;
    });
  }

  void start(MatchGameSession session) {
    service.startSession = session;
    service.completeMatchResult = [
      for (final p in session.matchPlayers)
        p.copyWith(finished: true, rank: p.seat),
    ];
    async.run(
      (_) => provider.startMatch(
        matchId: session.match.id,
        playerNames: {for (final p in session.matchPlayers) p.playerId: 'x'},
      ),
    );
    settle();
    showScreen();
  }

  /// The page is on screen: the clock runs and the computer may act.
  void showScreen() {
    log('screen shown');
    provider.setClockRunning(true);
    settle();
  }

  void settle() => async.flushMicrotasks();

  /// Lets time pass (at most 5 s) until the dice and the board are still.
  void waitUntilInputUnlocked() {
    for (var i = 0; i < 50 && provider.isInputLocked; i++) {
      async.elapse(const Duration(milliseconds: 100));
      settle();
    }
    expect(provider.isInputLocked, isFalse, reason: 'input never unlocked');
  }

  /// Plays like the screen and a person tapping as soon as they may: the
  /// board plays an offered automatic move (or the computer's), otherwise
  /// the person rolls when they may or plays one of the offered moves,
  /// then [stepMs] pass. Stops after [actions] taps, when [until] holds or
  /// after [maxSteps] steps, and returns the taps made. Fails when [until]
  /// never holds, or when fewer than [actions] taps could be made, unless
  /// [mayStop] (play is expected to stop).
  int play({
    int? actions,
    bool Function(MatchGameProvider p)? until,
    int stepMs = 100,
    int maxSteps = 3000,
    bool mayStop = false,
  }) {
    final stopAtEnd = until != null;
    var done = 0;
    for (var step = 0; step < maxSteps; step++) {
      if (until != null && until(provider)) return done;
      if (actions != null && done >= actions) return done;
      final pending = provider.pendingAutoMove;
      if (pending != null &&
          !provider.isSnapshotSaveBlocked &&
          !provider.isInputLocked) {
        // The board animates the offered move, then plays it (the page
        // hides it while a save is blocked).
        log('board plays ${_key(pending)}');
        async.run((_) => provider.executeMove(pending));
      } else if (!provider.isBotTurn && !provider.isInputLocked) {
        if (provider.canRollDice) {
          log('tap roll');
          async.run((_) => provider.rollDice());
          done++;
        } else if (provider.canExecuteMove && pending == null) {
          final moves = provider.availableMoves;
          if (moves.isNotEmpty) {
            final move = moves[_choice.nextInt(moves.length)];
            log('tap ${_key(move)}');
            async.run((_) => provider.executeMove(move));
            done++;
          }
        }
      }
      settle();
      async.elapse(Duration(milliseconds: stepMs));
    }
    final short = actions != null && done < actions;
    if (stopAtEnd || (short && !mayStop)) {
      fail(
        '${stopAtEnd ? 'the match did not reach its end' : 'only $done of $actions taps'}:\n'
        '${_lines.skip(max(0, _lines.length - 12)).join('\n')}',
      );
    }
    return done;
  }

  void finish() {
    log('end: ${_describe(provider)}');
    provider.dispose();
    settle();
    log('pending timers after dispose: ${async.pendingTimers.length}');
  }
}

class RecordingStates extends FakeMatchGameStateRepository {
  final Script script;
  RecordingStates(this.script);

  @override
  Future<void> saveGameState({
    required String matchId,
    required LudoGameState state,
  }) async {
    final t = state.turnState;
    script.log(
      'save turn ${state.currentPlayer.playerId} ${t.phase.name} '
      'rolls ${t.rolls.map((r) => r.value).toList()} '
      'turns ${state.record.turns} seconds ${state.record.playSeconds} '
      'finished ${state.isFinished}${throwExceptionOnSave ? ' (fails)' : ''}',
    );
    return super.saveGameState(matchId: matchId, state: state);
  }
}

class RecordingSounds implements GameSoundPlayer {
  final Script script;
  RecordingSounds(this.script);

  @override
  void play(GameSound sound) => script.log('sound ${sound.name}');

  @override
  void haptic(GameHaptic kind) => script.log('haptic ${kind.name}');
}

/// What the match screen reads from the provider, on one line.
String _describe(MatchGameProvider p) {
  final state = p.state;
  if (state == null) return 'no match (loading ${p.isLoading}, ${p.error})';
  final t = state.turnState;
  final parts = [
    'status ${p.matchStatus?.name}',
    'turn ${p.currentPlayerId} ${t.phase.name}',
    'rolls ${t.rolls.map((r) => r.value).toList()}',
    'selectable ${p.selectableRolls.rolls.map((r) => r.sequence).toList()}',
    'moves ${(p.availableMoves.map(_key).toList()..sort()).join('|')}',
    if (p.pendingAutoMove != null) 'auto ${_key(p.pendingAutoMove!)}',
    if (p.isAutoMoveExecuting) 'auto-running',
    if (p.selectedTokenId != null)
      'selected ${p.selectedTokenId}#${p.selectedRollSequence}',
    if (p.diceRoll != null) 'dice ${p.diceRoll!.playerId} ${p.diceRoll!.value}',
    if (p.rollNotice != null)
      'notice ${p.rollNotice!.playerId} ${p.rollNotice!.value}'
          '${p.rollNotice!.turnCancelled ? ' cancelled' : ''}',
    if (p.isBotTurn) 'bot',
    if (p.isSavingSnapshot) 'saving',
    if (p.hasSnapshotSaveError) 'save-error',
    if (p.isLoading) 'loading',
    if (p.error != null) 'error "${p.error}"',
    'seconds ${p.playSeconds.value}',
    if (p.endedByLimit) 'ended-by-limit',
    if (p.isGameFinished) 'game-finished',
    if (p.isFinished) 'finished ${p.completedPlayers.length}',
  ];
  return parts.join(', ');
}

String _key(MoveOption move) => switch (move) {
  MoveToken() => '${move.tokenId}+${move.steps}#${move.rollSequence}',
  ExitToken() => '${move.tokenId}:exit#${move.rollSequence}',
};

/// Dice with no six.
class _NoSix implements Random {
  int _n = 0;

  @override
  int nextInt(int max) => (_n++ % 5);

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

MatchGameSession _session(
  GameMode mode,
  List<String> ids, {
  required Random dice,
  MatchLimit limit = MatchLimit.none,
}) {
  final count = ids.length;
  final colors = SeatColors.choices(count).first;
  final now = DateTime(2026, 1, 1);
  final match = Match(
    id: 'm',
    tournamentId: 't',
    playersCount: count,
    status: MatchStatus.playing,
    createdAt: now,
    updatedAt: now,
    gameModeId: mode.id,
    seatColors: SeatColors.encode(colors, count),
  );
  final players = [
    for (var i = 0; i < count; i++)
      LudoPlayer(
        id: ids[i],
        playerId: ids[i],
        name: ids[i],
        color: colors[i],
        seat: i + 1,
        isBot: BotPlayers.isBot(ids[i]),
        tokens: List.generate(
          4,
          (t) => LudoToken(
            id: '${ids[i]}-token-$t',
            playerId: ids[i],
            tokenIndex: t,
            position: const Position(row: 0, column: 0),
            positionInPath: -1,
            state: LudoTokenState.initial,
          ),
        ),
      ),
  ];
  final engine = LudoGameEngine(
    initialState: LudoGameState.initial(
      players: players,
      rules: mode.rules,
      limit: limit,
    ),
    random: dice,
  )..startGame();
  return MatchGameSession(
    match: match,
    matchPlayers: [
      for (var i = 0; i < count; i++)
        MatchPlayer(
          id: 'mp-${ids[i]}',
          matchId: 'm',
          playerId: ids[i],
          seat: i + 1,
          points: 0,
          finished: false,
        ),
    ],
    engine: engine,
  );
}
