import 'dart:math' as math;

import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/constants/safe_cells.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

/// The computer player.
///
/// It plays the same engine as people do (no peeking at the dice: the
/// next roll is unknown to it too). For each choice it tries every way of
/// spending the rolls it has this turn, and scores the position each one
/// leaves for the other players' turns:
///
/// - how far its pieces got, counting most the ones that decide the
///   match in this mode (the first piece in Fast, two in Two-token race,
///   all four in Classic);
/// - how likely each piece is to be eaten before its next turn, from
///   where the other players' pieces stand (a piece on a safe cell, in the
///   home lane or paired with another of its own cannot be eaten);
/// - eating: the other player loses their piece's progress, and in
///   Hunter (and Fast, before the home lane opens) the eat counts toward
///   opening the locks, while being eaten closes them again;
/// - chances to eat on the next turn, pieces out of the home, and extra
///   rolls won by eating or reaching the goal.
///
/// The other players' positions count against it, so a move that sets a
/// rival back is worth almost as much as a move forward.
class LudoBot {
  /// Positions tried before it stops searching and plays the best so far.
  final int searchBudget;

  final BotWeights weights;

  /// Also plays out the next player's reply to each of its choices, for
  /// every face of their die, and scores the average.
  final bool lookAhead;

  const LudoBot({
    this.searchBudget = 600,
    this.weights = const BotWeights(),
    this.lookAhead = false,
  });

