import 'package:equatable/equatable.dart';

import '../constants/ludo_paths.dart';
import '../entities/ludo_player.dart';
import '../entities/ludo_token.dart';
import '../rules/game_rules.dart';
import 'match_record.dart';
import 'turn_state.dart';

class LudoGameState extends Equatable {
  /// لاعبو لعبة Ludo.
  final List<LudoPlayer> players;

  /// Index اللاعب صاحب الدور الحالي.
  final int currentPlayerIndex;

  /// Index of the player who plays the first turn (chosen, or drawn at
  /// random, when the match is made; 0 = seat 1, the old fixed starter).
  /// Turns then follow seat order from there, and a round is complete
  /// each time play comes back around to this player.
  final int startingPlayerIndex;

  /// حالة الدور الحالي بالكامل.
  final TurnState turnState;

  /// هل اللعبة بدأت؟
  final bool isStarted;

  /// هل اللعبة انتهت؟
  final bool isFinished;

  /// IDs اللاعبين الذين أنهوا اللعبة بالترتيب.
  ///
  /// مثال:
  ///
  /// [
  ///   'player-c',
  ///   'player-a',
  ///   'player-d',
  /// ]
  ///
  /// معناها:
  /// C = Rank 1
  /// A = Rank 2
  /// D = Rank 3
  final List<String> finishedPlayerIds;

  /// The rules this match is played with (fixed when it starts).
  final GameRules rules;

  /// Optional length limit (fixed when it starts).
  final MatchLimit limit;

  /// Counts, duration and notable moments so far.
  final MatchRecord record;

  /// The match ended because [limit] was reached: the players who did not
  /// finish were ranked by progress.
  final bool endedByLimit;

  /// Players who withdrew from this match, in the order they left. They
  /// take the last places (the first to leave is last), their tokens are
  /// off the board and their turns are skipped.
  final List<String> withdrawnPlayerIds;

  const LudoGameState({
    required this.players,
    required this.currentPlayerIndex,
    required this.turnState,
    this.startingPlayerIndex = 0,
    this.isStarted = false,
    this.isFinished = false,
    this.finishedPlayerIds = const [],
    this.rules = GameRules.fast,
    this.limit = MatchLimit.none,
    this.record = MatchRecord.empty,
    this.endedByLimit = false,
    this.withdrawnPlayerIds = const [],
  });

  /// الحالة الأولية للعبة.
  ///
  /// [startingSeat] is the seat that plays first (1 by default).
  factory LudoGameState.initial({
    required List<LudoPlayer> players,
    GameRules rules = GameRules.fast,
    MatchLimit limit = MatchLimit.none,
    int startingSeat = 1,
  }) {
    if (players.isEmpty) {
      throw ArgumentError('يجب أن تحتوي اللعبة على لاعب واحد على الأقل.');
    }

    final sortedPlayers = [...players]
      ..sort((a, b) => a.seat.compareTo(b.seat));

    final startingIndex = sortedPlayers.indexWhere(
      (player) => player.seat == startingSeat,
    );
    if (startingIndex == -1) {
      throw ArgumentError('مقعد البداية $startingSeat مش موجود في المباراة.');
    }

    return LudoGameState(
      players: List.unmodifiable(sortedPlayers),
      currentPlayerIndex: startingIndex,
      startingPlayerIndex: startingIndex,
      turnState: TurnState.initial(sortedPlayers[startingIndex].playerId),
      isStarted: false,
      isFinished: false,
      finishedPlayerIds: const [],
      rules: rules,
      limit: limit,
    );
  }

  /// Whether the length limit has been reached (the match then ends at
  /// the end of the current turn).
  bool get limitReached {
    final rounds = limit.rounds;
    final minutes = limit.minutes;
    return (rounds != null && record.rounds >= rounds) ||
        (minutes != null && record.playSeconds >= minutes * 60);
  }

  /// Whether [player]'s tokens may enter their home lane (lower lock).
  bool homeLaneOpenFor(LudoPlayer player) =>
      rules.homeLaneOpen(player.captureCount);

  /// Whether [token] of [player] may enter the home lane on this move.
  ///
  /// The lower lock must be open. On top of that, while the finish is
  /// locked (Hunter) the last token still outside the lane (on the board
  /// or at home) does not enter it: it keeps circling, because tokens in
  /// the lane can never capture and the finish could never open again.
  /// Engine, move animation and previews all use this one rule.
  bool homeLaneOpenForToken(LudoPlayer player, LudoToken token) =>
      homeLaneOpenForTokenUnder(rules, player, token);

  /// [homeLaneOpenForToken] for callers that hold the rules and the
  /// player but no whole state (the board's move animation).
  static bool homeLaneOpenForTokenUnder(
    GameRules rules,
    LudoPlayer player,
    LudoToken token,
  ) {
    if (!rules.homeLaneOpen(player.captureCount)) return false;
    if (rules.finishOpen(player.captureCount)) return true;

    final path = LudoPaths.forColor(player.color);

    bool outsideLane(LudoToken t) =>
        !t.isFinished &&
        !path.isInsideHomeLane(step: t.positionInPath, position: t.position);

    if (!outsideLane(token)) return true;

    return player.tokens.any(
      (other) => other.id != token.id && outsideLane(other),
    );
  }

