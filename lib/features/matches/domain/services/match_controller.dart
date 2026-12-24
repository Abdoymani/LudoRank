import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/available_rolls.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/dice_roll.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';

import 'match_game_session.dart';

/// What the players are doing in the open match: the token and die they
/// chose, the move offered to the board, and the rolls, moves and
/// withdrawals passed to the engine.
///
/// Pure Dart: no saving, timing, sound or drawing, and no game rules (those
/// stay in the engine). Whether the players may act now (a save, an
/// animation, leaving) is the caller's question.
class MatchController {
  /// The open match, if any.
  MatchGameSession? session;

  String? _selectedTokenId;
  int? _selectedRollSequence;

  String? get selectedTokenId => _selectedTokenId;
  int? get selectedRollSequence => _selectedRollSequence;

  /// The move the board plays next by itself: the engine's automatic move,
  /// the one a person picked, or the computer's. Set the ones nobody tapped
  /// with [offerAutomaticMove], so they are recorded as automatic.
  MoveOption? pendingMove;

  // The last move offered by [offerAutomaticMove].
  MoveOption? _automaticMove;

  /// Offers a move nobody tapped to the board: the only legal one, or the
  /// computer's choice.
  void offerAutomaticMove(MoveOption? move) {
    pendingMove = move;
    _automaticMove = move;
  }

  bool get isPlaying => session?.state.turnState.isPlaying ?? false;

  AvailableRolls get availableRolls =>
      session?.state.turnState.availableRolls ?? const AvailableRolls();

  void clearSelection() {
    _selectedTokenId = null;
    _selectedRollSequence = null;
  }

  void clearChoices() {
    clearSelection();
    pendingMove = null;
  }

  // ============================================================
  // LEGAL MOVES
  // ============================================================

  // Cache of engine.getValidMoves() for the current engine state. The engine
  // replaces its state object on every change, so identity is a safe key.
  LudoGameState? _movesCacheState;
  List<MoveOption> _movesCache = const <MoveOption>[];

  List<MoveOption> get availableMoves {
    final session = this.session;
    if (session == null) return const <MoveOption>[];

    final engineState = session.state;
    final cached = _movesCacheState;
    // The play clock replaces the state every second without touching the
    // board or the turn: keep the same list then.
    final sameBoard =
        cached != null &&
        identical(cached.players, engineState.players) &&
        identical(cached.turnState, engineState.turnState) &&
        cached.currentPlayerIndex == engineState.currentPlayerIndex &&
        cached.isFinished == engineState.isFinished;
    if (sameBoard) {
      _movesCacheState = engineState;
    } else if (!identical(engineState, cached)) {
      _movesCacheState = engineState;
      _movesCache = List<MoveOption>.unmodifiable(
        session.engine.getValidMoves(),
      );
    }
    return _movesCache;
  }

  /// [move] is one of [availableMoves].
  bool isLegal(MoveOption move) {
    return availableMoves.any(
      (candidate) => switch ((candidate, move)) {
        (final MoveToken a, final MoveToken b) =>
          a.tokenId == b.tokenId &&
              a.steps == b.steps &&
              a.rollSequence == b.rollSequence,
        (final ExitToken a, final ExitToken b) =>
          a.tokenId == b.tokenId && a.rollSequence == b.rollSequence,
        _ => false,
      },
    );
  }

  /// The move the engine plays without asking the player, if any.
  MoveOption? automaticMove() =>
      isPlaying ? session!.engine.automaticMove() : null;

  /// Gets the visible dice value for a legal move without exposing its
  /// sequence.
  int? rollValueForMove(MoveOption move) =>
      availableRolls.getBySequence(move.rollSequence)?.value;

  List<MoveOption>? _destinationsCacheMoves;
  String? _destinationsCacheTokenId;
  Map<Position, List<MoveOption>> _destinationsCache =
      const <Position, List<MoveOption>>{};

