import 'package:equatable/equatable.dart';

/// An optional limit on a match's length, chosen when the match is made.
/// When it is reached the match ends at the end of the current turn and
/// the players who did not finish are ranked by progress.
class MatchLimit extends Equatable {
  /// Full rounds (every remaining player had a turn). Null: no round limit.
  final int? rounds;

  /// Minutes of play (counted only while the match screen is open and the
  /// match is not paused). Null: no time limit.
  final int? minutes;

  const MatchLimit({this.rounds, this.minutes});

  static const MatchLimit none = MatchLimit();

  /// The choices offered when making a match.
  static const List<int> roundChoices = [30, 50, 80];
  static const List<int> minuteChoices = [15, 20, 30, 45];

  bool get isNone => rounds == null && minutes == null;

  /// Rounds or minutes, never both (decision 08: one limit per match).
  /// Not part of [isValid], so saved matches still load as they are.
  bool get isSingle => rounds == null || minutes == null;

  bool get isValid =>
      (rounds == null || (rounds! >= 1 && rounds! <= 1000)) &&
      (minutes == null || (minutes! >= 1 && minutes! <= 600));

  Map<String, dynamic> toJson() => {
    if (rounds != null) 'rounds': rounds,
    if (minutes != null) 'minutes': minutes,
  };

  factory MatchLimit.fromJson(Map<String, dynamic> json) {
    int? read(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! int) throw FormatException('limit.$key غير صالح');
      return value;
    }

    final limit = MatchLimit(rounds: read('rounds'), minutes: read('minutes'));
    if (!limit.isValid) throw const FormatException('حد المباراة غير صالح.');
    return limit;
  }

  @override
  List<Object?> get props => [rounds, minutes];
}

/// What one player did during a match.
class PlayerTally extends Equatable {
  /// Enemy tokens this player sent home.
  final int captures;

  /// Times one of this player's tokens was sent home.
  final int timesCaptured;

  /// Sixes rolled.
  final int sixes;

  /// All rolls.
  final int rolls;

  /// Tokens that reached the finish.
  final int tokensHome;

  const PlayerTally({
    this.captures = 0,
    this.timesCaptured = 0,
    this.sixes = 0,
    this.rolls = 0,
    this.tokensHome = 0,
  });

  static const PlayerTally zero = PlayerTally();

  PlayerTally copyWith({
    int? captures,
    int? timesCaptured,
    int? sixes,
    int? rolls,
    int? tokensHome,
  }) {
    return PlayerTally(
      captures: captures ?? this.captures,
      timesCaptured: timesCaptured ?? this.timesCaptured,
      sixes: sixes ?? this.sixes,
      rolls: rolls ?? this.rolls,
      tokensHome: tokensHome ?? this.tokensHome,
    );
  }

  Map<String, dynamic> toJson() => {
    'captures': captures,
    'timesCaptured': timesCaptured,
    'sixes': sixes,
    'rolls': rolls,
    'tokensHome': tokensHome,
  };

  factory PlayerTally.fromJson(Map<String, dynamic> json) {
    int read(String key) {
      final value = json[key] ?? 0;
      if (value is! int || value < 0) {
        throw FormatException('tally.$key غير صالح');
      }
      return value;
    }

    return PlayerTally(
      captures: read('captures'),
      timesCaptured: read('timesCaptured'),
      sixes: read('sixes'),
      rolls: read('rolls'),
      tokensHome: read('tokensHome'),
    );
  }

  @override
  List<Object?> get props => [
    captures,
    timesCaptured,
    sixes,
    rolls,
    tokensHome,
  ];
}

enum MatchEventType {
  /// [MatchEvent.playerId] captured a token of [MatchEvent.otherPlayerId].
  capture,

  /// A token of [MatchEvent.playerId] reached the finish.
  tokenHome,

  /// [MatchEvent.playerId] finished the match.
  playerFinished,

  /// [MatchEvent.playerId]'s turn was cancelled by a third six.
  threeSixes,

  /// The match length limit was reached.
  limitReached,

  /// Hunter: [MatchEvent.playerId] opened home lock [MatchEvent.lock]
  /// (1 = the lower lock at the home-lane entry, 2 = the upper lock at
  /// the finish).
  lockOpened,

  /// Hunter: [MatchEvent.playerId] was captured and home lock
  /// [MatchEvent.lock] closed again.
  lockClosed,

  /// [MatchEvent.playerId] withdrew from the match (last place).
  withdrew,
}

