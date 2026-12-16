import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/constants/safe_cells.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

import '../entities/match.dart';

import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

/// Validates a saved Ludo state before restoring a running match.
///
/// This validator checks consistency between:
/// - Match
/// - MatchPlayer records
/// - LudoGameState
/// - TurnState and its dice rolls
///
/// It does not modify or repair the supplied state.
///
/// [validate] is for an active match; [validateFinished] is only for the
/// final snapshot of a match whose last move ended the game.
class MatchGameStateValidator {
  const MatchGameStateValidator();

  static const int tokensPerPlayer = 4;

  void validate({
    required Match match,
    required List<MatchPlayer> matchPlayers,
    required LudoGameState state,
  }) {
    _validateMatchPlayers(match: match, matchPlayers: matchPlayers);
    _validateGameState(
      match: match,
      matchPlayers: matchPlayers,
      state: state,
      finished: false,
    );
  }

  /// Validates the final board of a game that has just finished.
  ///
  /// Used only for the final snapshot written right before the result is
  /// saved, so a crash in between can be completed on the next resume.
  /// [validate] keeps rejecting finished states for the normal save path.
  void validateFinished({
    required Match match,
    required List<MatchPlayer> matchPlayers,
    required LudoGameState state,
  }) {
    _validateMatchPlayers(match: match, matchPlayers: matchPlayers);
    _validateGameState(
      match: match,
      matchPlayers: matchPlayers,
      state: state,
      finished: true,
    );
  }

  void _validateMatchPlayers({
    required Match match,
    required List<MatchPlayer> matchPlayers,
  }) {
    if (match.playersCount < 2 || match.playersCount > 4) {
      _fail('عدد لاعبي المباراة يجب أن يكون 2 أو 3 أو 4.');
    }

    if (matchPlayers.length != match.playersCount) {
      _fail('عدد MatchPlayers لا يطابق عدد لاعبي Match.');
    }

    final playerIds = <String>{};
    final seats = <int>{};

    for (final player in matchPlayers) {
      if (player.matchId != match.id) {
        _fail('يوجد MatchPlayer تابع لمباراة أخرى.');
      }

      if (player.playerId.trim().isEmpty) {
        _fail('يوجد MatchPlayer بدون playerId صالح.');
      }

      if (!playerIds.add(player.playerId)) {
        _fail('اللاعب ${player.playerId} مكرر داخل المباراة.');
      }

      if (player.seat < 1 || player.seat > match.playersCount) {
        _fail('Seat ${player.seat} غير صالح لهذه المباراة.');
      }

      if (!seats.add(player.seat)) {
        _fail('Seat ${player.seat} مكرر.');
      }
    }
  }