  /// The move to play now. [state] must be the bot's turn, in the playing
  /// phase, with at least one legal move.
  MoveOption chooseMove(LudoGameState state) {
    final engine = LudoGameEngine(initialState: state);
    final moves = engine.getValidMoves();
    if (moves.isEmpty) {
      throw StateError('مفيش حركة متاحة للكمبيوتر.');
    }
    if (moves.length == 1) return moves.single;

    final me = state.currentPlayer.playerId;
    var budget = searchBudget;
    MoveOption? best;
    var bestScore = double.negativeInfinity;

    // Best score reachable from [current] by spending the remaining rolls.
    double search(LudoGameState current, int depth) {
      final branchEngine = LudoGameEngine(initialState: current);
      final options = _distinct(current, branchEngine.getValidMoves());
      var top = double.negativeInfinity;
      for (final move in options) {
        if (budget-- <= 0 && top > double.negativeInfinity) break;
        final after = (LudoGameEngine(
          initialState: current,
        )..executeMove(move)).state;
        final score = _continues(after, me)
            ? search(after, depth + 1)
            : _leafScore(after, me);
        if (score > top) top = score;
      }
      return top == double.negativeInfinity ? evaluate(current, me) : top;
    }

    for (final move in _distinct(state, moves)) {
      final after = (LudoGameEngine(
        initialState: state,
      )..executeMove(move)).state;
      final score = _continues(after, me)
          ? search(after, 1)
          : _leafScore(after, me);
      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best ?? moves.first;
  }

  /// The score of a position where the bot's choices this turn are over.
  double _leafScore(LudoGameState state, String me) {
    if (!lookAhead ||
        state.isFinished ||
        state.currentPlayer.playerId == me ||
        state.turnState.phase != TurnPhase.rolling) {
      return evaluate(state, me);
    }
    // The next player rolls each face once (a 6 is followed by a 3, a
    // middle roll), then plays what is best for them.
    var total = 0.0;
    for (var face = 1; face <= 6; face++) {
      final roller = LudoGameEngine(
        initialState: state,
        random: _Faces(face == 6 ? const [5, 2] : [face - 1]),
      )..rollDice();
      if (roller.state.turnState.phase == TurnPhase.rolling &&
          !roller.isFinished) {
        roller.rollDice();
      }
      var current = roller.state;
      final mover = state.currentPlayer.playerId;
      for (var step = 0; step < 3; step++) {
        if (current.isFinished ||
            current.currentPlayer.playerId != mover ||
            current.turnState.phase != TurnPhase.playing) {
          break;
        }
        final engine = LudoGameEngine(initialState: current);
        final moves = _distinct(current, engine.getValidMoves());
        if (moves.isEmpty) break;
        LudoGameState? best;
        var bestScore = double.negativeInfinity;
        for (final move in moves) {
          final after = (LudoGameEngine(
            initialState: current,
          )..executeMove(move)).state;
          final score = evaluate(after, mover);
          if (score > bestScore) {
            bestScore = score;
            best = after;
          }
        }
        current = best!;
      }
      total += evaluate(current, me);
    }
    return total / 6;
  }

  /// Still the bot's choice in the same turn (more rolls to spend).
  static bool _continues(LudoGameState state, String me) {
    if (state.isFinished) return false;
    if (state.currentPlayer.playerId != me) return false;
    if (state.turnState.phase != TurnPhase.playing) return false;
    return LudoGameEngine(initialState: state).getValidMoves().isNotEmpty;
  }

  /// One move per distinct outcome (two pieces at home with a 6 are the
  /// same choice).
  static List<MoveOption> _distinct(
    LudoGameState state,
    List<MoveOption> moves,
  ) {
    final player = state.currentPlayer;
    final seen = <String>{};
    final result = <MoveOption>[];
    for (final move in moves) {
      final tokenId = switch (move) {
        MoveToken(:final tokenId) => tokenId,
        ExitToken(:final tokenId) => tokenId,
      };
      final token = player.tokens.firstWhere((t) => t.id == tokenId);
      final roll = state.turnState.availableRolls.rolls
          .firstWhere((r) => r.sequence == move.rollSequence)
          .value;
      final key =
          '${move is ExitToken}:${token.state.name}:'
          '${token.positionInPath}:${token.position}:$roll';
      if (seen.add(key)) result.add(move);
    }
    return result;
  }

  // ============================================================
  // EVALUATION
  // ============================================================

  /// How good [state] is for [me]: its own value minus the others'.
  double evaluate(LudoGameState state, String me) {
    final rules = state.rules;
    final finishOrder = state.finishedPlayerIds;
    final players = state.players;
    final mine = players.firstWhere((p) => p.playerId == me);

    double rankValue(String playerId) {
      final index = finishOrder.indexOf(playerId);
      if (index == -1) return 0;
      // Finishing first is worth the most; later places a bit less.
      return 6000 - index * 1500.0;
    }

    final threats = _Threats(state);

    double valueOf(LudoPlayer player) {
      final finished = rankValue(player.playerId);
      if (finished > 0) return finished;
      return _playerValue(state, rules, player, threats);
    }

    final myValue = valueOf(mine);
    var others = 0.0;
    var strongest = double.negativeInfinity;
    var count = 0;
    for (final player in players) {
      if (player.playerId == me) continue;
      if (finishOrder.contains(player.playerId)) continue;
      final value = valueOf(player);
      others += value;
      strongest = math.max(strongest, value);
      count++;
    }
    if (count == 0) return myValue;

    // Mostly the average rival, plus the leader (the one to beat).
    final w = weights;
    final rivals = others / count * w.rivalAverage + strongest * w.rivalLeader;

    // Bonus roll still to come this turn (eat or reach the goal).
    final bonus =
        !state.isFinished &&
            state.currentPlayer.playerId == me &&
            state.turnState.phase == TurnPhase.rolling
        ? w.bonusRoll
        : 0.0;

    return myValue + rankValue(me) - rivals + bonus;
  }

  double _playerValue(
    LudoGameState state,
    GameRules rules,
    LudoPlayer player,
    _Threats threats,
  ) {
    final w = weights;
    final path = LudoPaths.forColor(player.color);
    final laneOpen = state.homeLaneOpenFor(player);
    final finishOpen = state.finishOpenFor(player);

    // Progress of each piece, 0 (home) .. 57 (goal).
    final scores = <double>[];
    var risk = 0.0;
    var attack = 0.0;

    for (final token in player.tokens) {
      if (token.isFinished) {
        scores.add(LudoPath.totalLength + 30);
        continue;
      }
      if (token.isInitial) {
        scores.add(0);
        continue;
      }

      final inLane = path.isInsideHomeLane(
        step: token.positionInPath,
        position: token.position,
      );

      var progress = token.positionInPath + 1.0;
      if (token.homeEntryPending) {
        // Must go round once more before the lane.
        progress -= LudoPath.mainLoopLength * w.pendingLap;
      } else if (!inLane && !laneOpen) {
        // Circling until the lane opens: being far along is worth less.
        progress = progress * w.circling;
      }

      // Pieces in the lane are safe; out on the board they count for
      // being out at all (a 6 is needed to bring one out).
      var value = w.out + progress;
      if (inLane) {
        value += w.lane;
        // Hunter: waiting in the lane under a closed finish lock.
        if (!finishOpen) value -= w.laneWait;
      }
      scores.add(value);

      if (!inLane) {
        final danger = threats.dangerTo(player, token);
        // Losing the piece costs its progress plus the 6 to bring it out.
        risk += danger * (value + w.reEntry);
        attack += threats.attackChances(player, token);
      }
    }

    // Weigh the pieces this mode needs to finish the most.
    scores.sort((a, b) => b.compareTo(a));
    final need = rules.tokensToFinish;
    var total = 0.0;
    for (var i = 0; i < scores.length; i++) {
      total += scores[i] * (i < need ? 1.0 : w.spare);
    }

    // Eats toward the locks (Fast lane, Hunter's two locks).
    if (rules.captureCap > 0) {
      final eats = player.captureCount;
      if (!laneOpen) total -= w.lockClosed;
      if (rules.hasFinishLock && !finishOpen) total -= w.lockClosed;
      total += eats * w.eat;
    }

    // Two pieces on one ordinary cell: a wall no one can land on.
    total += threats.wallsOf(player) * w.wall;

    return total - risk * w.risk + attack * w.attack;
  }
}

/// How much each part of a position counts (tuned by playing many
/// matches against simpler players, see test/features/ludo_game/bot).
class BotWeights {
  final double rivalAverage;
  final double rivalLeader;
  final double bonusRoll;
  final double pendingLap;
  final double circling;
  final double out;
  final double lane;
  final double laneWait;
  final double reEntry;
  final double spare;
  final double lockClosed;
  final double eat;
  final double wall;
  final double risk;
  final double attack;