/// One notable moment of a match (the match log keeps only these).
class MatchEvent extends Equatable {
  final MatchEventType type;

  /// The turn it happened in (1 = the first turn of the match).
  final int turn;

  final String? playerId;
  final String? otherPlayerId;

  /// Which home lock (1 lower, 2 upper) for lock events.
  final int? lock;

  const MatchEvent({
    required this.type,
    required this.turn,
    this.playerId,
    this.otherPlayerId,
    this.lock,
  });

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'turn': turn,
    if (playerId != null) 'playerId': playerId,
    if (otherPlayerId != null) 'otherPlayerId': otherPlayerId,
    if (lock != null) 'lock': lock,
  };

  /// Null for an event type this app version does not know.
  static MatchEvent? fromJson(Map<String, dynamic> json) {
    final name = json['type'];
    MatchEventType? type;
    for (final value in MatchEventType.values) {
      if (value.name == name) type = value;
    }
    if (type == null) return null;
    final turn = json['turn'];
    if (turn is! int) throw const FormatException('event.turn غير صالح');
    final player = json['playerId'];
    final other = json['otherPlayerId'];
    final lock = json['lock'];
    return MatchEvent(
      type: type,
      turn: turn,
      playerId: player is String ? player : null,
      otherPlayerId: other is String ? other : null,
      lock: lock is int ? lock : null,
    );
  }

  @override
  List<Object?> get props => [type, turn, playerId, otherPlayerId, lock];
}

/// The running record of a match: counts per player, how long it has
/// lasted, and its notable moments. Kept inside the saved game state, so
/// it survives the app closing, and stored for good when the match ends.
class MatchRecord extends Equatable {
  /// Keyed by player id.
  final Map<String, PlayerTally> tallies;

  /// Turns started so far (the current one included).
  final int turns;

  /// Full rounds completed (every remaining player had a turn).
  final int rounds;

  /// Seconds of play counted so far.
  final int playSeconds;

  final List<MatchEvent> events;

  /// The log keeps at most this many events (the oldest are dropped).
  static const int maxEvents = 300;

  const MatchRecord({
    this.tallies = const {},
    this.turns = 1,
    this.rounds = 0,
    this.playSeconds = 0,
    this.events = const [],
  });

  static const MatchRecord empty = MatchRecord();

  PlayerTally tallyOf(String playerId) => tallies[playerId] ?? PlayerTally.zero;

  MatchRecord updateTally(
    String playerId,
    PlayerTally Function(PlayerTally tally) update,
  ) {
    return copyWith(tallies: {...tallies, playerId: update(tallyOf(playerId))});
  }

  MatchRecord addEvent(MatchEvent event) {
    final next = [...events, event];
    return copyWith(
      events: next.length > maxEvents
          ? next.sublist(next.length - maxEvents)
          : next,
    );
  }

  MatchRecord copyWith({
    Map<String, PlayerTally>? tallies,
    int? turns,
    int? rounds,
    int? playSeconds,
    List<MatchEvent>? events,
  }) {
    return MatchRecord(
      tallies: Map.unmodifiable(tallies ?? this.tallies),
      turns: turns ?? this.turns,
      rounds: rounds ?? this.rounds,
      playSeconds: playSeconds ?? this.playSeconds,
      events: List.unmodifiable(events ?? this.events),
    );
  }

  Map<String, dynamic> toJson() => {
    'tallies': {
      for (final entry in tallies.entries) entry.key: entry.value.toJson(),
    },
    'turns': turns,
    'rounds': rounds,
    'playSeconds': playSeconds,
    'events': [for (final event in events) event.toJson()],
  };

  factory MatchRecord.fromJson(Map<String, dynamic> json) {
    int read(String key, int fallback) {
      final value = json[key] ?? fallback;
      if (value is! int || value < 0) {
        throw FormatException('record.$key غير صالح');
      }
      return value;
    }

    final rawTallies = json['tallies'] ?? const {};
    final rawEvents = json['events'] ?? const [];
    if (rawTallies is! Map || rawEvents is! List) {
      throw const FormatException('سجل المباراة غير صالح.');
    }

    return MatchRecord(
      tallies: {
        for (final entry in rawTallies.entries)
          entry.key as String: PlayerTally.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          ),
      },
      turns: read('turns', 1),
      rounds: read('rounds', 0),
      playSeconds: read('playSeconds', 0),
      events: [
        for (final item in rawEvents)
          ?MatchEvent.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
    );
  }

  @override
  List<Object?> get props => [tallies, turns, rounds, playSeconds, events];
}
