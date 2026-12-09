import 'dart:convert';

import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/progress_ranking.dart'
    as progress_ranking;

/// The log of one finished match.
class MatchSummary {
  final int rounds;
  final int turns;
  final int playSeconds;
  final bool endedByLimit;
  final MatchLimit limit;
  final List<MatchEvent> events;

  /// The rules the match was played with. Null for logs saved before the
  /// rules were stored, or when they can't be read.
  final GameRules? rules;

  /// Counts per player id.
  final Map<String, PlayerTally> tallies;

  const MatchSummary({
    required this.rounds,
    required this.turns,
    required this.playSeconds,
    required this.endedByLimit,
    required this.limit,
    required this.events,
    required this.tallies,
    this.rules,
  });

  /// Players who really finished (reached the goal), in order.
  List<String> get finishedPlayerIds => [
    for (final event in events)
      if (event.type == MatchEventType.playerFinished && event.playerId != null)
        event.playerId!,
  ];

  /// Players who withdrew, in the order they left.
  List<String> get withdrawnPlayerIds => [
    for (final event in events)
      if (event.type == MatchEventType.withdrew && event.playerId != null)
        event.playerId!,
  ];

  /// True when [playerId]'s rank came from how far their pieces got: the
  /// match ended at its limit before they finished, or the last person
  /// withdrew and left only computer players, who are then ranked by
  /// progress. [playerIds] is everyone in the match (needed for the
  /// second case: several players left unfinished).
  bool rankedByProgress(String playerId, Iterable<String> playerIds) {
    return progress_ranking
        .rankedByProgress(
          playerIds: playerIds,
          finished: finishedPlayerIds.toSet(),
          withdrawn: withdrawnPlayerIds.toSet(),
          endedByLimit: endedByLimit,
        )
        .contains(playerId);
  }

  /// The JSON stored in matches.summary_json (no tallies: those have
  /// their own table).
  static String encode({
    required MatchRecord record,
    required MatchLimit limit,
    required bool endedByLimit,
    GameRules? rules,
  }) {
    return jsonEncode({
      'version': 1,
      'rounds': record.rounds,
      'turns': record.turns,
      'playSeconds': record.playSeconds,
      'endedByLimit': endedByLimit,
      if (!limit.isNone) 'limit': limit.toJson(),
      if (rules != null) 'rules': rules.toJson(),
      'events': [for (final event in record.events) event.toJson()],
    });
  }

  /// Reads [json]; unreadable parts fall back to empty values (a log is
  /// extra information, it never blocks the results).
  static MatchSummary decode(
    String json, {
    Map<String, PlayerTally> tallies = const {},
  }) {
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      final record = MatchRecord.fromJson(data);
      final limit = data['limit'] is Map
          ? MatchLimit.fromJson(Map<String, dynamic>.from(data['limit'] as Map))
          : MatchLimit.none;
      return MatchSummary(
        rounds: record.rounds,
        turns: record.turns,
        playSeconds: record.playSeconds,
        endedByLimit: data['endedByLimit'] == true,
        limit: limit,
        events: record.events,
        tallies: tallies,
        rules: _readRules(data['rules']),
      );
    } catch (_) {
      return MatchSummary(
        rounds: 0,
        turns: 0,
        playSeconds: 0,
        endedByLimit: false,
        limit: MatchLimit.none,
        events: const [],
        tallies: tallies,
      );
    }
  }

  /// Bad rules never wipe the rest of the log.
  static GameRules? _readRules(Object? json) {
    if (json is! Map) return null;
    try {
      return GameRules.fromJson(Map<String, dynamic>.from(json));
    } catch (_) {
      return null;
    }
  }
}