  /// Whether [player]'s tokens may step onto the finish cell (upper lock).
  bool finishOpenFor(LudoPlayer player) =>
      rules.finishOpen(player.captureCount);

  /// Tokens of [player] that reached the finish.
  int finishedTokensOf(LudoPlayer player) =>
      player.tokens.where((token) => token.isFinished).length;

  /// The player who plays the first turn.
  LudoPlayer get startingPlayer => players[startingPlayerIndex];

  /// How many seats after the starter [index] plays in each round
  /// (0 = the starter). A round ends when this goes back down.
  int turnOrderOf(int index) {
    final count = players.length;
    return ((index - startingPlayerIndex) % count + count) % count;
  }

  /// اللاعب صاحب الدور الحالي.
  LudoPlayer get currentPlayer {
    return players[currentPlayerIndex];
  }

  /// عدد اللاعبين.
  int get playersCount => players.length;

  /// عدد اللاعبين الذين أنهوا اللعبة.
  int get finishedPlayersCount {
    return finishedPlayerIds.length;
  }

  /// Whether the step from [before] to this state cancelled [before]'s
  /// turn with three sixes: the turn passed and the log's last event is
  /// that player's three-sixes event of that very turn. (A turn can also
  /// pass after a roll with no legal move while sixes are held, so
  /// counting sixes is not enough.)
  bool turnCancelledBySixesSince(LudoGameState before) {
    if (currentPlayerIndex == before.currentPlayerIndex) return false;
    final events = record.events;
    if (events.isEmpty) return false;
    final last = events.last;
    return last.type == MatchEventType.threeSixes &&
        last.playerId == before.currentPlayer.playerId &&
        last.turn == before.record.turns;
  }

  /// هل ما زال هناك لاعبون لم ينهوا اللعبة؟
  bool get hasUnfinishedPlayers {
    return finishedPlayerIds.length < players.length;
  }

  /// Whether [playerId] withdrew from the match.
  bool isWithdrawn(String playerId) => withdrawnPlayerIds.contains(playerId);

  /// Whether [playerId] no longer plays: finished or withdrew.
  bool isOut(String playerId) =>
      finishedPlayerIds.contains(playerId) || isWithdrawn(playerId);

  /// Players still in the match (finished ones included): everyone who
  /// did not withdraw.
  int get activePlayersCount => players.length - withdrawnPlayerIds.length;

  /// هل اللاعب الحالي أنهى اللعبة؟
  bool get currentPlayerFinished {
    return finishedPlayerIds.contains(currentPlayer.playerId);
  }

  /// ترتيب لاعب أنهى اللعبة.
  ///
  /// أول لاعب = 1
  /// ثاني لاعب = 2
  /// ...
  int? getRankForPlayer(String playerId) {
    final index = finishedPlayerIds.indexOf(playerId);

    if (index == -1) {
      return null;
    }

    return index + 1;
  }

  /// البحث عن لاعب بالـ playerId.
  LudoPlayer? getPlayerById(String playerId) {
    try {
      return players.firstWhere((player) => player.playerId == playerId);
    } catch (_) {
      return null;
    }
  }

  LudoGameState copyWith({
    List<LudoPlayer>? players,
    int? currentPlayerIndex,
    int? startingPlayerIndex,
    TurnState? turnState,
    bool? isStarted,
    bool? isFinished,
    List<String>? finishedPlayerIds,
    GameRules? rules,
    MatchLimit? limit,
    MatchRecord? record,
    bool? endedByLimit,
    List<String>? withdrawnPlayerIds,
  }) {
    return LudoGameState(
      // Unchanged players keep the same list, so a change elsewhere (the
      // play clock) does not look like a board change.
      players: players == null ? this.players : List.unmodifiable(players),
      currentPlayerIndex: currentPlayerIndex ?? this.currentPlayerIndex,
      startingPlayerIndex: startingPlayerIndex ?? this.startingPlayerIndex,
      turnState: turnState ?? this.turnState,
      isStarted: isStarted ?? this.isStarted,
      isFinished: isFinished ?? this.isFinished,
      finishedPlayerIds: List.unmodifiable(
        finishedPlayerIds ?? this.finishedPlayerIds,
      ),
      rules: rules ?? this.rules,
      limit: limit ?? this.limit,
      record: record ?? this.record,
      endedByLimit: endedByLimit ?? this.endedByLimit,
      // Unchanged: the same list (copyWith runs on every move).
      withdrawnPlayerIds: withdrawnPlayerIds == null
          ? this.withdrawnPlayerIds
          : List.unmodifiable(withdrawnPlayerIds),
    );
  }

  @override
  List<Object?> get props => [
    players,
    currentPlayerIndex,
    startingPlayerIndex,
    turnState,
    isStarted,
    isFinished,
    finishedPlayerIds,
    rules,
    limit,
    record,
    endedByLimit,
    withdrawnPlayerIds,
  ];
}