  void _validateGameState({
    required Match match,
    required List<MatchPlayer> matchPlayers,
    required LudoGameState state,
    required bool finished,
  }) {
    if (!state.isStarted) {
      _fail('Snapshot تشير إلى أن اللعبة لم تبدأ.');
    }

    if (!finished && state.endedByLimit) {
      _fail('مباراة شغالة مسجلة إنها خلصت بالحد.');
    }

    if (!finished && state.isFinished) {
      _fail('لا يمكن استعادة مباراة منتهية كأنها مباراة نشطة.');
    }

    if (finished && !state.isFinished) {
      _fail('Snapshot النهائية لا تشير إلى أن اللعبة انتهت.');
    }

    if (!state.rules.isValid) {
      _fail('قواعد المباراة في Snapshot غير صالحة.');
    }

    final mode = match.gameMode;
    if (mode == null) {
      _fail('نمط المباراة غير معروف.');
    }
    if (!mode.acceptsRules(state.rules)) {
      _fail('قواعد Snapshot لا تطابق نمط المباراة.');
    }

    if (state.players.length != match.playersCount) {
      _fail('عدد لاعبي Snapshot لا يطابق عدد لاعبي المباراة.');
    }

    if (state.currentPlayerIndex < 0 ||
        state.currentPlayerIndex >= state.players.length) {
      _fail('currentPlayerIndex خارج حدود قائمة اللاعبين.');
    }

    if (state.startingPlayerIndex < 0 ||
        state.startingPlayerIndex >= state.players.length) {
      _fail('startingPlayerIndex خارج حدود قائمة اللاعبين.');
    }

    // The starter is fixed when the match is made: the snapshot must
    // agree with the match row (old matches: seat 1 on both sides).
    if (state.startingPlayer.seat != match.startingSeat) {
      _fail('اللاعب اللي بدأ في Snapshot لا يطابق مقعد البداية للمباراة.');
    }

    final expectedPlayers = {
      for (final player in matchPlayers) player.playerId: player,
    };

    final actualPlayerIds = <String>{};
    final actualSeats = <int>{};
    final tokenIds = <String>{};

    for (final player in state.players) {
      if (player.playerId.trim().isEmpty) {
        _fail('يوجد لاعب داخل Snapshot بدون playerId صالح.');
      }

      if (!actualPlayerIds.add(player.playerId)) {
        _fail('اللاعب ${player.playerId} مكرر داخل Snapshot.');
      }

      if (!actualSeats.add(player.seat)) {
        _fail('يوجد أكثر من لاعب بنفس Seat داخل Snapshot.');
      }

      final matchPlayer = expectedPlayers[player.playerId];

      if (matchPlayer == null) {
        _fail('اللاعب ${player.playerId} غير موجود في MatchPlayers.');
      }

      if (player.seat != matchPlayer.seat) {
        _fail('Seat اللاعب ${player.playerId} لا يطابق MatchPlayer.');
      }

      for (final token in player.tokens) {
        if (token.playerId != player.playerId) {
          _fail('يوجد Token تابع للاعب مختلف عن مالكه.');
        }

        if (!tokenIds.add(token.id)) {
          _fail('يوجد Token ID مكرر داخل Snapshot.');
        }
      }
    }

    if (actualPlayerIds.length != expectedPlayers.length ||
        !actualPlayerIds.containsAll(expectedPlayers.keys)) {
      _fail('قائمة لاعبي Snapshot لا تطابق لاعبي المباراة.');
    }

    _validatePlayersAndTokens(state);
    _validateFinishedPlayers(state, finished: finished);

    if (finished) {
      _validateCompletedTurn(state);
      return;
    }

    _validateCurrentPlayer(state);
    _validateTurnState(state);
  }

  /// A finished game stops on the move that ended it: no rolls are left.
  void _validateCompletedTurn(LudoGameState state) {
    final turn = state.turnState;

    if (turn.phase != TurnPhase.completed) {
      _fail('مرحلة الدور في Snapshot النهائية يجب أن تكون completed.');
    }

    if (turn.availableRolls.isNotEmpty) {
      _fail('Snapshot النهائية تحتوي على رميات متاحة.');
    }

    _validateRollHistory(turn);
  }

  /// كل لاعب: لون مختلف، و4 قطع بأرقام 0..3، وكل قطعة على البورد
  /// مكانها الحقيقي مطابق لرقم خطوتها على مسار لونها.
  void _validatePlayersAndTokens(LudoGameState state) {
    final colors = <LudoPlayerColor>{};

    for (final player in state.players) {
      if (!colors.add(player.color)) {
        _fail('يوجد أكثر من لاعب بنفس اللون.');
      }

      // One source of truth: a computer player is known by its id, and the
      // flag the engine reads must say the same.
      if (player.isBot != BotPlayers.isBot(player.playerId)) {
        _fail('اللاعب ${player.playerId}: isBot مش مطابق للـ id.');
      }

      if (player.tokens.length != tokensPerPlayer) {
        _fail('اللاعب ${player.playerId} لازم يكون معاه $tokensPerPlayer قطع.');
      }

      final indexes = player.tokens.map((token) => token.tokenIndex).toSet();

      if (indexes.length != tokensPerPlayer ||
          indexes.any((index) => index < 0 || index >= tokensPerPlayer)) {
        _fail('أرقام قطع اللاعب ${player.playerId} غير صحيحة.');
      }

      if (player.captureCount < 0 ||
          player.captureCount > state.rules.captureCap) {
        _fail('عدد أكلات اللاعب ${player.playerId} خارج المدى.');
      }

      final path = LudoPaths.forColor(player.color);

      for (final token in player.tokens) {
        _validateTokenPosition(
          state: state,
          player: player,
          token: token,
          path: path,
        );
      }
    }

    _validatePlainCellOccupancy(state);
  }