  /// Legal destinations for the currently selected token.
  /// Each destination keeps the original MoveOption objects.
  Map<Position, List<MoveOption>> get selectedMoveDestinations {
    final session = this.session;
    final tokenId = _selectedTokenId;

    if (session == null || tokenId == null) {
      return const <Position, List<MoveOption>>{};
    }

    // Same engine state and same selection: the same map, so the board's
    // selector sees no change.
    final moves = availableMoves;
    if (identical(_destinationsCacheMoves, moves) &&
        _destinationsCacheTokenId == tokenId) {
      return _destinationsCache;
    }
    _destinationsCacheMoves = moves;
    _destinationsCacheTokenId = tokenId;
    return _destinationsCache = _computeDestinations(session, tokenId);
  }

  Map<Position, List<MoveOption>> _computeDestinations(
    MatchGameSession session,
    String tokenId,
  ) {
    final result = <Position, List<MoveOption>>{};
    for (final move in _movesOf(tokenId)) {
      final destination = session.engine.getMoveDestination(move);
      if (destination == null) continue;
      result.putIfAbsent(destination, () => <MoveOption>[]).add(move);
    }
    return Map.unmodifiable({
      for (final entry in result.entries)
        entry.key: List<MoveOption>.unmodifiable(entry.value),
    });
  }

  Iterable<MoveOption> _movesOf(String tokenId) =>
      availableMoves.where((move) => _tokenOf(move) == tokenId);

  static String _tokenOf(MoveOption move) => switch (move) {
    MoveToken(:final tokenId) => tokenId,
    ExitToken(:final tokenId) => tokenId,
  };

  /// The dice the players can choose now, for the selected token if any.
  AvailableRolls get selectableRolls {
    final tokenId = _selectedTokenId;
    final legalSequences =
        (tokenId == null ? availableMoves : _movesOf(tokenId))
            .map((move) => move.rollSequence)
            .toSet();

    final legal = availableRolls.rolls
        .where((roll) => legalSequences.contains(roll.sequence))
        .toList(growable: false);
    if (tokenId == null) return AvailableRolls(rolls: legal);

    // For a selected token two dice of the same value are the same move:
    // one chip per value (6, 6, 4 -> 6, 4). The chip is the die already
    // chosen on the card if it has that value, else the first one.
    final selected = _selectedRollSequence;
    final keep = <int, DiceRoll>{};
    for (final roll in legal) {
      final current = keep[roll.value];
      if (current == null || roll.sequence == selected) {
        keep[roll.value] = roll;
      }
    }
    return AvailableRolls(
      rolls: legal
          .where((roll) => identical(keep[roll.value], roll))
          .toList(growable: false),
    );
  }

  // ============================================================
  // CHOOSING
  // ============================================================

  /// A person taps [token]: one legal move is offered to the board
  /// ([pendingMove]), several select the token. True when something
  /// changed.
  bool tapToken(LudoToken token) {
    final session = this.session;
    if (session == null ||
        session.isFinished ||
        !isPlaying ||
        token.playerId != session.currentPlayerId) {
      return false;
    }

    final tokenMoves = _movesOf(token.id).toList(growable: false);
    if (tokenMoves.isEmpty) return false;

    // إذا اختير النرد أولًا، نحاول تنفيذ الحركة المطابقة له فقط.
    final sequence = _selectedRollSequence;
    if (sequence != null) {
      final matchingMoves = tokenMoves
          .where((move) => move.rollSequence == sequence)
          .toList(growable: false);

      if (matchingMoves.length == 1) {
        pendingMove = matchingMoves.single;
        return true;
      }

      // الرمية المختارة لا تناسب هذا التوكن: نحدد التوكن ونترك الواجهة
      // تعرض رمياته القانونية.
      if (matchingMoves.isEmpty) _selectedRollSequence = null;
      _selectedTokenId = token.id;
      return true;
    }

    // لمسة واحدة تكفي عندما توجد حركة قانونية واحدة فقط، أو عندما كل
    // حركات الحجر بنفس قيمة النرد (6 و6 مثلًا): هي نفس الحركة بالظبط،
    // فمفيش داعي نسأل اللاعب يختار بين 6 و6.
    if (tokenMoves.length == 1 || _allSameValue(tokenMoves)) {
      pendingMove = _lowestSequence(tokenMoves);
      return true;
    }

    // تعدد الحركات: نحدد التوكن ليختار اللاعب النرد المناسب.
    _selectedTokenId = token.id;
    return true;
  }