  const BotWeights({
    this.rivalAverage = 0.8,
    this.rivalLeader = 0.35,
    this.bonusRoll = 30,
    this.pendingLap = 0.6,
    this.circling = 0.7,
    this.out = 18,
    this.lane = 12,
    this.laneWait = 4,
    this.reEntry = 10,
    this.spare = 0.4,
    this.lockClosed = 30,
    this.eat = 12,
    this.wall = 4,
    this.risk = 1,
    this.attack = 6,
  });

  BotWeights copyWith(Map<String, double> c) => BotWeights(
    rivalAverage: c['rivalAverage'] ?? rivalAverage,
    rivalLeader: c['rivalLeader'] ?? rivalLeader,
    bonusRoll: c['bonusRoll'] ?? bonusRoll,
    pendingLap: c['pendingLap'] ?? pendingLap,
    circling: c['circling'] ?? circling,
    out: c['out'] ?? out,
    lane: c['lane'] ?? lane,
    laneWait: c['laneWait'] ?? laneWait,
    reEntry: c['reEntry'] ?? reEntry,
    spare: c['spare'] ?? spare,
    lockClosed: c['lockClosed'] ?? lockClosed,
    eat: c['eat'] ?? eat,
    wall: c['wall'] ?? wall,
    risk: c['risk'] ?? risk,
    attack: c['attack'] ?? attack,
  );
}

/// Where everyone's pieces stand, to tell how likely a piece is to be
/// eaten before its next turn, and how many chances it has to eat.
class _Threats {
  final LudoGameState state;

  /// Cell → pieces on it, per player id.
  final Map<Position, Map<String, int>> _occupants = {};