  /// On a plain main-loop cell (not safe, not a home lane) the rules allow
  /// one colour only (landing on a single enemy captures it, two enemies
  /// block) and at most two tokens (an own pair blocks a third).
  void _validatePlainCellOccupancy(LudoGameState state) {
    final owners = <Position, Set<String>>{};
    final counts = <Position, int>{};

    for (final player in state.players) {
      final path = LudoPaths.forColor(player.color);

      for (final token in player.tokens) {
        if (token.isInitial || token.isFinished) continue;
        if (SafeCells.contains(token.position)) continue;
        if (path.homePath.contains(token.position)) continue;

        owners
            .putIfAbsent(token.position, () => <String>{})
            .add(player.playerId);
        counts[token.position] = (counts[token.position] ?? 0) + 1;
      }
    }

    owners.forEach((position, playerIds) {
      if (playerIds.length > 1) {
        _fail('أكثر من لون على خانة عادية واحدة ($position).');
      }
      if (counts[position]! > 2) {
        _fail('أكثر من قطعتين من نفس اللون على خانة عادية ($position).');
      }
    });
  }

  void _validateTokenPosition({
    required LudoGameState state,
    required LudoPlayer player,
    required LudoToken token,
    required LudoPath path,
  }) {
    final step = token.positionInPath;

    if (token.isInitial) {
      if (step != -1) {
        _fail('القطعة ${token.id} في البيت لكن خطوتها $step.');
      }
      return;
    }

    if (token.isFinished) {
      if (step != LudoPath.finishStep) {
        _fail('القطعة ${token.id} منتهية لكن خطوتها $step.');
      }
      return;
    }

    if (step < 0 || step >= LudoPath.finishStep) {
      _fail('خطوة القطعة ${token.id} خارج المسار: $step.');
    }

    final onMainLoop =
        step <= LudoPath.lastMainLoopStep &&
        token.position == path.positionAt(step: step, useHomeLane: false);

    final onHomeLane =
        step >= LudoPath.homeLaneStartStep &&
        token.position == path.positionAt(step: step, useHomeLane: true);

    if (!onMainLoop && !onHomeLane) {
      _fail('مكان القطعة ${token.id} لا يطابق خطوتها $step.');
    }

    // A closed lower lock only stops tokens from entering. When being
    // captured can close it again (Hunter), tokens already inside stay.
    if (onHomeLane &&
        !onMainLoop &&
        !state.homeLaneOpenFor(player) &&
        !state.rules.loseCaptureWhenCaptured) {
      _fail('القطعة ${token.id} في ممر البيت والبيت مقفول.');
    }
  }