  /// A person taps the die [sequence]: with a token selected its move is
  /// offered to the board, else the die waits for a token. True when
  /// something changed.
  bool tapRoll(int sequence) {
    if (!isPlaying || !availableRolls.containsSequence(sequence)) return false;

    final tokenId = _selectedTokenId;
    final options = (tokenId == null ? availableMoves : _movesOf(tokenId))
        .where((move) => move.rollSequence == sequence)
        .toList(growable: false);
    if (options.isEmpty) return false;

    // عند تحديد توكن، اختيار النرد ينفذ الحركة القانونية المرتبطة به.
    if (tokenId != null && options.length == 1) {
      pendingMove = options.single;
      return true;
    }

    // قبل تحديد التوكن، نحتفظ باختيار النرد حتى يختار اللاعب حجرًا.
    _selectedRollSequence = sequence;
    return true;
  }

  /// Selects [tokenId], or clears the selection if it was selected.
  void toggleToken(String tokenId) {
    if (_selectedTokenId == tokenId) {
      clearSelection();
    } else {
      _selectedTokenId = tokenId;
    }
  }

  /// True when every move in [moves] uses a die of the same value. For one
  /// token such moves are identical (same path, same square, same
  /// captures), whichever of the equal dice is used.
  bool _allSameValue(List<MoveOption> moves) {
    final values = moves.map(rollValueForMove).toSet();
    return values.length == 1 && values.single != null;
  }

  /// The move that uses the earliest die (lowest roll sequence).
  MoveOption _lowestSequence(List<MoveOption> moves) =>
      moves.reduce((a, b) => a.rollSequence <= b.rollSequence ? a : b);

  // ============================================================
  // PLAYING
  // ============================================================

  /// Rolls in [session]. Returns the state before the roll.
  LudoGameState roll(MatchGameSession session) {
    clearChoices();
    final before = session.state;
    session.engine.rollDice();
    final after = session.state;
    if (!identical(before, after)) {
      session.recorder?.rolled(before, after, session.engine.lastRolledValue!);
    }
    return before;
  }

  /// Plays [move] in [session]. Returns the state before it.
  LudoGameState play(MatchGameSession session, MoveOption move) {
    final before = session.state;
    session.engine.executeMove(move);
    session.recorder?.moved(
      before,
      session.state,
      move,
      automatic: identical(move, _automaticMove),
    );
    _automaticMove = null;
    clearChoices();
    return before;
  }

  /// People (not computer players) who may withdraw now: still playing,
  /// neither finished nor already withdrawn.
  List<LudoPlayer> get withdrawablePlayers {
    final session = this.session;
    if (session == null || session.isFinished) return const [];
    return [
      for (final player in session.state.players)
        // canWithdraw already leaves computer players out.
        if (session.engine.canWithdraw(player.playerId)) player,
    ];
  }

  /// [playerId] withdraws from [session].
  void withdraw(MatchGameSession session, String playerId) {
    final wasTheirTurn = session.currentPlayerId == playerId;
    final before = session.state;
    session.engine.withdraw(playerId);
    session.recorder?.withdrew(before, session.state, playerId);
    // Another player's choices and offered move stay as they were.
    if (wasTheirTurn || session.isFinished) clearChoices();
  }
}