  _Threats(this.state) {
    for (final player in state.players) {
      for (final token in player.tokens) {
        if (token.isInitial || token.isFinished) continue;
        final cell = _occupants.putIfAbsent(token.position, () => {});
        cell[player.playerId] = (cell[player.playerId] ?? 0) + 1;
      }
    }
  }

  /// Chance that a roll of the dice moves a piece exactly [d] steps
  /// (one roll, or a 6 then the rest, or two 6s then the rest).
  static double _hitChance(int d) {
    if (d <= 0) return 0;
    if (d <= 6) return 1 / 6;
    if (d <= 12) return 1 / 36;
    if (d <= 18) return 1 / 216;
    return 0;
  }

  bool _protected(LudoPlayer owner, LudoToken token) {
    if (SafeCells.contains(token.position)) return true;
    final cell = _occupants[token.position];
    // A pair of one colour cannot be landed on.
    return (cell?[owner.playerId] ?? 0) >= 2;
  }

  int wallsOf(LudoPlayer player) {
    var walls = 0;
    for (final entry in _occupants.entries) {
      if (SafeCells.contains(entry.key)) continue;
      if ((entry.value[player.playerId] ?? 0) >= 2) walls++;
    }
    return walls;
  }

  /// Steps [attacker] needs to land on [target], along the attacker's
  /// own path; null when it cannot get there on the main loop.
  int? _distance(LudoPlayer attacker, LudoToken piece, Position target) {
    if (piece.isInitial || piece.isFinished) return null;
    final path = LudoPaths.forColor(attacker.color);
    if (path.isInsideHomeLane(
      step: piece.positionInPath,
      position: piece.position,
    )) {
      return null;
    }
    final to = path.mainLoopPath.indexOf(target);
    if (to < 0) return null;
    final from = piece.positionInPath;
    var d = to - from;
    final circles =
        piece.homeEntryPending || !state.homeLaneOpenForToken(attacker, piece);
    if (d <= 0) {
      if (!circles) return null;
      d += LudoPath.mainLoopLength;
    } else if (!circles && to > LudoPath.lastMainLoopStep - 1) {
      // Turns into its own lane before reaching that cell.
      return null;
    }
    return d;
  }

  /// Chance (roughly) that [token] of [owner] is eaten before its next
  /// turn.
  double dangerTo(LudoPlayer owner, LudoToken token) {
    if (_protected(owner, token)) return 0;
    var miss = 1.0;
    for (final enemy in state.players) {
      if (enemy.playerId == owner.playerId) continue;
      if (state.finishedPlayerIds.contains(enemy.playerId)) continue;
      // A piece on the enemy's start can be hit by a piece coming out.
      final enemyPath = LudoPaths.forColor(enemy.color);
      if (token.position == enemyPath.startingPosition &&
          enemy.tokens.any((t) => t.isInitial)) {
        miss *= 1 - 1 / 6;
      }
      for (final piece in enemy.tokens) {
        final d = _distance(enemy, piece, token.position);
        if (d == null) continue;
        miss *= 1 - _hitChance(d);
      }
    }
    return 1 - miss;
  }

  /// Chances [token] of [owner] has to eat on its next turn.
  double attackChances(LudoPlayer owner, LudoToken token) {
    var chances = 0.0;
    for (final enemy in state.players) {
      if (enemy.playerId == owner.playerId) continue;
      for (final target in enemy.tokens) {
        if (target.isInitial || target.isFinished) continue;
        if (_protected(enemy, target)) continue;
        final d = _distance(owner, token, target.position);
        if (d == null) continue;
        chances += _hitChance(d);
      }
    }
    return chances;
  }
}

/// Dice that roll the given faces (0-based), then repeat the last one.
class _Faces implements math.Random {
  final List<int> faces;
  var _next = 0;

  _Faces(this.faces);

  @override
  int nextInt(int max) =>
      faces[_next < faces.length ? _next++ : faces.length - 1] % max;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}