  void _validateFinishedPlayers(LudoGameState state, {required bool finished}) {
    final playerIds = state.players.map((player) => player.playerId).toSet();
    final finishedIds = <String>{};

    for (final playerId in state.finishedPlayerIds) {
      if (!playerIds.contains(playerId)) {
        _fail('finishedPlayerIds يحتوي على لاعب غير موجود.');
      }

      if (!finishedIds.add(playerId)) {
        _fail('finishedPlayerIds يحتوي على لاعب مكرر.');
      }

      final player = state.players.firstWhere(
        (item) => item.playerId == playerId,
      );

      // A player finishes with exactly tokensToFinish tokens home; the
      // engine sends every other token back home at that moment.
      if (state.finishedTokensOf(player) != state.rules.tokensToFinish) {
        _fail(
          'اللاعب $playerId مسجل كمنتهٍ لكن عدد قطعه في Finish '
          'لا يساوي ${state.rules.tokensToFinish}.',
        );
      }

      if (player.tokens.any((token) => !token.isFinished && !token.isInitial)) {
        _fail('اللاعب $playerId منتهٍ لكن له قطعة على البورد.');
      }
    }

    for (final player in state.players) {
      final isRegisteredFinished = finishedIds.contains(player.playerId);

      // Classic / two tokens: tokens home before the player finishes.
      if (!isRegisteredFinished &&
          state.finishedTokensOf(player) >= state.rules.tokensToFinish) {
        _fail(
          'اللاعب ${player.playerId} وصّل القطع المطلوبة '
          'لكنه غير مسجل في finishedPlayerIds.',
        );
      }
    }

    // Withdrawn players: real, once each, never also finished, and with
    // no token left on the board.
    final withdrawnIds = <String>{};
    for (final playerId in state.withdrawnPlayerIds) {
      if (!playerIds.contains(playerId)) {
        _fail('withdrawnPlayerIds يحتوي على لاعب غير موجود.');
      }
      if (!withdrawnIds.add(playerId)) {
        _fail('withdrawnPlayerIds يحتوي على لاعب مكرر.');
      }
      if (BotPlayers.isBot(playerId)) {
        _fail('لاعب الكمبيوتر $playerId مسجل إنه انسحب.');
      }
      if (finishedIds.contains(playerId)) {
        _fail('اللاعب $playerId مسجل إنه خلص وانسحب مع بعض.');
      }
      final player = state.players.firstWhere(
        (item) => item.playerId == playerId,
      );
      if (player.tokens.any((token) => !token.isFinished && !token.isInitial)) {
        _fail('اللاعب $playerId انسحب لكن له قطعة على البورد.');
      }
    }

    // Every mode ends when all but one of the players still in the match
    // (everyone who did not withdraw) have finished. Therefore an active
    // match must have fewer finishers than that, and a finished one
    // exactly that many, unless the limit ended it or only computer
    // players were left after a withdrawal.
    final needed = state.players.length - withdrawnIds.length - 1;
    final stillPlaying = state.players.where(
      (p) =>
          !finishedIds.contains(p.playerId) &&
          !withdrawnIds.contains(p.playerId),
    );
    // (An active match may still have only computer players: the last
    // person may have finished rather than withdrawn.)
    final onlyComputersLeft =
        withdrawnIds.isNotEmpty &&
        stillPlaying.isNotEmpty &&
        stillPlaying.every((p) => p.isBot);

    if (finished && state.endedByLimit) {
      // The length limit ended it early: fewer finishers.
      if (finishedIds.length >= needed) {
        _fail('مباراة خلصت بالحد وعدد المنتهين يكفي لنهايتها العادية.');
      }
      if (!state.limitReached) {
        _fail('المباراة مسجلة إنها خلصت بالحد والحد ما اتوصلش.');
      }
    } else if (finished && onlyComputersLeft) {
      if (finishedIds.length > needed) {
        _fail('عدد اللاعبين المنتهين لا يطابق نهاية المباراة.');
      }
    } else if (finished) {
      if (finishedIds.length != needed) {
        _fail('عدد اللاعبين المنتهين لا يطابق نهاية المباراة.');
      }
    } else if (finishedIds.length >= needed) {
      _fail('عدد اللاعبين المنتهين يعني أن المباراة كان يجب أن تنتهي.');
    } else {
      // The match ends at once when the last person still in it withdraws
      // and leaves only computer players. So an active match where every
      // person withdrew (none finished) cannot exist.
      final people = state.players.where((p) => !p.isBot);
      if (people.isNotEmpty &&
          people.every((p) => withdrawnIds.contains(p.playerId))) {
        _fail('كل اللاعبين البشر انسحبوا والمباراة لسه شغالة.');
      }
    }
  }

  void _validateCurrentPlayer(LudoGameState state) {
    final currentPlayer = state.players[state.currentPlayerIndex];

    if (state.turnState.playerId.trim().isEmpty) {
      _fail('TurnState لا يحتوي على playerId صالح.');
    }

    if (state.turnState.playerId != currentPlayer.playerId) {
      _fail('TurnState.playerId لا يطابق اللاعب صاحب الدور الحالي.');
    }

    if (state.finishedPlayerIds.contains(currentPlayer.playerId)) {
      _fail('اللاعب الحالي مسجل بالفعل كلاعب منتهٍ.');
    }

    if (state.isWithdrawn(currentPlayer.playerId)) {
      _fail('اللاعب الحالي منسحب.');
    }
  }

  void _validateTurnState(LudoGameState state) {
    final turn = state.turnState;

    if (turn.phase != TurnPhase.rolling && turn.phase != TurnPhase.playing) {
      _fail('مرحلة الدور لا تصلح لاستعادة مباراة نشطة.');
    }
    if (turn.phase == TurnPhase.playing) {
      final engine = LudoGameEngine(initialState: state);

      if (engine.getValidMoves().isEmpty) {
        _fail('مرحلة playing لا تحتوي على أي حركة قانونية.');
      }
    }

    _validateRollHistory(turn);
    _validateAvailableRolls(turn);

    final actualSixCount = turn.rolls.where((roll) => roll.isSix).length;

    if (turn.sixRollCount != actualSixCount) {
      _fail('sixRollCount لا يطابق عدد مرات ظهور الرقم 6 في سجل الرميات.');
    }

    // The three-sixes rule is judged when a die is rolled (the unused
    // rolls then end in three sixes), and a cancelled turn passes to the
    // next player at once. So a turn still rolling whose LATEST roll is a
    // six still in hand never ends in three sixes. Other hands may: sixes
    // already played do not count, and playing a non-six can leave sixes
    // from different rolls side by side (6,3,6,6,2 -> play the 3 ->
    // 6,6,6,2), and a capture or a token home made with that last non-six
    // gives a bonus roll with 6,6,6 still in hand.
    final latestRoll = turn.rolls.isEmpty ? null : turn.rolls.last;
    if (turn.phase == TurnPhase.rolling &&
        latestRoll != null &&
        latestRoll.isSix &&
        turn.availableRolls.containsSequence(latestRoll.sequence) &&
        turn.availableRolls.trailingSixes >= 3) {
      _fail('دور لسه بيرمي وفي إيده تلات ستات ورا بعض: كان المفروض يتلغي.');
    }

    if (turn.phase == TurnPhase.playing && turn.availableRolls.isEmpty) {
      _fail('مرحلة playing تتطلب وجود رمية متاحة واحدة على الأقل.');
    }

    // A six always earns another roll, so the engine only enters playing
    // on a non-six. Playing right after a six would skip that roll.
    if (turn.phase == TurnPhase.playing &&
        turn.rolls.isNotEmpty &&
        turn.rolls.last.isSix) {
      _fail('مرحلة playing بعد رمية 6 بدون رمية إضافية.');
    }

    // rolling may legitimately contain available rolls after a capture bonus.
  }

  void _validateRollHistory(TurnState turn) {
    for (var index = 0; index < turn.rolls.length; index++) {
      final roll = turn.rolls[index];
      final expectedSequence = index + 1;

      if (roll.value < 1 || roll.value > 6) {
        _fail('قيمة إحدى الرميات خارج النطاق من 1 إلى 6.');
      }

      if (roll.sequence != expectedSequence) {
        _fail('تسلسل سجل الرميات غير متتابع أو يحتوي على تكرار.');
      }
    }
  }

  void _validateAvailableRolls(TurnState turn) {
    final historyBySequence = {
      for (final roll in turn.rolls) roll.sequence: roll,
    };

    final availableSequences = <int>{};
    var previousSequence = 0;

    for (final availableRoll in turn.availableRolls.rolls) {
      if (!availableSequences.add(availableRoll.sequence)) {
        _fail('availableRolls تحتوي على sequence مكرر.');
      }

      // AvailableRolls preserves the original history order when rolls
      // are consumed, so remaining sequences must be ascending.
      if (availableRoll.sequence <= previousSequence) {
        _fail('ترتيب availableRolls غير متوافق مع سجل الرميات.');
      }

      previousSequence = availableRoll.sequence;

      final originalRoll = historyBySequence[availableRoll.sequence];

      if (originalRoll == null) {
        _fail('توجد رمية متاحة غير موجودة في سجل الرميات.');
      }

      if (originalRoll.value != availableRoll.value) {
        _fail('قيمة الرمية المتاحة لا تطابق الرمية الأصلية.');
      }
    }
  }

  Never _fail(String message) {
    throw StateError('Invalid match game snapshot: $message');
  }
}
